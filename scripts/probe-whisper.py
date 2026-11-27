#!/usr/bin/env python3
"""Pilot ASR probe: faster-whisper -> timestamped .md + WebVTT sidecars.

Not a production script. It exists to measure local quality/RTF and to produce
a VTT for the one-item ABS sidecar probe in odd/tasks/abs-subtitle-probe.md.
"""

import argparse
import json
import time
from pathlib import Path

from faster_whisper import WhisperModel


def ts(seconds, vtt=False):
    hours, rest = divmod(int(seconds), 3600)
    minutes, secs = divmod(rest, 60)
    millis = int((seconds - int(seconds)) * 1000)
    return f"{hours:02d}:{minutes:02d}:{secs:02d}.{millis:03d}" if vtt \
        else f"{hours:02d}:{minutes:02d}:{secs:02d}"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("audio", type=Path)
    parser.add_argument("--model", default="base")
    parser.add_argument("--language", default="es", help="es, en or auto")
    parser.add_argument("--prefix", required=True, help="output basename")
    parser.add_argument("--out-dir", type=Path, required=True)
    args = parser.parse_args()

    args.out_dir.mkdir(parents=True, exist_ok=True)
    model = WhisperModel(args.model, device="cpu", compute_type="int8")
    started = time.time()
    language = None if args.language == "auto" else args.language
    segments, info = model.transcribe(str(args.audio), language=language, beam_size=5)
    rows = [(seg.start, seg.end, seg.text.strip()) for seg in segments]
    elapsed = time.time() - started

    md = args.out_dir / f"{args.prefix}.md"
    vtt = args.out_dir / f"{args.prefix}.vtt"
    with md.open("w", encoding="utf-8") as handle:
        handle.write("---\nstatus: pilot-raw\n")
        handle.write(f"transcript_model: faster-whisper/{args.model} cpu-int8\n")
        handle.write(f"transcript_rtf: {elapsed / info.duration:.2f}\n")
        handle.write(f"language: {info.language}\n---\n\n")
        for start, _end, text in rows:
            handle.write(f"[{ts(start)}] {text}\n\n")

    with vtt.open("w", encoding="utf-8") as handle:
        handle.write("WEBVTT\n\n")
        for index, (start, end, text) in enumerate(rows, 1):
            handle.write(f"{index}\n{ts(start, True)} --> {ts(end, True)}\n{text}\n\n")

    print(json.dumps({
        "audio": str(args.audio),
        "model": args.model,
        "requested_language": args.language,
        "detected_language": info.language,
        "language_probability": info.language_probability,
        "duration": info.duration,
        "rtf": elapsed / info.duration,
        "segments": len(rows),
        "md": str(md),
        "vtt": str(vtt),
    }, ensure_ascii=False))


if __name__ == "__main__":
    main()
