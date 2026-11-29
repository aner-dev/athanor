#!/usr/bin/env python3
"""Generate or validate PANSOFIA inbox notes from spoken-library descriptors.

Modes:
  --check           validate the descriptor set; print a summary; never write
  --dry-run         print the exact note(s); never write
  --apply --out DIR write notes idempotently into an operator-provided directory

The descriptor root defaults to config/spoken-library/titles next to this
script's repository, but --titles-root can point at any equivalent directory.
No network calls, no secrets and no UI are involved.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Optional

EXIT_OK = 0
EXIT_VALIDATION = 3
EXIT_WRITE = 4

DEFAULT_TITLES_ROOT = Path(os.environ.get("SPOKEN_LIBRARY_ROOT", str(Path(__file__).resolve().parents[1] / "config" / "spoken-library" / "titles"))).expanduser()

WATCH_STATUS_RE = re.compile(r"^(?:pending|terminado|parcial:(?:100|[1-9]?\d))$")
DEDUP_RE = re.compile(r"^(?:gap|gap-forced|match:.+)$")
SAFE_SCALAR_RE = re.compile(r"^[A-Za-z0-9_./:@+=-]+$")


class BridgeError(Exception):
    """Descriptor validation failure; no write has happened."""

    exit_code = EXIT_VALIDATION


class WriteError(BridgeError):
    """Write gate failure, such as a conflicting P0 in an existing note."""

    exit_code = EXIT_WRITE


@dataclass(frozen=True)
class Title:
    source: Path
    p0: str
    library: str
    note_name: str
    origin: str
    dedup: str
    watch_status: str
    abs_item_id: Optional[str]
    data: dict[str, Any]


def require_mapping(value: Any, location: str, label: str) -> dict[str, Any]:
    if not isinstance(value, dict):
        raise BridgeError(f"{location}: {label} must be an object")
    return value


def require_string(data: dict[str, Any], key: str, location: str) -> str:
    value = data.get(key)
    if not isinstance(value, str) or not value.strip():
        raise BridgeError(f"{location}: {key} must be a non-empty string")
    return value.strip()


def require_nested_string(data: dict[str, Any], parent: str, key: str, location: str) -> str:
    nested = require_mapping(data.get(parent), location, parent)
    return require_string(nested, key, f"{location}: {parent}")


def note_filename(raw: str, location: str) -> str:
    candidate = raw.replace("\\", "/").rsplit("/", 1)[-1]
    if candidate in ("", ".", "..") or any(ord(char) < 32 for char in candidate):
        raise BridgeError(f"{location}: pkm.note is not a usable note filename")
    if not candidate.lower().endswith(".md"):
        candidate += ".md"
    return candidate


def provenance_label(data: dict[str, Any], location: str) -> str:
    provenance = data.get("provenance")
    if isinstance(provenance, list) and provenance:
        first = provenance[0]
        if isinstance(first, str) and first.strip():
            return first.strip()
        if isinstance(first, dict):
            for key in ("kind", "source", "origin", "type", "name"):
                value = first.get(key)
                if isinstance(value, str) and value.strip():
                    return value.strip()
    return require_string(data, "library", location)


def validate_descriptor(data: Any, source: Path) -> Title:
    location = str(source)
    descriptor = require_mapping(data, location, "descriptor")

    version = descriptor.get("schema_version")
    if version not in (1, "1"):
        raise BridgeError(f"{location}: unsupported schema_version {version!r}")

    identity = require_mapping(descriptor.get("identity"), location, "identity")
    p0 = require_string(identity, "p0", f"{location}: identity/P0")
    library = require_string(descriptor, "library", location)
    metadata = require_mapping(descriptor.get("metadata"), location, "metadata")
    require_string(metadata, "title", f"{location}: metadata")
    pkm = require_mapping(descriptor.get("pkm"), location, "pkm")

    note_name = note_filename(require_string(pkm, "note", f"{location}: pkm"), location)
    dedup = require_string(pkm, "dedup", f"{location}: pkm")
    if not DEDUP_RE.fullmatch(dedup):
        raise BridgeError(
            f"{location}: unsupported dedup {dedup!r}; expected gap, gap-forced or match:<id>"
        )
    watch_status = require_string(pkm, "watch_status", f"{location}: pkm")
    if not WATCH_STATUS_RE.fullmatch(watch_status):
        raise BridgeError(
            f"{location}: unknown watch_status {watch_status!r}; "
            "expected pending, terminado or parcial:<0-100>"
        )

    raw_abs_item_id = descriptor.get("abs_item_id")
    abs_item_id: Optional[str] = None
    if raw_abs_item_id is not None:
        if not isinstance(raw_abs_item_id, (str, int)) or isinstance(raw_abs_item_id, bool):
            raise BridgeError(f"{location}: abs_item_id must be a string or integer")
        abs_item_id = str(raw_abs_item_id).strip()
        if not abs_item_id:
            raise BridgeError(f"{location}: abs_item_id must not be empty")

    return Title(
        source=source,
        p0=p0,
        library=library,
        note_name=note_name,
        origin=provenance_label(descriptor, location),
        dedup=dedup,
        watch_status=watch_status,
        abs_item_id=abs_item_id,
        data=descriptor,
    )


def load_titles(root: Path) -> list[Title]:
    if not root.is_dir():
        raise BridgeError(f"titles root is not a directory: {root}")
    try:
        paths = sorted(root.rglob("title.json"))
    except OSError as exc:
        raise BridgeError(f"cannot scan titles root {root}: {exc}") from exc
    if not paths:
        raise BridgeError(f"no title.json descriptors found under {root}")

    titles: list[Title] = []
    seen_p0: dict[str, Path] = {}
    seen_notes: dict[str, Path] = {}
    for path in paths:
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise BridgeError(f"{path}: cannot read descriptor: {exc}") from exc
        title = validate_descriptor(data, path)
        if title.p0 in seen_p0:
            raise BridgeError(
                f"duplicate identity {title.p0!r}: {seen_p0[title.p0]} and {path}"
            )
        if title.note_name in seen_notes:
            raise BridgeError(
                f"duplicate note filename {title.note_name!r}: {seen_notes[title.note_name]} and {path}"
            )
        seen_p0[title.p0] = path
        seen_notes[title.note_name] = path
        titles.append(title)
    return titles


def yaml_scalar(value: str) -> str:
    if not value:
        return '""'
    if SAFE_SCALAR_RE.fullmatch(value):
        return value
    return json.dumps(value, ensure_ascii=False)


def display_value(value: Any) -> str:
    if isinstance(value, (list, tuple)):
        return json.dumps(list(value), ensure_ascii=False)
    if isinstance(value, dict):
        return json.dumps(value, ensure_ascii=False, sort_keys=True)
    return str(value)


def note_text(title: Title) -> str:
    frontmatter = [
        ("origen", title.origin),
        ("identidad", title.p0),
        ("dedup", title.dedup),
        ("watch_status", title.watch_status),
    ]
    if title.abs_item_id is not None:
        frontmatter.append(("abs_item_id", title.abs_item_id))

    lines = ["---"]
    lines.extend(f"{key}: {yaml_scalar(value)}" for key, value in frontmatter)
    lines.extend(["---", "", f"# {title.data['metadata']['title']}", ""])
    lines.append(f"- library: {yaml_scalar(title.library)}")

    paths = title.data.get("paths")
    if paths:
        lines.append(f"- paths: {yaml_scalar(display_value(paths))}")

    metadata = title.data["metadata"]
    for key in ("authors", "narrators", "series", "genres", "language", "description"):
        value = metadata.get(key)
        if value in (None, "", [], {}):
            continue
        lines.append(f"- {key}: {yaml_scalar(display_value(value))}")

    collections = title.data.get("collections")
    if collections:
        lines.append(f"- collections: {yaml_scalar(display_value(collections))}")

    cover = title.data.get("cover")
    if cover:
        lines.append(f"- cover: {yaml_scalar(display_value(cover))}")

    lines.extend(["", "## Provenance", ""])
    provenance = title.data.get("provenance")
    if provenance:
        lines.extend(f"- {yaml_scalar(display_value(item))}" for item in provenance)
    else:
        lines.append("- not declared")
    return "\n".join(lines) + "\n"


def existing_identity(path: Path) -> Optional[str]:
    try:
        text = path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return None
    except (OSError, UnicodeDecodeError) as exc:
        raise WriteError(f"{path}: cannot read existing note: {exc}") from exc

    lines = text.splitlines()
    if not lines or lines[0] != "---":
        return ""
    for line in lines[1:]:
        if line == "---":
            break
        key, separator, value = line.partition(":")
        if separator and key.strip() == "identidad":
            return unquote_scalar(value)
    return ""


def unquote_scalar(value: str) -> str:
    value = value.strip()
    if len(value) >= 2 and value[0] == value[-1] and value[0] in ('"', "'"):
        if value[0] == '"':
            try:
                return json.loads(value)
            except json.JSONDecodeError:
                return value[1:-1]
        return value[1:-1]
    return value


def write_atomic(path: Path, text: str) -> None:
    descriptor, temporary = tempfile.mkstemp(
        prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent)
    )
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(text)
        os.replace(temporary, path)
    except OSError as exc:
        try:
            os.unlink(temporary)
        except OSError:
            pass
        raise WriteError(f"{path}: cannot write note: {exc}") from exc


def apply_titles(titles: list[Title], out: Path) -> None:
    planned = [(title, out / title.note_name, note_text(title)) for title in titles]

    for title, path, _ in planned:
        if not path.exists():
            continue
        found = existing_identity(path)
        if found != title.p0:
            raise WriteError(
                f"{path}: identity conflict (existing P0 {found!r}, descriptor P0 {title.p0!r})"
            )

    try:
        out.mkdir(parents=True, exist_ok=True)
    except OSError as exc:
        raise WriteError(f"cannot create output directory {out}: {exc}") from exc

    for _, path, text in planned:
        if path.exists():
            try:
                unchanged = path.read_text(encoding="utf-8") == text
            except (OSError, UnicodeDecodeError) as exc:
                raise WriteError(f"{path}: cannot read existing note: {exc}") from exc
            if unchanged:
                print(f"unchanged {path.name}")
                continue
        write_atomic(path, text)
        print(f"wrote {path.name}")


def parse_args(argv: Optional[list[str]] = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Build or validate PANSOFIA inbox notes from spoken-library descriptors.",
        epilog=(
            "Rules: identity.p0 is required; P0 and note filenames must be unique across the "
            "descriptor set; dedup accepts gap, gap-forced or match:<id>; watch_status accepts "
            "pending, terminado or parcial:<0-100>. --check and --dry-run never write."
        ),
    )
    modes = parser.add_mutually_exclusive_group(required=True)
    modes.add_argument("--check", action="store_true", help="validate descriptors without writing")
    modes.add_argument("--dry-run", action="store_true", help="print exact notes without writing")
    modes.add_argument("--apply", action="store_true", help="write notes into --out")
    parser.add_argument(
        "--out",
        type=Path,
        metavar="DIR",
        help="operator-provided output directory; required with --apply",
    )
    parser.add_argument(
        "--titles-root",
        type=Path,
        default=DEFAULT_TITLES_ROOT,
        metavar="DIR",
        help="directory searched recursively for title.json (default: %(default)s)",
    )
    args = parser.parse_args(argv)
    if args.apply and args.out is None:
        parser.error("--apply requires --out DIR")
    return args


def main(argv: Optional[list[str]] = None) -> int:
    args = parse_args(argv)
    try:
        titles = load_titles(args.titles_root)
        if args.check:
            for title in titles:
                print(f"ok {title.note_name}: {title.p0}")
            print(f"checked {len(titles)} descriptor(s)")
        elif args.dry_run:
            for title in titles:
                sys.stdout.write(note_text(title))
        else:
            assert args.out is not None
            apply_titles(titles, args.out)
    except BridgeError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return exc.exit_code
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
