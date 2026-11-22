#!/usr/bin/env python3
"""Apply the reviewed, non-secret Supersonic settings spec to config.toml.

Read-only by default: `--dry-run` and `--check` never open a file for writing,
never create a directory, and never open a socket. The applier merges declared
keys into the existing TOML table-by-table; undeclared keys (including keys the
app added itself) are preserved. Credentials are not part of the schema:
Supersonic v0.22.1 stores them in the OS keyring, entered by the human in the
app UI. No value, declared or existing, is ever printed.

Exit codes: 0 = clean / applied; 1 = drift in --dry-run/--check or readback
mismatch; 2 = spec, TOML or filesystem error; 3 = app running, write refused.

Override the destination for offline proof with SUPERSONIC_CONFIG_DIR=<dir>
(the file is <dir>/config.toml). With no override, XDG_CONFIG_HOME/supersonic
or ~/.config/supersonic is used.
"""

from __future__ import annotations

import argparse
import copy
import json
import math
import os
import re
import shutil
import sys
import tempfile
import tomllib
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

SCHEMA_VERSION = 1
REPO_ROOT = Path(__file__).resolve().parents[3]
DEFAULT_SPEC = REPO_ROOT / "config" / "host" / "supersonic" / "settings.spec.json"
BARE_KEY = re.compile(r"^[A-Za-z0-9_-]+$")
SENSITIVE_KEYS = {
    "password", "passwd", "pass", "secret", "token", "apikey", "api_token",
    "apitoken", "credential", "credentials", "keyring", "authorization",
}


class ApplyError(Exception):
    """A fail-closed authoring or input error; the message never includes a value."""


def config_path() -> Path:
    override = os.environ.get("SUPERSONIC_CONFIG_DIR")
    if override:
        return Path(override).expanduser() / "config.toml"
    xdg = os.environ.get("XDG_CONFIG_HOME")
    base = Path(xdg).expanduser() if xdg else Path.home() / ".config"
    return base / "supersonic" / "config.toml"


def load_spec(path: Path) -> tuple[str, dict[str, Any]]:
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise ApplyError(f"cannot read spec {path}: {type(exc).__name__}") from exc
    if not isinstance(raw, dict) or raw.get("schema_version") != SCHEMA_VERSION:
        raise ApplyError(f"unsupported spec schema_version (expected {SCHEMA_VERSION})")
    active = raw.get("active_profile")
    profile = raw.get("profiles", {}).get(active) if isinstance(active, str) else None
    if not isinstance(profile, dict) or not isinstance(profile.get("settings"), dict):
        raise ApplyError("active profile or its settings table is missing")
    settings = profile["settings"]
    validate_settings(settings, "")
    servers = settings.get("Servers", [])
    defaults = [s for s in servers if s.get("Default") is True]
    if len(defaults) != 1:
        raise ApplyError("active profile must declare exactly one Default server")
    ids = [s.get("ID") for s in servers]
    if any(not isinstance(i, str) or not i for i in ids) or len(set(ids)) != len(ids):
        raise ApplyError("every declared server needs a unique string ID")
    return active, settings


def validate_settings(node: Any, path: str) -> None:
    """Reject unsupported or credential-shaped declared keys before any write."""
    if isinstance(node, dict):
        for key, value in node.items():
            if not isinstance(key, str):
                raise ApplyError(f"non-string key in {path or '<root>'}")
            here = f"{path}.{key}" if path else key
            lowered = key.lower()
            if lowered in SENSITIVE_KEYS or lowered.startswith("password_") or lowered.endswith("_password"):
                raise ApplyError(f"credential-shaped key refused in spec: {here}")
            if value is None or isinstance(value, (bool, int, str)):
                continue
            if isinstance(value, float):
                if not math.isfinite(value):
                    raise ApplyError(f"non-finite number in spec: {here}")
                continue
            if isinstance(value, list):
                for item in value:
                    if isinstance(item, dict):
                        validate_settings(item, here)
                    elif not isinstance(item, (bool, int, float, str)) or item is None:
                        raise ApplyError(f"unsupported list item in spec: {here}")
                continue
            if isinstance(value, dict):
                validate_settings(value, here)
                continue
            raise ApplyError(f"unsupported value type in spec: {here}")
    elif isinstance(node, list):
        for item in node:
            validate_settings(item, path)


def same(left: Any, right: Any) -> bool:
    return type(left) is type(right) and left == right


def merge(existing: dict[str, Any], declared: dict[str, Any], changes: list[tuple[str, str]],
          counts: dict[str, int], prefix: str = "") -> None:
    for key, wanted in declared.items():
        here = f"{prefix}.{key}" if prefix else key
        if isinstance(wanted, dict):
            if not isinstance(existing.get(key), dict):
                existing[key] = {}
            merge(existing[key], wanted, changes, counts, here)
        elif key == "Servers" and isinstance(wanted, list):
            if not isinstance(existing.get(key), list):
                existing[key] = []
            merge_servers(existing[key], wanted, changes, counts, here)
        elif key not in existing:
            existing[key] = copy.deepcopy(wanted)
            changes.append(("+", here))
            counts["changed"] += 1
        elif same(existing[key], wanted):
            counts["unchanged"] += 1
        else:
            existing[key] = copy.deepcopy(wanted)
            changes.append(("~", here))
            counts["changed"] += 1


def merge_servers(existing: list[Any], declared: list[dict[str, Any]],
                  changes: list[tuple[str, str]], counts: dict[str, int], prefix: str) -> None:
    """Match by the stable upstream ID; never delete an undeclared server."""
    for pos, entry in enumerate(existing):
        if not isinstance(entry, dict):
            raise ApplyError(f"existing {prefix}[{pos}] is not a table")
    by_id = {entry.get("ID"): entry for entry in existing if isinstance(entry.get("ID"), str)}
    for pos, wanted in enumerate(declared):
        here = f"{prefix}[{pos}]"
        target = by_id.get(wanted.get("ID"))
        if target is None:
            target = {}
            existing.append(target)
        merge(target, wanted, changes, counts, here)


def read_config(path: Path) -> dict[str, Any]:
    try:
        with path.open("rb") as handle:
            data = tomllib.load(handle)
    except tomllib.TOMLDecodeError as exc:
        raise ApplyError(f"invalid TOML in {path}: {exc}") from exc
    except OSError as exc:
        raise ApplyError(f"cannot read {path}: {type(exc).__name__}") from exc
    if not isinstance(data, dict):
        raise ApplyError(f"config root is not a table: {path}")
    return data


def toml_key(key: str) -> str:
    return key if BARE_KEY.fullmatch(key) else json.dumps(key, ensure_ascii=False)


def scalar(value: Any) -> str:
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        if not math.isfinite(value):
            raise ApplyError("cannot render a non-finite number")
        return repr(value)
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    raise ApplyError(f"cannot render TOML value of type {type(value).__name__}")


def scalar_list(values: list[Any]) -> str:
    if not all(isinstance(v, (bool, int, float, str)) for v in values):
        raise ApplyError("only scalar arrays are supported")
    return "[" + ", ".join(scalar(v) for v in values) + "]"


def render_table(out: list[str], table: dict[str, Any], header: str, array: bool = False) -> None:
    """Emit one table; scalars first, then nested tables and arrays of tables."""
    if header:
        out.append(f"[[{header}]]" if array else f"[{header}]")
    for key, value in table.items():
        if isinstance(value, dict) or (isinstance(value, list) and value
                                       and all(isinstance(v, dict) for v in value)):
            continue
        rendered = scalar_list(value) if isinstance(value, list) else scalar(value)
        out.append(f"{toml_key(key)} = {rendered}")
    for key, value in table.items():
        child = f"{header}.{toml_key(key)}" if header else toml_key(key)
        if isinstance(value, dict):
            render_table(out, value, child)
        elif isinstance(value, list) and value and all(isinstance(v, dict) for v in value):
            for entry in value:
                render_table(out, entry, child, array=True)


def render_toml(data: dict[str, Any]) -> str:
    out: list[str] = []
    render_table(out, data, "")
    return "\n".join(out) + "\n"


def write_config(path: Path, data: dict[str, Any]) -> None:
    text = render_toml(data)
    fd, tmp = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(text)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def backup_config(path: Path) -> Path:
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
    dest = path.with_name(f"{path.name}.bak.{stamp}")
    shutil.copy2(path, dest)
    return dest


def running_supersonic() -> list[str] | None:
    """Read /proc/*/comm only (no sockets, no subprocess, no writes)."""
    proc = Path("/proc")
    try:
        pids = [p.name for p in proc.iterdir() if p.name.isdigit()]
    except OSError:
        return None
    found = []
    for pid in pids:
        try:
            comm = (proc / pid / "comm").read_text(encoding="utf-8", errors="replace").strip().lower()
        except OSError:
            continue
        if comm.startswith("supersonic"):
            found.append(pid)
    return found


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Merge config/host/supersonic/settings.spec.json into Supersonic config.toml "
                    "(offline dry-run; readback verified; idempotent).")
    parser.add_argument("--dry-run", action="store_true",
                        help="print the plan only; zero writes, zero sockets; exit 1 on drift")
    parser.add_argument("--check", action="store_true",
                        help="drift detection only; zero writes, zero sockets; exit 1 on drift")
    args = parser.parse_args(argv)
    if args.dry_run and args.check:
        parser.error("use either --dry-run or --check")

    try:
        active, declared = load_spec(DEFAULT_SPEC)
        path = config_path()
        exists = path.is_file()
        existing = read_config(path) if exists else {}
        running = running_supersonic()

        merged = copy.deepcopy(existing)
        changes: list[tuple[str, str]] = []
        counts = {"changed": 0, "unchanged": 0}
        merge(merged, declared, changes, counts)

        mode = "DRY RUN" if args.dry_run else ("CHECK" if args.check else "APPLY")
        print(f"supersonic config — {mode}")
        print(f"spec: {DEFAULT_SPEC} (schema {SCHEMA_VERSION}, profile {active})")
        print(f"config: {path} ({'exists' if exists else 'absent'})")
        if running is None:
            print("warning: /proc unavailable; cannot detect a running app", file=sys.stderr)
        elif running:
            print(f"running app: detected (PID {', '.join(running)})")
        else:
            print("running app: not detected")
        for mark, key in changes:
            print(f"  {mark} {key}")
        print(f"{counts['changed']} changed / {counts['unchanged']} unchanged")

        if args.dry_run or args.check:
            if counts["changed"]:
                print("DRIFT detected: no files written, no sockets opened")
                return 1
            print("no drift: no files written, no sockets opened")
            return 0

        if not counts["changed"]:
            print("no writes needed")
            return 0
        if running:
            print("refusing to write while Supersonic is running; close the app and retry",
                  file=sys.stderr)
            return 3

        path.parent.mkdir(parents=True, exist_ok=True)
        backup = backup_config(path) if exists else None
        write_config(path, merged)
        readback = read_config(path)
        if readback != merged:
            print(f"readback mismatch after write: {path}", file=sys.stderr)
            return 1
        if backup:
            print(f"backup: {backup}")
        print(f"verified by readback: {path}")
        return 0
    except ApplyError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    except OSError as exc:
        print(f"error: filesystem operation failed: {type(exc).__name__}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
