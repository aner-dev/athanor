#!/usr/bin/env python3
"""Local-first YouTube video → text → PKM Markdown lane.

``--check`` and ``--dry-run`` only validate the URL, language, optional section
and operator-supplied directories: they never spawn a downloader and never
touch the network. ``--apply`` asks yt-dlp for full metadata and a native
audio-only download (optionally limited to ``--section``/``--max-seconds``),
delegates transcription to scripts/podcast-transcribe.py and note creation to
scripts/podcast-vault-note.py, then prints a compact JSON summary.

Audio is downloaded as ``bestaudio/best`` with no re-encode: yt-dlp's native
container (typically ``.webm`` or ``.m4a``) is kept as-is in the cache and
discovered after the download by globbing ``<video_id>.*``.

There is no credential surface here: no ABS token, no API key, no paid STT.
The note destination is always an operator-provided ``--out-dir``; no vault
root is baked into this script.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unicodedata
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from urllib.parse import parse_qs, urlparse

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_DOWNLOADER = "yt-dlp"
DEFAULT_TRANSCRIBER = str(REPO_ROOT / "scripts" / "podcast-transcribe.py")
DEFAULT_NOTE_WRITER = str(REPO_ROOT / "scripts" / "podcast-vault-note.py")

VIDEO_ID_RE = re.compile(r"^[A-Za-z0-9_-]{11}$")
YOUTUBE_HOSTS = ("youtube.com", "www.youtube.com", "m.youtube.com", "youtu.be")
LANGUAGES = ("es", "en")
LANGUAGE_OPTIONS = ("auto",) + LANGUAGES
AUDIO_SIDECAR_SUFFIXES = {".md", ".json", ".jsonl", ".log"}

EXIT_RUNTIME = 1
EXIT_INPUT = 2
EXIT_EXISTS = 4


class LaneError(Exception):
    """Validation failure; nothing has been written."""

    exit_code = EXIT_INPUT


class ApplyError(LaneError):
    """Runtime failure during an apply run."""

    exit_code = EXIT_RUNTIME


class ExistingNoteError(LaneError):
    """New-file-only gate failure."""

    exit_code = EXIT_EXISTS


def parse_video_id(url: str) -> str | None:
    """Return the 11-character YouTube video id, or None for any other URL."""

    try:
        parts = urlparse(url.strip())
    except ValueError:
        return None
    if parts.scheme not in ("http", "https") or not parts.hostname:
        return None
    host = parts.hostname.lower()
    if host not in YOUTUBE_HOSTS:
        return None

    candidate = ""
    if host == "youtu.be":
        candidate = parts.path.strip("/").split("/", 1)[0]
    elif parts.path.rstrip("/") == "/watch":
        candidate = parse_qs(parts.query).get("v", [""])[0]
    else:
        match = re.fullmatch(r"/(?:shorts|live|embed)/([^/]+)", parts.path)
        if match:
            candidate = match.group(1)

    return candidate if VIDEO_ID_RE.fullmatch(candidate) else None


def parse_timestamp_part(value: str) -> int | None:
    """Parse seconds, M:SS or H:MM:SS into a non-negative second count."""

    parts = value.split(":")
    if not 1 <= len(parts) <= 3:
        return None
    if any(re.fullmatch(r"[0-9]+", part) is None for part in parts):
        return None
    numbers = [int(part) for part in parts]
    if len(parts) >= 2 and numbers[-1] >= 60:
        return None
    if len(parts) == 3 and numbers[-2] >= 60:
        return None
    total = 0
    for number in numbers:
        total = total * 60 + number
    return total


def invalid_section(value: str) -> LaneError:
    return LaneError(
        f"invalid section {value!r}: expected START-END with end > start "
        "(seconds, M:SS or H:MM:SS)"
    )


def parse_section(value: str) -> str:
    """Normalize START-END to yt-dlp's canonical ``start-end`` seconds form."""

    if not value or value != value.strip():
        raise invalid_section(value)
    if "-" in value:
        if value.count("-") != 1:
            raise invalid_section(value)
        start_text, end_text = value.split("-", 1)
    elif value.count(":") == 3:
        # The documented 00:00:03:00 spelling is 00:00 followed by 03:00.
        groups = value.split(":")
        start_text = ":".join(groups[:2])
        end_text = ":".join(groups[2:])
    else:
        raise invalid_section(value)
    if not start_text or not end_text:
        raise invalid_section(value)
    start = parse_timestamp_part(start_text)
    end = parse_timestamp_part(end_text)
    if start is None or end is None or end <= start:
        raise invalid_section(value)
    return f"{start}-{end}"


def parse_max_seconds(value: str) -> str:
    """Translate a positive integer N into the section ``0-N``."""

    if re.fullmatch(r"[0-9]+", value) is None or int(value) <= 0:
        raise LaneError(
            f"invalid --max-seconds {value!r}: positive integer required"
        )
    return f"0-{int(value)}"


def validate(args: argparse.Namespace) -> tuple[str, str, Path, Path, str | None]:
    url = args.url.strip()
    video_id = parse_video_id(url)
    if video_id is None:
        raise LaneError(f"invalid YouTube URL: {args.url}")

    if args.language not in LANGUAGE_OPTIONS:
        raise LaneError(
            f"unsupported language {args.language!r} "
            f"(supported: {', '.join(LANGUAGE_OPTIONS)})"
        )

    out_dir = Path(args.out_dir)
    cache_dir = Path(args.cache_dir)
    if not out_dir.is_dir():
        raise LaneError(f"output directory does not exist: {out_dir}")
    if not cache_dir.is_dir():
        raise LaneError(f"cache directory does not exist: {cache_dir}")

    if args.section is not None and args.max_seconds is not None:
        raise LaneError("--section and --max-seconds are mutually exclusive")
    section: str | None = None
    if args.section is not None:
        section = parse_section(args.section)
    elif args.max_seconds is not None:
        section = parse_max_seconds(args.max_seconds)
    return url, video_id, out_dir, cache_dir, section


def resolve_command(kind: str, value: str) -> list[str]:
    """Resolve an injectable executable without reading any credential."""

    path = Path(value)
    if not path.is_absolute() and "/" not in value:
        found = shutil.which(value)
        if found:
            path = Path(found)
    if not path.is_file():
        raise LaneError(f"{kind} executable not found: {value}")
    if path.suffix == ".py":
        return [sys.executable, "-B", str(path)]
    if not os.access(path, os.X_OK):
        raise LaneError(f"{kind} executable is not executable: {value}")
    return [str(path)]


def run_command(command: list[str], label: str) -> subprocess.CompletedProcess[str]:
    try:
        return subprocess.run(command, capture_output=True, text=True, check=False)
    except OSError as exc:
        raise ApplyError(f"{label} could not be started: {exc}") from exc


def failure_detail(completed: subprocess.CompletedProcess[str]) -> str:
    text = completed.stderr.strip() or completed.stdout.strip()
    return text or f"exit {completed.returncode}"


def find_existing_video_note(out_dir: Path, video_id: str) -> Path | None:
    """Dedup by video_id before spending any download/CPU work."""

    stem = f"youtube-{video_id.lower()}"
    matches = sorted(
        path
        for path in out_dir.iterdir()
        if path.is_file()
        and path.suffix == ".md"
        and (path.name.startswith(stem + "-") or path.name == stem + ".md")
    )
    return matches[0] if matches else None


def discover_audio_files(cache_dir: Path, video_id: str) -> list[Path]:
    """Find the one native audio file, ignoring lane-owned sidecars."""

    return sorted(
        path
        for path in cache_dir.glob(f"{video_id}.*")
        if path.is_file() and path.suffix.lower() not in AUDIO_SIDECAR_SUFFIXES
    )


def slugify(title: str) -> str:
    """Match scripts/podcast-vault-note.py's note filename derivation."""

    normalized = unicodedata.normalize("NFKD", title)
    ascii_title = "".join(
        char for char in normalized if not unicodedata.combining(char)
    ).encode("ascii", "ignore").decode("ascii")
    slug = re.sub(r"[^a-z0-9]+", "-", ascii_title.lower()).strip("-")
    if not slug:
        raise ApplyError("title has no usable ASCII slug")
    return slug


def fetch_metadata(command: list[str], url: str) -> dict[str, Any]:
    completed = run_command(
        command + ["--dump-single-json", "--skip-download", "--no-playlist", url],
        "metadata fetch",
    )
    if completed.returncode != 0:
        raise ApplyError(f"metadata fetch failed: {failure_detail(completed)}")
    try:
        data = json.loads(completed.stdout)
    except json.JSONDecodeError as exc:
        raise ApplyError("metadata fetch did not return JSON") from exc
    if not isinstance(data, dict):
        raise ApplyError("metadata fetch did not return a JSON object")
    return data


def resolve_language(requested: str, metadata: dict[str, Any]) -> str:
    if requested != "auto":
        return requested
    candidate = metadata.get("language")
    if isinstance(candidate, str):
        candidate = candidate.strip().lower()
        if candidate in LANGUAGES:
            return candidate
    # Whisper needs an explicit es|en in the existing spec contract. Guessing
    # Spanish for arbitrary creators would silently corrupt language metadata.
    raise LaneError(
        "cannot infer language from metadata; pass --language es|en"
    )


def download_audio(
    command: list[str], url: str, video_id: str, cache_dir: Path,
    section: str | None,
) -> Path:
    template = cache_dir / f"{video_id}.%(ext)s"
    download_args = ["-f", "bestaudio/best", "--no-playlist"]
    if section is not None:
        download_args += ["--download-sections", f"*{section}"]
    download_args += ["-o", str(template), url]
    completed = run_command(command + download_args, "audio download")
    if completed.returncode != 0:
        raise ApplyError(f"audio download failed: {failure_detail(completed)}")

    candidates = discover_audio_files(cache_dir, video_id)
    if not candidates:
        raise ApplyError(f"audio file not found: {cache_dir / (video_id + '.*')}")
    if len(candidates) > 1:
        names = ", ".join(path.name for path in candidates)
        raise ApplyError(
            f"multiple audio candidates for {video_id}: {names}"
        )
    return candidates[0]


def apply(args: argparse.Namespace, url: str, video_id: str, out_dir: Path,
          cache_dir: Path, section: str | None) -> int:
    existing = find_existing_video_note(out_dir, video_id)
    if existing is not None:
        raise ExistingNoteError(f"note already exists: {existing}")

    commands = {
        "downloader": resolve_command("downloader", args.downloader),
        "transcriber": resolve_command("transcriber", args.transcriber),
        "note-writer": resolve_command("note-writer", args.note_writer),
    }

    metadata = fetch_metadata(commands["downloader"], url)
    metadata_id = metadata.get("id")
    if not isinstance(metadata_id, str) or not VIDEO_ID_RE.fullmatch(metadata_id):
        raise ApplyError("metadata has no valid video_id")
    if metadata_id != video_id:
        raise ApplyError(f"metadata video_id mismatch: {metadata_id}")
    raw_title = metadata.get("title")
    if not isinstance(raw_title, str) or not raw_title.strip():
        raise ApplyError("metadata has no title")
    language = resolve_language(args.language, metadata)

    # The video id is part of the spec title, hence part of the note filename:
    # two URLs for the same video dedupe to one note, different videos never
    # collide even when their human titles match.
    spec_title = f"[YouTube {video_id}] {raw_title.strip()}"
    target = out_dir / (slugify(spec_title) + ".md")
    if target.exists():
        raise ExistingNoteError(f"note already exists: {target}")

    audio = download_audio(
        commands["downloader"], url, video_id, cache_dir, section
    )
    transcript = cache_dir / f"{video_id}.md"
    retrieved = datetime.now(timezone.utc).date().isoformat()
    spec_payload = {
        "schema_version": 1,
        "identity": {"p0": f"youtube:{video_id}"},
        "library": "videos",
        "metadata": {
            "title": spec_title,
            "language": language,
            "source_url": url,
        },
        "paths": [str(audio)],
        "provenance": [{"url": url, "retrieved_at": retrieved}],
    }

    with tempfile.TemporaryDirectory(prefix="youtube-to-pkm-") as spec_dir:
        spec_path = Path(spec_dir) / "title.json"
        spec_path.write_text(
            json.dumps(spec_payload, ensure_ascii=False), encoding="utf-8"
        )

        completed = run_command(
            commands["transcriber"]
            + [
                "--spec", str(spec_path),
                "--audio", str(audio),
                "--out-md", str(transcript),
            ],
            "transcription",
        )
        if completed.returncode != 0:
            raise ApplyError(f"transcription failed: {failure_detail(completed)}")
        if not transcript.is_file():
            raise ApplyError(f"transcript file not found: {transcript}")

        completed = run_command(
            commands["note-writer"]
            + [
                "--transcript", str(transcript),
                "--spec", str(spec_path),
                "--out-dir", str(out_dir),
                "--apply",
            ],
            "note creation",
        )
        if completed.returncode != 0:
            detail = failure_detail(completed)
            if completed.returncode == EXIT_EXISTS and detail.startswith(
                "error: note already exists:"
            ):
                raise ExistingNoteError(detail)
            raise ApplyError(f"note creation failed: {detail}")

    note_path: Path | None = None
    for line in completed.stdout.splitlines():
        if line.startswith("note: "):
            note_path = Path(line[len("note: ") :].strip())
    if note_path is None:
        raise ApplyError("note creation did not report a note path")
    if note_path != target:
        raise ApplyError(f"note creation reported unexpected path: {note_path}")

    summary = {
        "audio": str(audio),
        "language": language,
        "note": str(note_path),
        "status": "applied",
        "transcript": str(transcript),
        "video_id": video_id,
    }
    print(json.dumps(summary, sort_keys=True, separators=(",", ":")))
    return 0


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Local-first YouTube URL → transcript → one raw P3/P4 PKM note. "
            "Previews are socket-free; apply downloads native bestaudio/best "
            "with no re-encode and uses local tools only."
        )
    )
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true", help="validate inputs, print preview JSON")
    mode.add_argument("--dry-run", action="store_true", help="same socket-free preview as --check")
    mode.add_argument("--apply", action="store_true", help="download audio, transcribe and write one note")
    parser.add_argument("--url", required=True, help="single YouTube watch/shorts/youtu.be URL")
    parser.add_argument(
        "--out-dir", required=True, help="human-authorized destination directory for the note"
    )
    parser.add_argument(
        "--language",
        default="auto",
        help="auto (metadata hint, fail closed if unsupported), es or en",
    )
    parser.add_argument(
        "--cache-dir", required=True, help="audio cache directory; cached audio is never deleted"
    )
    limit = parser.add_mutually_exclusive_group()
    limit.add_argument(
        "--section",
        metavar="START-END",
        help=(
            "apply only this section, e.g. '0:00-3:00', '00:00:03:00' or "
            "'180-360'; normalized to seconds and passed to yt-dlp as "
            "--download-sections '*<start>-<end>'"
        ),
    )
    limit.add_argument(
        "--max-seconds",
        metavar="N",
        help=(
            "apply only the first N seconds (positive integer); equivalent "
            "to --section 0-N; mutually exclusive with --section"
        ),
    )
    parser.add_argument(
        "--downloader", default=DEFAULT_DOWNLOADER, help="yt-dlp-compatible executable (tests inject a fake)"
    )
    parser.add_argument(
        "--transcriber",
        default=DEFAULT_TRANSCRIBER,
        help="podcast-transcribe.py-compatible executable (tests inject a fake)",
    )
    parser.add_argument(
        "--note-writer",
        default=DEFAULT_NOTE_WRITER,
        help="podcast-vault-note.py-compatible executable (tests inject a fake)",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        url, video_id, out_dir, cache_dir, section = validate(args)
        if args.check or args.dry_run:
            preview = {
                "cache_dir": str(cache_dir),
                "language": args.language,
                "mode": "check" if args.check else "dry-run",
                "out_dir": str(out_dir),
                "url": url,
                "video_id": video_id,
            }
            print(json.dumps(preview, sort_keys=True, separators=(",", ":")))
            return 0
        return apply(args, url, video_id, out_dir, cache_dir, section)
    except LaneError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return exc.exit_code


if __name__ == "__main__":
    sys.exit(main())
