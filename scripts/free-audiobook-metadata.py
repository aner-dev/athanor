#!/usr/bin/env python3
"""Derive one normalised free-audiobook record from an IA item JSON, offline.

Stdlib only; never opens a socket. Reads --input <file> or stdin and writes one
compact JSON object to stdout. Every derivation failure is fail-closed: exit 1,
diagnostic on stderr, nothing on stdout.
"""

import argparse
import hashlib
import json
import re
import sys
from datetime import datetime, timezone

MP3_FORMAT = "128Kbps MP3"
TORRENT_FORMAT = "Archive BitTorrent"
REQUIRED_METADATA = (
    "identifier", "title", "creator", "language", "licenseurl", "runtime", "description",
)
RUNTIME_RE = re.compile(r"^(\d+):([0-5]\d):([0-5]\d)$")
CAPTURED_AT_RE = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")
NARRATOR_RE = re.compile(
    r"Read in English by\s+(?P<names>.+?)(?:(?<=[A-Za-z]{2})\.(?=\s|$)|$)",
    re.IGNORECASE | re.DOTALL,
)
PREFIX = "free-audiobook-metadata:"


class IngestError(Exception):
    """A fail-closed derivation error, reported on stderr."""


def require_text(mapping, key):
    if not isinstance(mapping, dict) or key not in mapping:
        raise IngestError(f"missing required field: {key}")
    value = mapping[key]
    if not isinstance(value, str) or not value.strip():
        raise IngestError(f"missing required field: {key}")
    return value


def valid_captured_at(value):
    if CAPTURED_AT_RE.fullmatch(value) is None:
        return False
    try:
        datetime.strptime(value, "%Y-%m-%dT%H:%M:%SZ")
    except ValueError:
        return False
    return True


def parse_runtime(value):
    match = RUNTIME_RE.fullmatch(value.strip())
    if match is None:
        raise IngestError(f"malformed runtime (expected HH:MM:SS): {value!r}")
    hours, minutes, seconds = (int(part) for part in match.groups())
    return hours * 3600 + minutes * 60 + seconds


def parse_narrators(description):
    match = NARRATOR_RE.search(description.strip())
    if match is None:
        raise IngestError(
            "missing required field: description (no 'Read in English by ...' phrase)"
        )
    phrase = match.group("names").strip().rstrip(".").strip()
    narrators = [name.strip() for name in re.split(r",\s*|\s+and\s+", phrase) if name.strip()]
    narrators = [re.sub(r"^and\s+", "", name, flags=re.IGNORECASE).strip()
                 for name in narrators]
    narrators = [name for name in narrators if name]
    if not narrators:
        raise IngestError(
            "missing required field: description (no 'Read in English by ...' names)"
        )
    return narrators


def derive_audio(files):
    if not isinstance(files, list):
        raise IngestError(f"no files with format {MP3_FORMAT!r}")
    sizes = []
    for entry in files:
        if not isinstance(entry, dict) or entry.get("format") != MP3_FORMAT:
            continue
        size = entry.get("size")
        if not isinstance(size, int) or isinstance(size, bool) or size < 0:
            raise IngestError(f"invalid size in {MP3_FORMAT!r} file")
        sizes.append(size)
    if not sizes:
        raise IngestError(f"no files with format {MP3_FORMAT!r}")
    return sum(sizes), len(sizes)


def derive_torrent(files):
    if not isinstance(files, list):
        raise IngestError(f"no file with format {TORRENT_FORMAT!r}")
    torrent = next(
        (entry for entry in files
         if isinstance(entry, dict) and entry.get("format") == TORRENT_FORMAT),
        None,
    )
    if torrent is None:
        raise IngestError(f"no file with format {TORRENT_FORMAT!r}")
    return require_text(torrent, "name"), require_text(torrent, "btih")


def derive(item, source_sha256, captured_at):
    if not isinstance(item, dict):
        raise IngestError("input must be a JSON object")
    metadata = item.get("metadata")
    if not isinstance(metadata, dict):
        raise IngestError("missing required field: metadata")
    for field in REQUIRED_METADATA:
        require_text(metadata, field)

    audio_bytes, audio_file_count = derive_audio(item.get("files"))
    torrent_name, torrent_btih = derive_torrent(item.get("files"))
    return {
        "source": "archive.org",
        "source_id": metadata["identifier"],
        "title": metadata["title"],
        "author": metadata["creator"],
        "language": metadata["language"],
        "license_url": metadata["licenseurl"],
        "runtime_seconds": parse_runtime(metadata["runtime"]),
        "narrators": parse_narrators(metadata["description"]),
        "audio_bytes": audio_bytes,
        "audio_file_count": audio_file_count,
        "torrent_name": torrent_name,
        "torrent_btih": torrent_btih,
        "captured_at": captured_at,
        "source_sha256": source_sha256,
    }


def load_item(path):
    """Return (parsed item, sha256 of the exact bytes consumed)."""
    try:
        if path is None:
            raw = sys.stdin.buffer.read()
        else:
            with open(path, "rb") as handle:
                raw = handle.read()
        item = json.loads(raw.decode("utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise IngestError(f"cannot read input JSON: {exc}") from exc
    return item, hashlib.sha256(raw).hexdigest()


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Derive a normalised free-audiobook record from an IA item JSON (offline)."
    )
    parser.add_argument(
        "--input", metavar="FILE",
        help="Internet Archive item JSON file (default: stdin). No network calls.",
    )
    parser.add_argument(
        "--captured-at", metavar="ISO",
        help="provenance capture timestamp (default: current UTC ISO-8601 with Z)",
    )
    args = parser.parse_args(argv)
    captured_at = args.captured_at
    if captured_at is None:
        captured_at = (
            datetime.now(timezone.utc).replace(microsecond=0)
            .isoformat().replace("+00:00", "Z")
        )
    elif not valid_captured_at(captured_at):
        print(f"{PREFIX} invalid --captured-at (expected ISO-8601 UTC with Z): {captured_at!r}",
              file=sys.stderr)
        return 1
    try:
        item, source_sha256 = load_item(args.input)
        record = derive(item, source_sha256, captured_at)
    except IngestError as exc:
        print(f"{PREFIX} {exc}", file=sys.stderr)
        return 1
    sys.stdout.write(json.dumps(record, sort_keys=True, separators=(",", ":")) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
