#!/usr/bin/env python3
"""Render a new P3/P4 capture note from a transcript and its title spec.

Default mode is check/dry-run: the note is printed, never written. ``--apply``
creates exactly one new file in the operator-provided ``--out-dir`` and refuses
to overwrite anything. No vault root is baked into this script: the human
authorizes the destination directory out of band.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import unicodedata
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

SUPPORTED_LANGUAGES = ("es", "en")

EXIT_INPUT = 2
EXIT_WRITE = 4


class NoteError(Exception):
    """Validation failure; nothing has been written."""

    exit_code = EXIT_INPUT


class WriteError(NoteError):
    """New-file-only gate failure."""

    exit_code = EXIT_WRITE


def read_json(path: Path, label: str) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise NoteError(f"cannot read {label}: {path}") from exc
    if not isinstance(data, dict):
        raise NoteError(f"cannot read {label}: {path}")
    return data


def slugify(title: str) -> str:
    normalized = unicodedata.normalize("NFKD", title)
    ascii_title = "".join(
        char for char in normalized if not unicodedata.combining(char)
    ).encode("ascii", "ignore").decode("ascii")
    slug = re.sub(r"[^a-z0-9]+", "-", ascii_title.lower()).strip("-")
    if not slug:
        raise NoteError("spec metadata.title has no usable ASCII slug")
    return slug


def scalar(value: Any) -> str:
    return json.dumps(str(value), ensure_ascii=False)


def string_list(values: list[str]) -> str:
    return json.dumps(values, ensure_ascii=False)


def source_from_spec(spec: dict[str, Any]) -> tuple[str, str]:
    metadata = spec.get("metadata")
    metadata = metadata if isinstance(metadata, dict) else {}
    url = metadata.get("source_url")
    retrieved = ""
    provenance = spec.get("provenance")
    if isinstance(provenance, list):
        for entry in provenance:
            candidate = ""
            if isinstance(entry, str):
                candidate = entry
            elif isinstance(entry, dict):
                value = entry.get("url")
                if isinstance(value, str):
                    candidate = value
                value = entry.get("retrieved_at")
                if not retrieved and isinstance(value, str):
                    retrieved = value
            if not url and candidate:
                url = candidate
    return (url if isinstance(url, str) else ""), retrieved


def transcript_body(text: str) -> list[str]:
    lines = text.splitlines()
    if lines and lines[0].strip() == "---" and "---" in lines[1:]:
        lines = lines[lines.index("---", 1) + 1 :]
    body = [line.rstrip() for line in lines if line.strip()]
    if not body:
        raise NoteError("transcript has no timestamped lines")
    return body


def render_note(spec: dict[str, Any], text: str, transcript: Path, spec_path: Path) -> str:
    metadata = spec.get("metadata")
    if not isinstance(metadata, dict):
        raise NoteError("spec metadata is required")
    title = metadata.get("title")
    if not isinstance(title, str) or not title.strip():
        raise NoteError("spec metadata.title is required")
    title = title.strip()

    language = metadata.get("language")
    if not isinstance(language, str) or language not in SUPPORTED_LANGUAGES:
        raise NoteError(
            f"unsupported language {language!r} in spec "
            f"(supported: {', '.join(SUPPORTED_LANGUAGES)})"
        )

    slug = slugify(title)
    identity = spec.get("identity")
    p0 = identity.get("p0") if isinstance(identity, dict) else None
    note_id = p0 if isinstance(p0, str) and p0.strip() else f"podcast:{slug}"
    source_url, retrieved = source_from_spec(spec)
    paths = spec.get("paths")
    audio_name = ""
    if isinstance(paths, list) and paths and isinstance(paths[0], str):
        audio_name = Path(paths[0]).name
    area = spec.get("library")
    area = area if isinstance(area, str) and area.strip() else "podcasts"
    date_created = datetime.now(timezone.utc).date().isoformat()
    summary = f"Transcripción sin revisar de {title}"

    frontmatter = [
        ("id", scalar(note_id)),
        ("aliases", string_list([title])),
        ("tags", string_list(["podcast", "transcript", "draft-raw", language])),
        ("date_created", date_created),
        ("type", "fleeting"),
        ("status", "draft-raw"),
        ("domain", "podcast"),
        ("summary", scalar(summary)),
        ("area", scalar(area)),
        ("resource", scalar(source_url)),
    ]

    lines = ["---"]
    lines.extend(f"{key}: {value}" for key, value in frontmatter)
    lines.extend(["---", "", f"# {title}", "", "## Fuente y procedencia", ""])
    lines.append(f"- titulo: {scalar(title)}")
    lines.append(f"- idioma: {language}")
    if audio_name:
        lines.append(f"- audio: {scalar(audio_name)}")
    if source_url:
        lines.append(f"- fuente: {scalar(source_url)}")
        if retrieved:
            lines.append(f"- recuperado: {scalar(retrieved)}")
    else:
        lines.append("- fuente: no declarada en el spec")

    lines.extend(["", "## Transcripción con marcas de tiempo", ""])
    lines.extend(transcript_body(text))

    lines.extend(["", "# verificacion", ""])
    lines.append(
        f"- [x] transcripcion con marcas de tiempo: {transcript.name} (fuente: {spec_path.name})"
    )
    lines.append(
        f"- [x] idioma declarado en el spec: {language} (fuente: {spec_path.name})"
    )
    if source_url:
        lines.append(
            f"- [x] fuente declarada: {source_url} (fuente: {spec_path.name})"
        )
    else:
        lines.append("- [!] fuente declarada: ausente en el spec")
    lines.append(
        "- [!] P3 analisis/critica: pendiente de revision humana; sin afirmaciones inventadas"
    )
    lines.append(
        "- [!] P4 valoracion personal: pendiente de revision humana; sin afirmaciones inventadas"
    )
    lines.append(
        "- [!] resumen curado: pendiente; `summary` solo identifica la transcripcion sin revisar"
    )
    return "\n".join(lines) + "\n"


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Render a new Spanish-language P3/P4 capture note from a transcript "
            "and title spec. Dry-run by default; --apply creates one new file."
        )
    )
    parser.add_argument("--transcript", required=True, help="timestamped transcript Markdown")
    parser.add_argument("--spec", required=True, help="title.json with provenance")
    parser.add_argument("--out-dir", required=True, help="human-authorized destination directory")
    parser.add_argument(
        "--apply",
        action="store_true",
        help="create the note (default: check/dry-run, no writes)",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    transcript = Path(args.transcript)
    spec_path = Path(args.spec)
    out_dir = Path(args.out_dir)

    try:
        try:
            text = transcript.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError) as exc:
            raise NoteError(f"cannot read transcript: {transcript}") from exc

        spec = read_json(spec_path, "spec")
        note = render_note(spec, text, transcript, spec_path)
        target = out_dir / (slugify(str(spec["metadata"]["title"]).strip()) + ".md")

        if not args.apply:
            print(f"note (dry-run): {target}")
            print()
            sys.stdout.write(note)
            return 0

        out_dir.mkdir(parents=True, exist_ok=True)
        try:
            with target.open("x", encoding="utf-8") as handle:
                handle.write(note)
        except FileExistsError as exc:
            raise WriteError(f"note already exists: {target}") from exc
        except OSError as exc:
            raise WriteError(f"cannot write note {target}: {exc}") from exc
    except NoteError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return exc.exit_code

    print(f"note: {target}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
