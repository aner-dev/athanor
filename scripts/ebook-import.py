#!/usr/bin/env python3
"""In-pod ebook importer: hardlink staged documents into the Komga library.

Runs INSIDE the throwaway ingest pod (copied to /tmp by the orchestrator).
Validates the provenance record, creates the destination directory and
hardlinks every staged file into it, then writes the machine sidecar and
the human .bib.md stub. Bytes are never rewritten and filenames are never
changed: link(2) on the same vfsmount keeps inode identity.

Usage:
    python3 /tmp/ebook-import.py --record '<json>' --source <dir>
        --dest-root /data/media --area <area-or-empty> --suffix .pdf
"""

import argparse
import hashlib
import json
import os
import sys
from pathlib import Path

REQUIRED_RECORD_KEYS = (
    "title",
    "author",
    "doc_file_count",
    "doc_bytes",
    "source_sha256",
    "captured_at",
)


def die(msg):
    print(f"ebook-import: error: {msg}", file=sys.stderr)
    return 1


def main(argv=None):
    parser = argparse.ArgumentParser(description="Hardlink staged ebooks into the library")
    parser.add_argument("--record", required=True, help="Provenance record JSON")
    parser.add_argument("--source", required=True, help="Staging directory with the files")
    parser.add_argument("--dest-root", required=True, help="Claim root, e.g. /data/media")
    parser.add_argument("--area", default="", help="Area subdir under ebooks (may be empty)")
    parser.add_argument("--suffix", required=True, help="Document extension, e.g. .pdf")
    args = parser.parse_args(argv)

    try:
        record = json.loads(args.record)
    except json.JSONDecodeError as exc:
        return die(f"record is not valid JSON: {exc}")

    missing = [k for k in REQUIRED_RECORD_KEYS if k not in record]
    if missing:
        return die(f"record missing keys: {', '.join(missing)}")

    source = Path(args.source)
    if not source.is_dir():
        return die(f"source is not a directory: {source}")

    files = sorted(p for p in source.iterdir() if p.is_file() and p.suffix == args.suffix)
    if len(files) != record["doc_file_count"]:
        return die(
            f"staged file count {len(files)} != record doc_file_count "
            f"{record['doc_file_count']}"
        )

    total = sum(p.stat().st_size for p in files)
    if total != record["doc_bytes"]:
        return die(f"staged bytes {total} != record doc_bytes {record['doc_bytes']}")

    dirname = f"{record['title']} - {record['author']}"
    dest = Path(args.dest_root) / "books" / "ebooks"
    if args.area:
        dest = dest / args.area
    dest = dest / dirname
    dest.mkdir(parents=True, exist_ok=True)

    for path in files:
        target = dest / path.name
        if target.exists():
            if target.stat().st_ino == path.stat().st_ino:
                continue
            return die(f"destination already has a different file: {target}")
        os.link(path, target)

    sidecar = dest / ".ebook-ingest.json"
    sidecar.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")

    bib = dest / ".bib.md"
    bib.write_text(
        f"# {record['title']}\n\n"
        f"- Author: {record['author']}\n"
        f"- Source URL: {record.get('source_url', 'local-manual')}\n"
        f"- License/rights note: {record.get('license', 'local-manual')}\n"
        f"- SHA256: {record['source_sha256']}\n"
        f"- Ingested: {record['captured_at']} via ebook:ingest ({record.get('source_id', '')})\n",
        encoding="utf-8",
    )

    digest = hashlib.sha256()
    for path in sorted(dest.iterdir()):
        if path.is_file() and path.suffix == args.suffix:
            digest.update(path.name.encode("utf-8"))
    print(f"ebook-import: ok dest={dest} files={len(files)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
