#!/usr/bin/env python3
"""Turn a raw timestamped transcript into PKM source-snapshot artifacts.

Modes (mutually exclusive, required):
  --check    validate input and destination; print one summary line; never write
  --dry-run  validate and print the planned artifact paths; never write
  --apply    create the four new files (new-file-only, append manifest once)

Input contract for the transcript Markdown:
  * YAML-shaped frontmatter between two ``---`` lines with scalar ``key: value``
    pairs; ``id`` (or ``source_id``) must equal ``--source-id``; ``language``,
    ``model``/``transcript_model`` and ``date``/``date_created`` are optional.
  * Body after the closing delimiter contains only ``[HH:MM:SS] text`` lines
    and blank lines. The body is copied byte-for-byte into the snapshot.

No vault root is baked in: the human passes an authorized ``--out-dir``.
No credentials, network sockets, ABS/API calls, vault writes outside that
directory, atomic notes, commits or pushes are performed.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
import unicodedata
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

EXIT_INPUT = 2
EXIT_DUPLICATE = 3
EXIT_WRITE = 4

SUPPORTED_LANGUAGES = ("en", "es")
SOURCE_ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._:-]*$")
FRONT_KEY_RE = re.compile(r"^[a-z][a-z0-9_]*$")
TIMESTAMP_RE = re.compile(r"^\[(\d{2}):([0-5]\d):([0-5]\d)\]\s+(\S.*)$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


class CurateError(Exception):
    """Input validation failure; nothing has been written."""

    exit_code = EXIT_INPUT


class DuplicateError(CurateError):
    """source_id already declared in the destination manifest."""

    exit_code = EXIT_DUPLICATE


class WriteError(CurateError):
    """New-file-only gate or filesystem write failure."""

    exit_code = EXIT_WRITE


@dataclass(frozen=True)
class Snippet:
    index: int
    seconds: int
    line: str


@dataclass(frozen=True)
class Transcript:
    path: Path
    raw: bytes
    frontmatter: dict[str, str]
    body: str
    lines: list[Snippet]


@dataclass(frozen=True)
class Artifacts:
    snapshot: Path
    worksheet: Path
    manifest: Path
    capture: Path


def scalar(value: Any) -> str:
    if isinstance(value, int) and not isinstance(value, bool):
        return str(value)
    return json.dumps(str(value), ensure_ascii=False)


def frontmatter_text(pairs: list[tuple[str, Any]]) -> str:
    lines = ["---"]
    lines.extend(f"{key}: {scalar(value)}" for key, value in pairs)
    lines.append("---")
    return "\n".join(lines) + "\n"


def unquote(value: str) -> str:
    value = value.strip()
    if len(value) >= 2 and value[0] == value[-1] and value[0] in ('"', "'"):
        if value[0] == '"':
            try:
                decoded = json.loads(value)
                return decoded if isinstance(decoded, str) else value[1:-1]
            except json.JSONDecodeError:
                return value[1:-1]
        return value[1:-1]
    return value


def split_transcript(path: Path) -> tuple[dict[str, str], str, bytes]:
    try:
        raw = path.read_bytes()
    except OSError as exc:
        raise CurateError(f"cannot read transcript: {path}") from exc
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise CurateError(f"cannot decode transcript: {path}") from exc

    lines = text.splitlines(keepends=True)
    if not lines or lines[0].rstrip("\r\n") != "---":
        raise CurateError(f"invalid frontmatter: missing opening delimiter in {path}")
    closing = None
    for index in range(1, len(lines)):
        if lines[index].rstrip("\r\n") == "---":
            closing = index
            break
    if closing is None:
        raise CurateError(f"invalid frontmatter: missing closing delimiter in {path}")

    values: dict[str, str] = {}
    for raw_line in lines[1:closing]:
        line = raw_line.rstrip("\r\n")
        if not line.strip():
            continue
        key, separator, value = line.partition(":")
        if not separator or not FRONT_KEY_RE.fullmatch(key.strip()):
            raise CurateError(f"invalid frontmatter: malformed line in {path}: {line!r}")
        if key.strip() in values:
            raise CurateError(f"invalid frontmatter: duplicate key {key.strip()!r} in {path}")
        cleaned = unquote(value)
        if not cleaned:
            raise CurateError(f"invalid frontmatter: empty value for {key.strip()!r} in {path}")
        values[key.strip()] = cleaned

    body = "".join(lines[closing + 1 :])
    return values, body, raw


def parse_body(body: str) -> list[Snippet]:
    snippets: list[Snippet] = []
    for number, line in enumerate(body.splitlines(), start=1):
        if not line.strip():
            continue
        match = TIMESTAMP_RE.fullmatch(line.rstrip())
        if not match:
            raise CurateError(f"invalid transcript body: line {number} is not timestamped")
        hours, minutes, seconds, _text = match.groups()
        snippets.append(
            Snippet(
                index=len(snippets),
                seconds=int(hours) * 3600 + int(minutes) * 60 + int(seconds),
                line=line,
            )
        )
    if not snippets:
        raise CurateError("invalid transcript body: no timestamped lines")
    return snippets


def load_transcript(path: Path, source_id: str) -> Transcript:
    frontmatter, body, raw = split_transcript(path)
    declared = {
        key: frontmatter[key]
        for key in ("id", "source_id")
        if key in frontmatter
    }
    if not declared:
        raise CurateError("invalid frontmatter: missing source id (id or source_id)")
    for key, value in declared.items():
        if value != source_id:
            raise CurateError(
                f"source-id mismatch: transcript {key}={value!r}, requested {source_id!r}"
            )
    snippets = parse_body(body)
    return Transcript(path=path, raw=raw, frontmatter=frontmatter, body=body, lines=snippets)


def slugify(title: str) -> str:
    normalized = unicodedata.normalize("NFKD", title)
    ascii_title = "".join(
        char for char in normalized if not unicodedata.combining(char)
    ).encode("ascii", "ignore").decode("ascii")
    slug = re.sub(r"[^a-z0-9]+", "-", ascii_title.lower()).strip("-")
    if not slug:
        raise CurateError("invalid title: no usable ASCII slug")
    return slug


def resolve_language(frontmatter: dict[str, str], cli_language: str | None) -> str:
    declared = frontmatter.get("language")
    for value, origin in ((cli_language, "cli"), (declared, "transcript")):
        if value is not None and value not in SUPPORTED_LANGUAGES:
            raise CurateError(
                f"unsupported language: {value} (supported: {', '.join(SUPPORTED_LANGUAGES)})"
            )
    if cli_language and declared and cli_language != declared:
        raise CurateError(
            f"language mismatch: transcript={declared}, cli={cli_language}"
        )
    language = cli_language or declared
    if not language:
        raise CurateError(
            "language is required: declare --language or transcript frontmatter language"
        )
    return language


def resolve_model(frontmatter: dict[str, str], cli_model: str | None) -> str:
    if cli_model:
        return cli_model
    return frontmatter.get("model") or frontmatter.get("transcript_model") or ""


def resolve_date(frontmatter: dict[str, str]) -> str:
    value = frontmatter.get("date") or frontmatter.get("date_created")
    if not value:
        return datetime.now(timezone.utc).date().isoformat()
    if not DATE_RE.fullmatch(value):
        raise CurateError("invalid frontmatter: date must be YYYY-MM-DD")
    return value


def select_snippets(lines: list[Snippet], count: int) -> list[Snippet]:
    if count > len(lines):
        raise CurateError(
            f"snippet-count {count} exceeds {len(lines)} timestamped lines"
        )
    first, last = lines[0].seconds, lines[-1].seconds
    span = last - first
    chosen: list[int] = []
    for position in range(count):
        if count == 1:
            target = first + span // 2
            numerator = target
            denominator = 1
        else:
            # Compare abs(seconds - target) without floating-point drift.
            target_scaled = first * (count - 1) + span * position
            numerator = target_scaled
            denominator = count - 1
        best = None
        for snippet in lines:
            if snippet.index in chosen:
                continue
            distance = abs(snippet.seconds * denominator - numerator)
            key = (distance, snippet.index)
            if best is None or key < best[0]:
                best = (key, snippet.index)
        assert best is not None
        chosen.append(best[1])
    return [line for line in lines if line.index in set(chosen)]


def artifact_paths(out_dir: Path, slug: str, date: str) -> Artifacts:
    sources = out_dir / "anexos" / "fuentes-audio"
    return Artifacts(
        snapshot=sources / f"{slug}.md",
        worksheet=sources / f"{slug}.worksheet.md",
        manifest=sources / "manifest.jsonl",
        capture=out_dir / "001 - captura" / f"{date}-{slug}.md",
    )


def check_manifest(path: Path, source_id: str) -> None:
    if not path.exists():
        return
    if not path.is_file():
        raise CurateError(f"manifest is not a file: {path}")
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        raise CurateError(f"cannot read manifest: {path}") from exc
    for number, line in enumerate(text.splitlines(), start=1):
        if not line.strip():
            continue
        try:
            entry = json.loads(line)
        except json.JSONDecodeError as exc:
            raise CurateError(f"invalid manifest line {number} in {path}") from exc
        if not isinstance(entry, dict):
            raise CurateError(f"invalid manifest line {number} in {path}")
        if entry.get("id") == source_id or entry.get("source_id") == source_id:
            raise DuplicateError(f"duplicate source_id: {source_id}")


def preflight_outputs(paths: Artifacts) -> None:
    for path in (paths.snapshot, paths.worksheet, paths.capture):
        if path.exists():
            raise WriteError(f"output already exists: {path}")


def render_snapshot(pairs: list[tuple[str, Any]], body: str) -> str:
    return frontmatter_text(pairs) + body


def render_worksheet(pairs: list[tuple[str, Any]], title: str,
                     snippets: list[Snippet]) -> str:
    parts = [
        frontmatter_text(pairs),
        f"# Worksheet de snippets — {title}",
        "",
        "Candidatos de evidencia; sin afirmaciones ni interpretación.",
        "",
    ]
    for snippet in snippets:
        parts.extend(
            [
                f"## derived/t3 — {snippet.line.split(']', 1)[0][1:]}",
                "",
                snippet.line,
                "",
            ]
        )
    return "\n".join(parts) + "\n"


def render_capture(pairs: list[tuple[str, Any]], title: str,
                   paths: Artifacts) -> str:
    out_dir = paths.snapshot.parents[2]
    lines = [
        frontmatter_text(pairs),
        f"# {title} — captura",
        "",
        f"- raw_ref: {paths.snapshot.relative_to(out_dir)}",
        f"- worksheet_ref: {paths.worksheet.relative_to(out_dir)}",
        f"- source_id: {pairs[2][1]}",
        f"- sha256: {pairs[4][1]}",
        "",
        "Notas atómicas: pendientes de revisión humana; no se crean automáticamente.",
    ]
    return "\n".join(lines) + "\n"


def manifest_line(entry: dict[str, Any]) -> str:
    return json.dumps(entry, ensure_ascii=False) + "\n"


def build_plan(args: argparse.Namespace) -> tuple[Artifacts, str, str, str, str, list[Snippet]]:
    if not SOURCE_ID_RE.fullmatch(args.source_id):
        raise CurateError(f"invalid source-id: {args.source_id!r}")
    if not args.title.strip() or "\n" in args.title or "\r" in args.title:
        raise CurateError("invalid title: must be a single non-empty line")
    if not args.source_url.strip() or any(char.isspace() for char in args.source_url):
        raise CurateError("invalid source-url: must be a single non-empty URI")
    if args.snippet_count < 1:
        raise CurateError("snippet-count must be a positive integer")

    slug = slugify(args.title.strip())
    transcript = load_transcript(Path(args.transcript), args.source_id)
    language = resolve_language(transcript.frontmatter, args.language)
    model = resolve_model(transcript.frontmatter, args.model)
    date = resolve_date(transcript.frontmatter)
    snippets = select_snippets(transcript.lines, args.snippet_count)
    digest = hashlib.sha256(transcript.raw).hexdigest()
    paths = artifact_paths(Path(args.out_dir), slug, date)

    check_manifest(paths.manifest, args.source_id)
    preflight_outputs(paths)

    snapshot_pairs: list[tuple[str, Any]] = [
        ("id", args.source_id),
        ("title", args.title.strip()),
        ("source_url", args.source_url),
        ("source_id", args.source_id),
        ("sha256", digest),
        ("language", language),
        ("model", model),
        ("status", "source-snapshot"),
    ]
    worksheet_pairs: list[tuple[str, Any]] = [
        ("id", f"{args.source_id}:worksheet"),
        ("source_id", args.source_id),
        ("title", args.title.strip()),
        ("sha256", digest),
        ("language", language),
        ("model", model),
        ("status", "derived/t3"),
        ("kind", "snippet-worksheet"),
        ("snippet_count", len(snippets)),
    ]
    capture_pairs: list[tuple[str, Any]] = [
        ("id", f"{args.source_id}:capture"),
        ("title", args.title.strip()),
        ("source_id", args.source_id),
        ("source_url", args.source_url),
        ("sha256", digest),
        ("date", date),
        ("type", "fleeting"),
        ("status", "routing-stub"),
    ]

    snapshot_text = render_snapshot(snapshot_pairs, transcript.body)
    worksheet_text = render_worksheet(worksheet_pairs, args.title.strip(), snippets)
    capture_text = render_capture(capture_pairs, args.title.strip(), paths)
    entry = {
        "id": args.source_id,
        "source_id": args.source_id,
        "title": args.title.strip(),
        "source_url": args.source_url,
        "sha256": digest,
        "slug": slug,
        "language": language,
        "model": model,
        "status": "source-snapshot",
        "snapshot": str(paths.snapshot.relative_to(Path(args.out_dir))),
        "worksheet": str(paths.worksheet.relative_to(Path(args.out_dir))),
        "capture": str(paths.capture.relative_to(Path(args.out_dir))),
        "date": date,
    }
    return paths, snapshot_text, worksheet_text, capture_text, manifest_line(entry), snippets


def apply(paths: Artifacts, snapshot_text: str, worksheet_text: str,
          capture_text: str, manifest_entry: str) -> None:
    for path, text in (
        (paths.snapshot, snapshot_text),
        (paths.worksheet, worksheet_text),
        (paths.capture, capture_text),
    ):
        try:
            path.parent.mkdir(parents=True, exist_ok=True)
        except OSError as exc:
            raise WriteError(f"cannot create directory {path.parent}: {exc}") from exc
        try:
            with path.open("x", encoding="utf-8", newline="") as handle:
                handle.write(text)
        except FileExistsError as exc:
            raise WriteError(f"output already exists: {path}") from exc
        except OSError as exc:
            raise WriteError(f"cannot write {path}: {exc}") from exc
        print(f"wrote: {path}")

    try:
        paths.manifest.parent.mkdir(parents=True, exist_ok=True)
        with paths.manifest.open("a", encoding="utf-8", newline="") as handle:
            handle.write(manifest_entry)
    except OSError as exc:
        raise WriteError(f"cannot append manifest {paths.manifest}: {exc}") from exc
    print(f"appended: {paths.manifest}")


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Curate a raw timestamped transcript into a frozen source snapshot, "
            "a derived snippet worksheet, a capture routing stub and one "
            "append-only manifest line. Never writes atomic notes."
        ),
        epilog=(
            "--check and --dry-run are socket-free and filesystem-read-only. "
            "--apply creates new files only and refuses duplicate source_id."
        ),
    )
    modes = parser.add_mutually_exclusive_group(required=True)
    modes.add_argument("--check", action="store_true", help="validate and print a summary")
    modes.add_argument("--dry-run", action="store_true", help="print planned artifact paths")
    modes.add_argument("--apply", action="store_true", help="create the four artifacts")
    parser.add_argument("--transcript", required=True, metavar="MD", help="raw timestamped transcript")
    parser.add_argument("--title", required=True, metavar="TITLE", help="source title")
    parser.add_argument("--source-url", required=True, metavar="URL", help="source URL")
    parser.add_argument("--source-id", required=True, metavar="ID", help="stable source identity")
    parser.add_argument("--out-dir", required=True, metavar="DIR", help="human-authorized output directory")
    parser.add_argument("--model", metavar="MODEL", help="transcription model (provenance metadata)")
    parser.add_argument("--language", metavar="LANG", help="declared language (en or es)")
    parser.add_argument(
        "--snippet-count", type=int, default=5, metavar="N",
        help="number of time-spread snippet candidates (default: 5)",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        paths, snapshot_text, worksheet_text, capture_text, manifest_entry, snippets = build_plan(args)
        if args.check:
            digest_line = next(
                line for line in snapshot_text.splitlines() if line.startswith("sha256:")
            )
            digest = unquote(digest_line.partition(":")[2])
            print(
                f"ok {args.source_id} {paths.snapshot.stem} "
                f"sha256={digest} snippets={len(snippets)}"
            )
        elif args.dry_run:
            print(f"dry-run: {paths.snapshot}")
            print(f"dry-run: {paths.worksheet}")
            print(f"dry-run: {paths.capture}")
            print(f"dry-run: {paths.manifest} (append)")
            print("dry-run: no files written")
        else:
            apply(paths, snapshot_text, worksheet_text, capture_text, manifest_entry)
    except CurateError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return exc.exit_code
    return 0


if __name__ == "__main__":
    sys.exit(main())
