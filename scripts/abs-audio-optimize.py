#!/usr/bin/env python3
"""Thin audiobook audio-optimization harness for the homelab spoken library.

The codec is ffmpeg/libopus (already installed); this script adds only the
homelab policy: probe → plan → dry-run → backup → atomic replace → verify.
It never invents a destination library, never writes an ABS object and never
prints a credential. ABS_API_KEY is read from the environment only.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

DEFAULT_URL = "https://audiobookshelf.athanor.local"

# Policy candidates. Opus is the default per docs/research/abs-audio-optimization-engine.md;
# AAC-LC and MP3 exist only as verified compatibility fallbacks. xHE-AAC is forbidden.
PRESETS = {
    "opus24": {"ext": ".opus", "args": ["-c:a", "libopus", "-b:a", "24k", "-vbr", "on",
                                        "-ac", "1", "-compression_level", "10"]},
    "opus32": {"ext": ".opus", "args": ["-c:a", "libopus", "-b:a", "32k", "-vbr", "on",
                                        "-ac", "1", "-compression_level", "10"]},
    "opus40": {"ext": ".opus", "args": ["-c:a", "libopus", "-b:a", "40k", "-vbr", "on",
                                        "-ac", "1", "-compression_level", "10"]},
    "opus48": {"ext": ".opus", "args": ["-c:a", "libopus", "-b:a", "48k", "-vbr", "on",
                                        "-ac", "1", "-compression_level", "10"]},
    "aac64": {"ext": ".m4a", "args": ["-c:a", "aac", "-b:a", "64k", "-ac", "1"]},
    "mp364": {"ext": ".mp3", "args": ["-c:a", "libmp3lame", "-b:a", "64k", "-ac", "1"]},
}


class OptimizeError(Exception):
    """Fail-closed condition: nothing else should be written."""


def probe(path: Path, run=subprocess.run) -> dict:
    """Measure duration/size/channels from the file itself, never from a name."""
    cmd = ["ffprobe", "-v", "error", "-show_entries",
           "format=duration,size,bit_rate:stream=channels", "-of", "json", str(path)]
    completed = run(cmd, capture_output=True, text=True)
    if completed.returncode != 0:
        raise OptimizeError(f"ffprobe failed for {path}")
    try:
        raw = json.loads(completed.stdout)
    except (ValueError, TypeError):
        raise OptimizeError(f"ffprobe returned non-JSON for {path}") from None
    fmt, streams = raw.get("format") or {}, raw.get("streams") or []
    return {
        "duration": float(fmt.get("duration") or 0),
        "size": int(fmt.get("size") or 0),
        "channels": int((streams[0].get("channels") or 0) if streams else 0),
        "bit_rate": int(fmt.get("bit_rate") or 0),
    }


def plan(input_path: Path, preset: str, source: Path | None, probe: dict) -> dict:
    """Pure plan: no filesystem writes and no subprocesses."""
    if preset not in PRESETS:
        raise OptimizeError(f"unknown preset: {preset}")
    if not isinstance(probe, dict) or probe.get("duration", 0) <= 0:
        raise OptimizeError("probe must report a positive duration")
    return {
        "input": str(input_path),
        "source": str(source) if source else None,
        "output": str(input_path.with_suffix(PRESETS[preset]["ext"])),
        "preset": preset,
        "one_pass": source is not None,
        "input_probe": probe,
    }


def check_output(before: dict, after: dict) -> list[str]:
    """Reject truncation, corruption-shaped durations and no saving."""
    errors = []
    tolerance = max(1.0, before["duration"] * 0.005)
    if abs(after["duration"] - before["duration"]) > tolerance:
        errors.append(f"duration drift: {before['duration']} -> {after['duration']}")
    if after["size"] <= 0 or after["size"] >= before["size"]:
        errors.append(f"size did not shrink: {before['size']} -> {after['size']}")
    if after["channels"] not in (1, 2):
        errors.append(f"invalid channel count: {after['channels']}")
    return errors


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def optimize(input_path: Path, preset: str, backup_dir: Path, *, run=subprocess.run,
             source: Path | None = None, dry_run: bool = False,
             decode_check: bool = False) -> dict:
    """Backup → encode to staging → verify → atomic replace → manifest."""
    input_path = Path(input_path)
    backup_dir = Path(backup_dir)
    if not input_path.is_file():
        raise OptimizeError(f"input file is missing: {input_path}")
    if source is not None and not Path(source).is_file():
        raise OptimizeError(f"source file is missing: {source}")

    before = probe(input_path, run)
    item = plan(input_path, preset, source, before)
    if dry_run:
        print("dry-run plan: " + json.dumps(item, ensure_ascii=False, sort_keys=True))
        return {"applied": False, "plan": item}

    backup_dir.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    backup = backup_dir / f"{input_path.name}.{stamp}"
    if backup.exists():
        raise OptimizeError(f"backup already exists: {backup}")
    backup.write_bytes(input_path.read_bytes())

    output = Path(item["output"])
    # Keep the real suffix: ffmpeg infers the muxer from the output extension.
    staging = backup_dir / f".{output.stem}.{stamp}{output.suffix}"
    encode_input = Path(source) if source is not None else input_path
    cmd = ["ffmpeg", "-v", "error", "-y", "-i", str(encode_input)]
    cmd += PRESETS[preset]["args"] + [str(staging)]
    encoded = run(cmd, capture_output=True, text=True)
    if encoded.returncode != 0:
        staging.unlink(missing_ok=True)
        detail = (encoded.stderr or encoded.stdout or "").strip()[:400]
        raise OptimizeError(f"ffmpeg failed: {detail}")
    if not staging.is_file():
        raise OptimizeError("ffmpeg did not produce an output file")

    after = probe(staging, run)
    errors = check_output(before, after)
    if errors:
        staging.unlink(missing_ok=True)
        raise OptimizeError("; ".join(errors))

    if decode_check:
        decoded = run(["ffmpeg", "-v", "error", "-i", str(staging), "-f", "null", "-"],
                      capture_output=True, text=True)
        if decoded.returncode != 0:
            staging.unlink(missing_ok=True)
            raise OptimizeError("decode check failed")

    os.replace(staging, output)
    manifest = {
        "preset": preset,
        "one_pass": source is not None,
        "input": str(input_path),
        "output": str(output),
        "backup": str(backup),
        "source": str(source) if source else None,
        "input_sha256": _sha256(backup),
        "output_sha256": _sha256(output),
        "before": before,
        "after": after,
        "at": stamp,
    }
    manifest_path = backup_dir / f"{input_path.name}.manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
                             encoding="utf-8")
    print(json.dumps({"applied": True, "output": str(output), "backup": str(backup),
                      "before_bytes": before["size"], "after_bytes": after["size"]},
                     ensure_ascii=False))
    return {"applied": True, "manifest": manifest}


def _api_get(url: str, token: str, path: str) -> dict:
    request = urllib.request.Request(
        url.rstrip("/") + path, headers={"Authorization": f"Bearer {token}",
                                         "Accept": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.loads(response.read().decode("utf-8"))
    except (urllib.error.URLError, ValueError, UnicodeDecodeError) as exc:
        raise OptimizeError(f"GET {path} failed: {type(exc).__name__}") from None


def abs_item_probe(url: str, token: str, library_name: str, target_path: str) -> dict:
    """Read the ABS item by exact path; report measured duration/size only."""
    libraries = _api_get(url, token, "/api/libraries").get("libraries", [])
    matches = [lib for lib in libraries if lib.get("name") == library_name]
    if len(matches) != 1:
        raise OptimizeError(f"library match is not unique: {library_name}")
    query = urllib.parse.urlencode({"minified": 1, "limit": 1000})
    page = _api_get(url, token, f"/api/libraries/{matches[0]['id']}/items?{query}")
    items = [item for item in page.get("results", []) if item.get("path") == target_path]
    if len(items) != 1:
        raise OptimizeError(f"item match is not unique for {target_path}")
    detail = _api_get(url, token, f"/api/items/{items[0]['id']}")
    files = detail.get("media", {}).get("audioFiles") or []
    if not files:
        raise OptimizeError(f"item has no audio file: {target_path}")
    return {
        "id": detail["id"],
        "duration": float(files[0].get("duration") or 0),
        "size": int((files[0].get("metadata") or {}).get("size") or 0),
    }


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--input", required=True, type=Path, help="current audio file")
    parser.add_argument("--source", type=Path, help="original source for one-pass encoding")
    parser.add_argument("--preset", choices=sorted(PRESETS), default="opus40")
    parser.add_argument("--backup-dir", type=Path, required=True)
    parser.add_argument("--dry-run", action="store_true", help="print the plan; write nothing")
    parser.add_argument("--decode-check", action="store_true", help="decode staging before replace")
    parser.add_argument("--verify-abs", action="store_true", help="read back duration/size by API")
    parser.add_argument("--abs-url", default=os.environ.get("ABS_URL", DEFAULT_URL))
    parser.add_argument("--abs-library", default="audiobooks")
    parser.add_argument("--abs-path", help="exact ABS path of the item to verify")
    args = parser.parse_args(argv)

    try:
        result = optimize(args.input, args.preset, args.backup_dir,
                          source=args.source, dry_run=args.dry_run,
                          decode_check=args.decode_check)
        if args.verify_abs and result["applied"]:
            token = os.environ.get("ABS_API_KEY") or os.environ.get("ABS_TOKEN")
            if not token:
                raise OptimizeError("ABS_API_KEY is required for --verify-abs")
            if not args.abs_path:
                raise OptimizeError("--abs-path is required for --verify-abs")
            item = abs_item_probe(args.abs_url, token, args.abs_library, args.abs_path)
            after = result["manifest"]["after"]
            drift = abs(item["duration"] - after["duration"]) > max(1.0, after["duration"] * 0.005)
            print(json.dumps({"abs_item": item, "local_after": after,
                              "match": not drift and item["size"] == after["size"]},
                             ensure_ascii=False))
        return 0
    except OptimizeError as exc:
        print(f"abs-audio-optimize: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
