#!/usr/bin/env python3
"""Read-only lexical lookup over curated spoken-source evidence.

Three vault subtrees are searched: ``anexos/fuentes-audio/`` (frozen source
snapshots), ``001 - captura/`` (capture notes and snippet worksheets), and
``200 - memoria/SILO - */**/*.md`` (curated atomic notes). The tool never
writes, never calls the network, and needs no credentials. Ranking is
deliberately lexical and deterministic: exact query phrase, then all terms,
then any term; ties prefer atomic, worksheet, capture, and finally snapshot.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any, Iterator

EXIT_OK = 0
EXIT_USAGE = 2

SNAPSHOT_DIR = "anexos/fuentes-audio"
CAPTURE_DIR = "001 - captura"
MEMORY_DIR = "200 - memoria"
SILO_PREFIX = "SILO - "
MANIFEST_NAME = "manifest.jsonl"
MAX_FILE_BYTES = 5 * 1024 * 1024
MAX_EXCERPT_CHARS = 160
TEXT_SUFFIXES = {".md", ".markdown", ".txt"}
EXCLUDED_DIRS = {"pkm-privado", ".git", ".obsidian"}
WORKSHEET_PATH_HINTS = ("worksheet", "snippet")
WORKSHEET_TYPES = {
    "worksheet", "snippet", "extracto", "literature", "evergreen",
    "atomic", "atomica",
}
FRONTMATTER_SOURCE_KEYS = ("source_id", "id", "identidad", "source")
# Legacy manifests use relpath/path; the curation CLI emits one key per
# artifact (snapshot, worksheet, capture) in the same JSONL record.
MANIFEST_PATH_KEYS = ("relpath", "path", "snapshot", "worksheet", "capture")
TIMESTAMP_RE = re.compile(r"^\[(\d{2}:\d{2}:\d{2})\]\s*")
LIMIT_RE = re.compile(r"^[1-9][0-9]*$")

RANK_VALUE = {"exact": 3, "all": 2, "any": 1}
SCOPE_VALUE = {"atomic": 0, "worksheet": 1, "capture": 2, "snapshot": 3}


class LookupParser(argparse.ArgumentParser):
    """Argparse with a single-line ``error: ...`` contract on stderr."""

    def error(self, message: str) -> None:
        self.exit(EXIT_USAGE, f"error: {message}\n")


def build_parser() -> LookupParser:
    parser = LookupParser(
        prog="spoken-source-lookup.py",
        description=(
            "Read-only keyword lookup over spoken-source snapshots, snippets "
            "and curated atomic notes."
        ),
        epilog=(
            "On equal match rank, surfaces are preferred in this order: "
            "atomic, worksheet, capture, snapshot. Atomic notes are searched "
            "under 200 - memoria/SILO - */**/*.md."
        ),
    )
    parser.add_argument("--vault", required=True, help="vault root directory")
    parser.add_argument("--query", required=True, help="text to search for")
    parser.add_argument("--source-id", default=None, help="restrict results to one source identity")
    parser.add_argument("--scope", default="all",
                        choices=("snapshot", "worksheet", "capture", "atomic", "all"),
                        help="surface to search (default: all)")
    parser.add_argument("--limit", default="20", help="maximum results (default: 20)")
    parser.add_argument("--format", default="text", choices=("text", "json"),
                        help="output format (default: text)")
    return parser


def fail(message: str) -> int:
    print(f"error: {message}", file=sys.stderr)
    return EXIT_USAGE


def read_text(path: Path) -> str | None:
    """Return UTF-8 text, or None for binary/undecodable files."""
    try:
        raw = path.read_bytes()
    except OSError:
        return None
    if b"\x00" in raw:
        return None
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        return None


def frontmatter(text: str) -> dict[str, str]:
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        return {}
    fields: dict[str, str] = {}
    for line in lines[1:]:
        if line.strip() == "---":
            break
        key, separator, value = line.partition(":")
        if not separator or not key.strip():
            continue
        fields[key.strip().lower().replace("-", "_")] = value.strip().strip("\"'")
    return fields


def load_manifest(vault: Path) -> dict[str, set[str]]:
    path = vault / SNAPSHOT_DIR / MANIFEST_NAME
    if not path.is_file() or path.is_symlink() or path.stat().st_size > MAX_FILE_BYTES:
        return {}
    text = read_text(path)
    if text is None:
        return {}
    mapping: dict[str, set[str]] = {}
    for line in text.splitlines():
        if not line.strip():
            continue
        try:
            record = json.loads(line)
        except json.JSONDecodeError:
            continue
        if not isinstance(record, dict):
            continue
        source_id = record.get("source_id", record.get("id"))
        if not isinstance(source_id, str) or not source_id.strip():
            continue
        for key in MANIFEST_PATH_KEYS:
            relpath = record.get(key)
            if not isinstance(relpath, str) or not relpath.strip():
                continue
            relpath = relpath.strip().replace("\\", "/")
            if not relpath.startswith((SNAPSHOT_DIR + "/", CAPTURE_DIR + "/")):
                relpath = f"{SNAPSHOT_DIR}/{relpath}"
            mapping.setdefault(relpath, set()).add(source_id.strip())
    return mapping


def iter_searchable(vault: Path, directory: Path, base_scope: str,
                    suffixes: set[str]) -> Iterator[tuple[Path, str, str]]:
    """Yield searchable files under one root with the shared safety filters."""
    if not directory.is_dir() or directory.is_symlink():
        return
    for path in sorted(directory.rglob("*"), key=lambda item: item.as_posix()):
        if path.is_symlink() or not path.is_file():
            continue
        relpath = path.relative_to(vault).as_posix()
        parts = relpath.split("/")
        if any(part in EXCLUDED_DIRS for part in parts[:-1]):
            continue
        if path.suffix.lower() not in suffixes:
            continue
        try:
            if path.stat().st_size > MAX_FILE_BYTES:
                continue
        except OSError:
            continue
        yield path, relpath, base_scope


def discover(vault: Path) -> Iterator[tuple[Path, str, str]]:
    """Yield (path, vault-relative POSIX path, base scope) for searchable files."""
    for directory, base_scope in (
        (vault / SNAPSHOT_DIR, "snapshot"),
        (vault / CAPTURE_DIR, "capture"),
    ):
        yield from iter_searchable(vault, directory, base_scope, TEXT_SUFFIXES)
    for path, relpath, _ in iter_searchable(
        vault, vault / MEMORY_DIR, "atomic", {".md"}
    ):
        parts = relpath.split("/")
        if len(parts) >= 3 and parts[1].startswith(SILO_PREFIX):
            yield path, relpath, "atomic"


def classify_scope(relpath: str, base_scope: str, fields: dict[str, str]) -> str:
    if base_scope == "atomic":
        return "atomic"
    lowered = relpath.casefold()
    if any(hint in lowered for hint in WORKSHEET_PATH_HINTS):
        return "worksheet"
    declared = " ".join(str(fields.get(key, "")) for key in ("type", "kind")).casefold()
    if any(kind in declared for kind in WORKSHEET_TYPES):
        return "worksheet"
    return base_scope


def is_curated(relpath: str, fields: dict[str, str]) -> bool:
    status = str(fields.get("status", "")).strip().casefold()
    return status in {"curated", "curada"} or "curad" in Path(relpath).name.casefold()


def source_ids(relpath: str, path: Path, fields: dict[str, str],
               manifest: dict[str, set[str]], scope: str) -> set[str]:
    declared = {fields[key] for key in FRONTMATTER_SOURCE_KEYS if fields.get(key)}
    ids = set(declared)
    # Atomic frontmatter is authoritative: a different declared source must not
    # leak through a filename that happens to match --source-id.
    if not (scope == "atomic" and declared):
        ids.add(path.stem)
    ids.update(manifest.get(relpath, set()))
    return ids


def rank_line(line: str, query: str, terms: list[str]) -> str | None:
    haystack = line.casefold()
    if query in haystack:
        return "exact"
    if all(term in haystack for term in terms):
        return "all"
    if any(term in haystack for term in terms):
        return "any"
    return None


def excerpt_of(line: str, timestamp: str | None) -> str:
    body = line[TIMESTAMP_RE.match(line).end():] if timestamp else line
    excerpt = " ".join(body.split())
    if len(excerpt) > MAX_EXCERPT_CHARS:
        return excerpt[:MAX_EXCERPT_CHARS - 3] + "..."
    return excerpt


def search(vault: Path, query: str, source_id: str | None,
           scope: str, limit: int) -> list[dict[str, Any]]:
    normalized_query = " ".join(query.split()).casefold()
    terms = normalized_query.split(" ")
    manifest = load_manifest(vault) if source_id else {}
    found: list[dict[str, Any]] = []

    for path, relpath, base_scope in discover(vault):
        text = read_text(path)
        if text is None:
            continue
        fields = frontmatter(text)
        effective_scope = classify_scope(relpath, base_scope, fields)
        if scope != "all" and effective_scope != scope:
            continue
        if source_id and source_id not in source_ids(
            relpath, path, fields, manifest, effective_scope
        ):
            continue
        curated = is_curated(relpath, fields)
        for number, raw_line in enumerate(text.splitlines(), start=1):
            rank = rank_line(raw_line, normalized_query, terms)
            if rank is None:
                continue
            match = TIMESTAMP_RE.match(raw_line)
            timestamp = match.group(1) if match else None
            found.append({
                "path": relpath,
                "line": number,
                "timestamp": timestamp,
                "rank": rank,
                "scope": effective_scope,
                "excerpt": excerpt_of(raw_line, timestamp),
                "_curated": curated,
            })

    found.sort(key=lambda item: (
        -RANK_VALUE[item["rank"]],
        SCOPE_VALUE[item["scope"]],
        0 if item["_curated"] else 1,
        item["path"],
        item["line"],
    ))
    results = found[:limit]
    for item in results:
        del item["_curated"]
    return results


def emit_text(results: list[dict[str, Any]]) -> None:
    lines = [f"results: {len(results)}"]
    for item in results:
        lines.append(
            f"{item['path']}:{item['line']}: "
            f"[{item['timestamp'] or '-'}] "
            f"[{item['rank']}] [{item['scope']}] {item['excerpt']}"
        )
    sys.stdout.write("\n".join(lines) + "\n")


def emit_json(query: str, scope: str, source_id: str | None, limit: int,
              results: list[dict[str, Any]]) -> None:
    payload = {
        "query": query,
        "scope": scope,
        "source_id": source_id,
        "limit": limit,
        "count": len(results),
        "results": results,
    }
    sys.stdout.write(json.dumps(payload, ensure_ascii=False, indent=2) + "\n")


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    vault_arg = args.vault
    vault = Path(vault_arg).expanduser()
    if not vault.is_dir():
        return fail(f"vault directory not found: {vault_arg}")
    query = args.query.strip()
    if not query:
        return fail("query must not be empty")
    if not LIMIT_RE.fullmatch(args.limit):
        return fail("--limit must be a positive integer")
    limit = int(args.limit)
    source_id = args.source_id.strip() if args.source_id else None
    if source_id == "":
        source_id = None

    results = search(vault, query, source_id, args.scope, limit)
    if args.format == "json":
        emit_json(query, args.scope, source_id, limit, results)
    else:
        emit_text(results)
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
