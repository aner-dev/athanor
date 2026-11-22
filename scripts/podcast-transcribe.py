#!/usr/bin/env python3
"""Local transcript lane for podcast title specs (S2-S4 of the ODD).

Reads language from ``metadata.language`` in the title spec, runs
faster-whisper on CPU with int8 quantization, and writes timestamped Markdown
plus an optional WebVTT derivative. The Whisper module is injectable with
``--whisper-module`` for offline tests. No ABS token, socket or vault path is
used by this script.
"""

from __future__ import annotations

import argparse
import importlib
import json
import sys
import time
from pathlib import Path
from typing import Any

SUPPORTED_LANGUAGES = ("es", "en")
SUPPORTED_MODELS = ("base", "small")

EXIT_RUNTIME = 1
EXIT_INPUT = 2


class TranscriptError(Exception):
    """Input validation failure; called before any output is written."""

    exit_code = EXIT_INPUT


class RuntimeFailure(TranscriptError):
    """Module/model/transcription failure; no output is written."""

    exit_code = EXIT_RUNTIME


def load_spec(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise TranscriptError(f"cannot read spec: {path}") from exc
    if not isinstance(data, dict):
        raise TranscriptError(f"cannot read spec: {path}")
    return data


def spec_language(spec: dict[str, Any]) -> str:
    metadata = spec.get("metadata")
    language = metadata.get("language") if isinstance(metadata, dict) else None
    if not isinstance(language, str) or not language.strip():
        raise TranscriptError("spec metadata.language is required")
    language = language.strip()
    if language not in SUPPORTED_LANGUAGES:
        raise TranscriptError(
            f"unsupported language {language!r} in spec "
            f"(supported: {', '.join(SUPPORTED_LANGUAGES)})"
        )
    return language


def markdown_timestamp(seconds: float) -> str:
    hours, remainder = divmod(int(seconds), 3600)
    minutes, secs = divmod(remainder, 60)
    return f"{hours:02d}:{minutes:02d}:{secs:02d}"


def vtt_timestamp(seconds: float) -> str:
    millis = int(round(float(seconds) * 1000))
    hours, millis = divmod(millis, 3_600_000)
    minutes, millis = divmod(millis, 60_000)
    secs, millis = divmod(millis, 1000)
    return f"{hours:02d}:{minutes:02d}:{secs:02d}.{millis:03d}"


def render_markdown(segments: list[Any], language: str, model: str, rtf: float) -> str:
    lines = [
        "---",
        "status: draft-raw",
        f"language: {language}",
        f"transcript_model: faster-whisper/{model} cpu-int8",
        f"transcript_rtf: {rtf:.2f}",
        "dedup: gap",
        "---",
        "",
    ]
    for index, segment in enumerate(segments):
        if index:
            lines.append("")
        lines.append(f"[{markdown_timestamp(segment.start)}] {segment.text.strip()}")
    return "\n".join(lines) + "\n"


def render_vtt(segments: list[Any]) -> str:
    lines = ["WEBVTT", ""]
    for segment in segments:
        lines.extend(
            [
                f"{vtt_timestamp(segment.start)} --> {vtt_timestamp(segment.end)}",
                segment.text.strip(),
                "",
            ]
        )
    return "\n".join(lines)


def transcribe(args: argparse.Namespace) -> tuple[str, str | None, str, int]:
    if args.model not in SUPPORTED_MODELS:
        raise TranscriptError(
            f"unknown model {args.model!r} (supported: {', '.join(SUPPORTED_MODELS)})"
        )

    spec = load_spec(Path(args.spec))
    language = spec_language(spec)

    audio = Path(args.audio)
    if not audio.is_file():
        raise TranscriptError(f"audio file not found: {audio}")

    out_md = Path(args.out_md)
    out_vtt = Path(args.out_vtt) if args.out_vtt else None
    for output in (out_md, out_vtt):
        if output is not None and not output.parent.is_dir():
            raise TranscriptError(f"output directory does not exist: {output.parent}")

    try:
        module = importlib.import_module(args.whisper_module)
        model_class = module.WhisperModel
    except (ImportError, AttributeError) as exc:
        raise RuntimeFailure(f"cannot load whisper module {args.whisper_module!r}: {exc}") from exc

    try:
        model = model_class(args.model, device="cpu", compute_type="int8")
        started = time.perf_counter()
        segments_iter, info = model.transcribe(
            str(audio), language=language, beam_size=5
        )
        segments = list(segments_iter)
        elapsed = time.perf_counter() - started
    except Exception as exc:  # third-party adapter: fail closed, never half-write
        raise RuntimeFailure(f"transcription failed: {exc}") from exc

    duration = getattr(info, "duration", 0)
    if not isinstance(duration, (int, float)) or duration <= 0:
        raise RuntimeFailure("transcription returned no positive audio duration")
    rtf = elapsed / duration

    markdown = render_markdown(segments, language, args.model, rtf)
    vtt = render_vtt(segments) if out_vtt is not None else None

    try:
        out_md.write_text(markdown, encoding="utf-8")
        if out_vtt is not None and vtt is not None:
            out_vtt.write_text(vtt, encoding="utf-8")
    except OSError as exc:
        raise RuntimeFailure(f"cannot write transcript output: {exc}") from exc

    return str(out_md), str(out_vtt) if out_vtt is not None else None, language, len(segments)


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Transcribe local audio with faster-whisper (CPU int8); language "
            "comes from metadata.language in the title spec."
        )
    )
    parser.add_argument("--spec", required=True, help="title.json with metadata.language")
    parser.add_argument("--audio", required=True, help="local audio file")
    parser.add_argument("--out-md", required=True, help="timestamped Markdown output")
    parser.add_argument("--out-vtt", help="optional WebVTT derivative output")
    parser.add_argument(
        "--model",
        default="base",
        help="faster-whisper model: base (default) or small",
    )
    parser.add_argument(
        "--whisper-module",
        default="faster_whisper",
        help="importable WhisperModel module (default: faster_whisper)",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        out_md, out_vtt, language, segments = transcribe(args)
    except TranscriptError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return exc.exit_code

    print(f"transcript: {out_md} language={language} model={args.model} segments={segments}")
    if out_vtt is not None:
        print(f"vtt: {out_vtt}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
