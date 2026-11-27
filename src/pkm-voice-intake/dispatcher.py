#!/usr/bin/env python3
"""Host-side voice intake dispatcher (ADR-137).

Reads voice-inbox JSONL events and starts one headless Pi session per new
capture with cwd in the PKM vault. The transcript, token and audio reference
are never copied into argv, the child environment, state or logs.
"""

from __future__ import annotations

import argparse
import fcntl
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from collections.abc import Iterator
from contextlib import contextmanager
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

DEFAULT_EVENTS = "/home/aner/.local/state/voice-inbox/events.jsonl"
DEFAULT_STATE = "/home/aner/.local/state/pkm-voice-intake/state.json"
DEFAULT_PKM_ROOT = "/home/aner/pkm"
PRIMARY_PI_BIN = "/home/aner/.gentle-shell/bin/gentle-shell"
STATE_VERSION = 1

PROMPT_TEMPLATE = (
    "Integrate this voice capture using the PKM vault harness: {stub_ref}. "
    "Follow AGENTS.md, evidence rules and private raw policy; raw source: {raw_ref}. "
    "Standing scoped grant (lane pkm-voice-intake, operator-approved): create or "
    "modify markdown notes under 001 - captura/ only; anything else needs "
    "explicit human approval."
)

# Pi reads its credential through auth.json's !command. No token variable is
# needed, so the child gets an allowlisted environment instead of os.environ.
# Standing scoped grant (lane pkm-voice-intake, operator-approved):
# sessions may create or modify markdown notes under these pkm-root-relative
# roots only. Raw audio, vault outside the roots, and deletions are never
# covered: anything else is retained for explicit human approval.
APPROVED_ROOTS_DEFAULT = ("001 - captura",)


CHILD_ENV_KEYS = (
    "HOME",
    "PATH",
    "LANG",
    "LC_ALL",
    "LC_CTYPE",
    "TZ",
    "TERM",
    "COLORTERM",
    "USER",
    "LOGNAME",
    "SHELL",
    "XDG_CONFIG_HOME",
    "XDG_DATA_HOME",
    "XDG_STATE_HOME",
    "XDG_CACHE_HOME",
    "XDG_RUNTIME_DIR",
    # Test hook only: the contract tests set this to observe
    # artifact creation through the allowlisted environment.
    "PKM_VOICE_TEST_ARTIFACT",
)


class DispatchError(Exception):
    """A generic, loggable startup failure (never carries private content)."""

    def __init__(self, status: str) -> None:
        super().__init__(status)
        self.status = status


@dataclass
class State:
    offset: int = 0
    dispatched_ids: list[str] = field(default_factory=list)
    seen: set[str] = field(default_factory=set, repr=False)

    @classmethod
    def load(cls, path: Path) -> State:
        try:
            raw = path.read_text(encoding="utf-8")
        except FileNotFoundError:
            # No durable offset yet: scan from the beginning, with an empty set.
            return cls()
        except OSError as exc:
            raise DispatchError("state_unreadable") from exc
        try:
            payload: Any = json.loads(raw)
        except json.JSONDecodeError as exc:
            raise DispatchError("invalid_state") from exc
        if not isinstance(payload, dict):
            raise DispatchError("invalid_state")
        offset = payload.get("offset", 0)
        identifiers = payload.get("dispatched_ids", [])
        if (
            not isinstance(offset, int)
            or isinstance(offset, bool)
            or offset < 0
            or not isinstance(identifiers, list)
            or not all(isinstance(value, str) and value for value in identifiers)
        ):
            raise DispatchError("invalid_state")
        unique = list(dict.fromkeys(identifiers))
        return cls(offset=offset, dispatched_ids=unique, seen=set(unique))

    def mark(self, identifier: str) -> None:
        if identifier not in self.seen:
            self.seen.add(identifier)
            self.dispatched_ids.append(identifier)


def one_line(value: object) -> str:
    """Keep a log field on a single line without echoing private content."""
    return str(value).replace("\r", "?").replace("\n", "?")


def log_line(identifier: str, status: str, **fields: int | str) -> None:
    parts = [f"id={one_line(identifier) if identifier else '-'}", f"status={status}"]
    parts.extend(f"{key}={one_line(value)}" for key, value in fields.items())
    print(" ".join(parts), file=sys.stderr, flush=True)


def fsync_directory(path: Path) -> None:
    directory_fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(directory_fd)
    finally:
        os.close(directory_fd)


def write_state(path: Path, state: State) -> None:
    """Atomically replace the state file with mode 600 contents."""
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "version": STATE_VERSION,
        "offset": state.offset,
        "dispatched_ids": state.dispatched_ids,
    }
    descriptor, temporary = tempfile.mkstemp(
        dir=path.parent, prefix=f".{path.name}.", suffix=".tmp"
    )
    try:
        os.fchmod(descriptor, 0o600)
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, sort_keys=True)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
        fsync_directory(path.parent)
    except BaseException:
        try:
            os.unlink(temporary)
        except FileNotFoundError:
            pass
        raise


@contextmanager
def single_flight(path: Path) -> Iterator[bool]:
    """Hold an exclusive, non-blocking flock across the whole dispatch pass."""
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor = os.open(path, os.O_CREAT | os.O_RDWR, 0o600)
    try:
        try:
            fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            yield False
            return
        yield True
    finally:
        fcntl.flock(descriptor, fcntl.LOCK_UN)
        os.close(descriptor)


def resolve_pi_bin(specified: str | None) -> str:
    if specified:
        return specified
    primary = Path(PRIMARY_PI_BIN)
    if primary.is_file() and os.access(primary, os.X_OK):
        return str(primary)
    found = shutil.which("pi")
    if found:
        return found
    raise DispatchError("pi_missing")


def child_environment() -> dict[str, str]:
    return {key: os.environ[key] for key in CHILD_ENV_KEYS if key in os.environ}


def advance_without_dispatch(
    *, identifier: str, state: State, offset: int, state_path: Path, status: str
) -> None:
    state.offset = offset
    if status == "invalid_event":
        log_line("-", status)
    else:
        log_line(identifier, status)
    write_state(state_path, state)


def launch_pi(*, pi_bin: str, pkm_root: Path, identifier: str, prompt: str) -> int:
    argv = [
        pi_bin,
        "-p",
        "--approve",
        "--session-id",
        f"pkm-voice-{identifier}",
        "--",
        prompt,
    ]
    try:
        completed = subprocess.run(
            argv,
            cwd=str(pkm_root),
            env=child_environment(),
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    except OSError as exc:
        raise DispatchError("pi_error") from exc
    return completed.returncode


def _dir_snapshot(
    pkm_root: Path, directory: Path
) -> dict[str, tuple[int, int]] | None:
    """Fingerprint every file under a directory, recursively.

    Returns None when the directory cannot be read: the caller then skips
    verification instead of treating an unreadable root as proof of
    nothing-happened. Keys are pkm-root-relative so they compare directly
    against the approved-roots allowlist.
    """
    try:
        files = sorted(f for f in directory.rglob("*") if f.is_file())
    except OSError:
        return None
    snapshot: dict[str, tuple[int, int]] = {}
    for entry in files:
        try:
            stat = entry.stat()
        except OSError:
            continue
        try:
            key = str(entry.relative_to(pkm_root))
        except ValueError:
            key = entry.name
        snapshot[key] = (stat.st_mtime_ns, stat.st_size)
    return snapshot


def _is_under(relpath: str, approved_roots: tuple) -> bool:
    """True when a snapshot-relative path falls inside an approved root."""
    for root in approved_roots:
        root = root.strip().strip("/")
        if not root or root == ".":
            return True
        if relpath == root or relpath.startswith(root + "/"):
            return True
    return False


def _watch_dir(pkm_root: Path, stub_ref: str) -> Path | None:
    """Directory whose change proves a session did vault work.

    Vault precedent writes integrated notes next to the capture inbox
    (`001 - captura/`), not necessarily inside the stub's own folder, so
    the whole capture tree is watched when it exists. Falls back to the
    stub's own directory; None when neither is readable.
    """
    capture = pkm_root / "001 - captura"
    if capture.is_dir():
        return capture
    parent = Path(stub_ref).parent
    if str(parent) in (".", ""):
        return None
    candidate = pkm_root / parent
    return candidate if candidate.is_dir() else None


def process_events(
    *,
    events_path: Path,
    state: State,
    state_path: Path,
    pkm_root: Path,
    approved_roots: tuple = APPROVED_ROOTS_DEFAULT,
    pi_bin: str | None,
    dry_run: bool,
) -> bool:
    """Process one pass. Returns False when a Pi launch failed (event retained)."""
    try:
        handle = events_path.open("rb")
    except FileNotFoundError:
        return True
    except OSError as exc:
        raise DispatchError("events_unreadable") from exc

    with handle:
        size = os.fstat(handle.fileno()).st_size
        if state.offset > size:
            state.offset = 0
            if not dry_run:
                write_state(state_path, state)
        handle.seek(state.offset)

        while True:
            line = handle.readline()
            if not line or not line.endswith(b"\n"):
                # A partial trailing line stays pending for the next pass.
                break
            line_end = handle.tell()

            try:
                record: Any = json.loads(line)
            except (UnicodeDecodeError, json.JSONDecodeError):
                record = None
            if not isinstance(record, dict):
                if dry_run:
                    state.offset = line_end
                else:
                    advance_without_dispatch(
                        identifier="",
                        state=state,
                        offset=line_end,
                        state_path=state_path,
                        status="invalid_event",
                    )
                continue

            raw_identifier = record.get("id")
            identifier = (
                raw_identifier if isinstance(raw_identifier, str) and raw_identifier else ""
            )
            if not identifier:
                if dry_run:
                    state.offset = line_end
                else:
                    advance_without_dispatch(
                        identifier="",
                        state=state,
                        offset=line_end,
                        state_path=state_path,
                        status="invalid_event",
                    )
                continue

            if identifier in state.seen or record.get("status") != "created":
                if dry_run:
                    state.offset = line_end
                else:
                    advance_without_dispatch(
                        identifier=identifier,
                        state=state,
                        offset=line_end,
                        state_path=state_path,
                        status="skip",
                    )
                continue

            stub_ref = record.get("stub_ref")
            raw_ref = record.get("raw_ref")
            if (
                not isinstance(stub_ref, str)
                or not stub_ref
                or not isinstance(raw_ref, str)
                or not raw_ref
            ):
                if dry_run:
                    state.offset = line_end
                else:
                    advance_without_dispatch(
                        identifier=identifier,
                        state=state,
                        offset=line_end,
                        state_path=state_path,
                        status="skip_missing_ref",
                    )
                continue

            if dry_run:
                print(f"session_id=pkm-voice-{identifier}")
                print(f"stub_ref={stub_ref}")
                state.offset = line_end
                continue

            assert pi_bin is not None
            prompt = PROMPT_TEMPLATE.format(stub_ref=stub_ref, raw_ref=raw_ref)
            watch_dir = _watch_dir(pkm_root, stub_ref)
            before = (
                _dir_snapshot(pkm_root, watch_dir)
                if watch_dir is not None
                else None
            )
            exit_code = launch_pi(
                pi_bin=pi_bin,
                pkm_root=pkm_root,
                identifier=identifier,
                prompt=prompt,
            )
            if exit_code != 0:
                # Offset stays before this line: the event is retried next pass.
                log_line(identifier, "failed", exit_code=exit_code)
                return False
            after = (
                _dir_snapshot(pkm_root, watch_dir)
                if watch_dir is not None
                else None
            )
            if before is not None and after == before:
                # The session exited 0 but left nothing behind (silent drop):
                # retain the event instead of recording a phantom dispatch.
                log_line(identifier, "no_artifact", exit_code=exit_code)
                return False
            if before is not None:
                changed = [
                    path
                    for path in after
                    if path not in before or after[path] != before[path]
                ]
                outside = [
                    path
                    for path in changed
                    if not _is_under(path, approved_roots)
                ]
                if outside:
                    # Artifact outside the standing grant: retain for explicit
                    # human approval instead of blessing it as dispatched.
                    log_line(identifier, "outside_allowlist", path=outside[0])
                    return False

            state.mark(identifier)
            state.offset = line_end
            log_line(identifier, "dispatched")
            write_state(state_path, state)

    return True


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="pkm-voice-dispatcher",
        description="Dispatch voice-inbox captures to headless Pi in the PKM vault.",
    )
    parser.add_argument("--events-path", "--events", dest="events_path", default=DEFAULT_EVENTS)
    parser.add_argument("--state-path", "--state", dest="state_path", default=DEFAULT_STATE)
    parser.add_argument("--lock-path", "--lock", dest="lock_path")
    parser.add_argument("--pkm-root", "--cwd", dest="pkm_root", default=DEFAULT_PKM_ROOT)
    parser.add_argument(
        "--pi-bin",
        help=f"Pi executable (default: {PRIMARY_PI_BIN}, else `pi` from PATH)",
    )
    execution = parser.add_mutually_exclusive_group()
    execution.add_argument(
        "--once",
        action="store_true",
        help="process current events and exit (default)",
    )
    execution.add_argument(
        "--loop",
        metavar="SECONDS",
        type=float,
        help="poll repeatedly at this interval instead of exiting",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="print planned session id and stub_ref only; never launch or write",
    )
    parser.add_argument(
        "--approved-roots",
        dest="approved_roots",
        metavar="DIR",
        nargs="+",
        default=list(APPROVED_ROOTS_DEFAULT),
        help=(
            "pkm-root-relative dirs a session may create or modify "
            "(standing scoped grant; default: %(default)s). "
            "Artifacts outside these roots retain the event for explicit "
            "human approval."
        ),
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        if args.loop is not None and args.loop <= 0:
            raise DispatchError("invalid_loop")

        events_path = Path(args.events_path).expanduser()
        state_path = Path(args.state_path).expanduser()
        lock_path = (
            Path(args.lock_path).expanduser()
            if args.lock_path
            else state_path.with_name(f"{state_path.name}.lock")
        )
        pkm_root = Path(args.pkm_root).expanduser()
        if not pkm_root.is_dir():
            raise DispatchError("pkm_root_missing")

        pi_bin = None if args.dry_run else resolve_pi_bin(args.pi_bin)
        if args.dry_run:
            state = State.load(state_path)
            ok = process_events(
                events_path=events_path,
                state=state,
                state_path=state_path,
                pkm_root=pkm_root,
                pi_bin=pi_bin,
                dry_run=True,
            )
            return 0 if ok else 1

        State.load(state_path)  # fail closed on a corrupt state before locking
        while True:
            with single_flight(lock_path) as acquired:
                if acquired:
                    state = State.load(state_path)
                    ok = process_events(
                        events_path=events_path,
                        state=state,
                        state_path=state_path,
                        pkm_root=pkm_root,
                        pi_bin=pi_bin,
                    approved_roots=tuple(args.approved_roots),
                        dry_run=False,
                    )
                    if not ok and args.loop is None:
                        return 1
                else:
                    log_line("-", "locked")
                if args.loop is None:
                    return 0
            time.sleep(args.loop)
    except DispatchError as exc:
        log_line("-", exc.status)
        return 1
    except KeyboardInterrupt:
        return 130


if __name__ == "__main__":
    raise SystemExit(main())
