#!/usr/bin/env python3
"""Hardlink a qBit-downloaded MP3 set into an audiobook destination, offline.

Stdlib only; never opens a socket, never copies or rewrites audio bytes, never
modifies the source tree. On success one compact JSON object goes to stdout;
every failure is fail-closed (exit 1, stderr diagnostic, no stdout).
"""

import argparse
import json
import os
import re
import stat
import sys
from datetime import datetime

PREFIX = "free-audiobook-import:"
IMPORTER_IDENTITY = "free-audiobook-import"
DEFAULT_SUFFIX = ".mp3"
SIDECAR_NAME = ".free-audiobook-import.json"
INVALID_NAME_CHARS = re.compile(r"[^A-Za-z0-9._ -]")
REPEATED_DASH = re.compile(r"-+")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
CAPTURED_AT_RE = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")


class FailClosedParser(argparse.ArgumentParser):
    """CLI usage errors follow the same exit-1/stderr-only contract as imports."""

    def error(self, message):
        self.print_usage(sys.stderr)
        self.exit(1, f"{PREFIX} error: {message}\n")


class ImportFailure(Exception):
    """A fail-closed import error, reported on stderr."""


def valid_captured_at(value):
    if CAPTURED_AT_RE.fullmatch(value) is None:
        return False
    try:
        datetime.strptime(value, "%Y-%m-%dT%H:%M:%SZ")
    except ValueError:
        return False
    return True


def required_text(record, key):
    value = record.get(key)
    if not isinstance(value, str) or not value.strip():
        raise ImportFailure(f"invalid record: missing required field {key!r}")
    return value


def required_int(record, key, minimum):
    value = record.get(key)
    if isinstance(value, bool) or not isinstance(value, int) or value < minimum:
        raise ImportFailure(f"invalid record: bad {key!r}: {value!r}")
    return value


def load_record(path):
    try:
        with open(path, "rb") as handle:
            raw = handle.read()
        record = json.loads(raw.decode("utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise ImportFailure(f"cannot read record JSON: {exc}") from exc
    if not isinstance(record, dict):
        raise ImportFailure("invalid record: expected a JSON object")
    required_text(record, "title")
    required_text(record, "author")
    required_int(record, "audio_file_count", 1)
    required_int(record, "audio_bytes", 0)
    if SHA256_RE.fullmatch(required_text(record, "source_sha256")) is None:
        raise ImportFailure("invalid record: bad 'source_sha256' (expected 64 lowercase hex chars)")
    if not valid_captured_at(required_text(record, "captured_at")):
        raise ImportFailure("invalid record: bad 'captured_at' (expected ISO-8601 UTC with Z)")
    return record


def destination_name(record):
    raw = f"{required_text(record, 'title')} - {required_text(record, 'author')}"
    name = REPEATED_DASH.sub("-", INVALID_NAME_CHARS.sub("-", raw)).strip().strip("-").strip()
    if not name:
        raise ImportFailure("invalid record: empty destination name")
    return name


def source_mp3s(source, suffix=DEFAULT_SUFFIX):
    if not os.path.isdir(source):
        raise ImportFailure(f"source is not a directory: {source}")
    try:
        entries = sorted(os.scandir(source), key=lambda entry: entry.name)
    except OSError as exc:
        raise ImportFailure(f"cannot list source directory: {exc}") from exc
    tracks = []
    for entry in entries:
        if not entry.name.lower().endswith(suffix.lower()):
            continue
        try:
            info = entry.stat(follow_symlinks=False)
        except OSError as exc:
            raise ImportFailure(f"cannot stat source file {entry.name!r}: {exc}") from exc
        if stat.S_ISREG(info.st_mode):
            tracks.append((entry.path, entry.name, info.st_size))
    if not tracks:
        raise ImportFailure(f"no {suffix} regular files in source: {source}")
    return tracks


def rollback(created_names, destination):
    """Remove only entries this run created inside the directory this run created."""
    problems = []
    for name in reversed(created_names):
        path = os.path.join(destination, name)
        if not os.path.lexists(path):
            continue
        try:
            os.unlink(path)
        except OSError as exc:
            problems.append(f"cannot remove {path}: {exc}")
    try:
        os.rmdir(destination)
    except OSError as exc:
        problems.append(f"cannot remove {destination}: {exc}")
    return problems


def link_tracks(record, tracks, source, dest_root):
    if not os.path.isdir(dest_root):
        raise ImportFailure(f"destination root is not a directory: {dest_root}")
    destination = os.path.join(dest_root, destination_name(record))
    if os.path.lexists(destination):
        raise ImportFailure(f"destination already exists: {destination}")

    found_count = len(tracks)
    expected_count = required_int(record, "audio_file_count", 1)
    if found_count != expected_count:
        raise ImportFailure(
            f"audio_file_count mismatch: expected {expected_count}, found {found_count}"
        )
    found_bytes = sum(size for _, _, size in tracks)
    expected_bytes = required_int(record, "audio_bytes", 0)
    if found_bytes != expected_bytes:
        raise ImportFailure(
            f"audio_bytes mismatch: expected {expected_bytes}, found {found_bytes}"
        )

    try:
        os.mkdir(destination)
    except OSError as exc:
        raise ImportFailure(f"cannot create destination {destination}: {exc}") from exc

    created_names = []
    try:
        for src_path, name, _ in tracks:
            target_name = name
            os.link(src_path, os.path.join(destination, target_name))
            created_names.append(target_name)
        sidecar = dict(record)
        sidecar["imported_by"] = IMPORTER_IDENTITY
        with open(os.path.join(destination, SIDECAR_NAME), "x", encoding="utf-8") as handle:
            created_names.append(SIDECAR_NAME)
            handle.write(json.dumps(sidecar, sort_keys=True, separators=(",", ":")) + "\n")
    except (OSError, UnicodeError, TypeError, ValueError) as exc:
        problems = rollback(created_names, destination)
        detail = f"; cleanup problems: {', '.join(problems)}" if problems else ""
        raise ImportFailure(f"failed to link audio or write sidecar: {exc}{detail}") from exc

    return destination, found_count, found_bytes


def main(argv=None):
    parser = FailClosedParser(
        description="Hardlink a free-audiobook MP3 set into an audiobook destination (offline)."
    )
    parser.add_argument("--record", metavar="FILE", required=True,
                        help="normalised record JSON from free-audiobook-metadata.py")
    parser.add_argument("--source", metavar="DIR", required=True,
                        help="qBit complete directory containing the downloaded MP3s")
    parser.add_argument("--dest-root", metavar="DIR", required=True,
                        help="root under which the destination directory is created")
    parser.add_argument("--suffix", metavar="EXT", default=DEFAULT_SUFFIX,
                        help=f"audio filename suffix to import (default: {DEFAULT_SUFFIX})")
    args = parser.parse_args(argv)
    if not args.suffix.startswith(".") or len(args.suffix) < 2:
        print(f"{PREFIX} invalid --suffix: {args.suffix!r}", file=sys.stderr)
        return 1
    try:
        record = load_record(args.record)
        tracks = source_mp3s(args.source, args.suffix)
        destination, linked_count, linked_bytes = link_tracks(
            record, tracks, args.source, args.dest_root
        )
    except ImportFailure as exc:
        print(f"{PREFIX} {exc}", file=sys.stderr)
        return 1
    sys.stdout.write(json.dumps(
        {"destination": destination, "linked_count": linked_count, "linked_bytes": linked_bytes},
        sort_keys=True, separators=(",", ":"),
    ) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
