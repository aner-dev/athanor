#!/usr/bin/env python3
"""Replace an Audiobookshelf audiobook with its verified one-pass Opus 40k file.

A productized version of the ephemeral T2 orchestrator: spec -> guarded backup
-> hard delete -> upload -> scan -> read-back -> spec provenance -> metadata
applier -> collection fix. Fail closed: a backup is never deleted, a guard
mismatch stops before any delete, and success is never inferred from item counts.

Credential: ABS_API_KEY (legacy ABS_TOKEN fallback) from the environment only.
It is never read from argv, printed, logged, written to a file or passed as a
subprocess argument. --dry-run writes nothing (read-only GETs only); --apply is
the only mode that mutates ABS or the spec.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath

REPO_ROOT = Path(__file__).resolve().parents[1]
UPLOADER_PATH = REPO_ROOT / "scripts" / "abs-batch-upload.py"
ENRICHER_PATH = REPO_ROOT / "scripts" / "abs-metadata-enrich.py"
SCRIPT_REL = "scripts/abs-audio-apply.py"
DEFAULT_URL = "https://audiobookshelf.athanor.local"
PRESET = "opus40"
COLLECTION_NAME = "AMA Audiolibros"
CHUNK = 1024 * 1024

# The proven uploader is reused verbatim: no second multipart implementation.
_uploader_spec = importlib.util.spec_from_file_location("abs_audio_apply_uploader",
                                                        UPLOADER_PATH)
uploader = importlib.util.module_from_spec(_uploader_spec)
_uploader_spec.loader.exec_module(uploader)


class ApplyError(Exception):
    """Fail-closed condition: stop before the next mutating step."""


def _redact(text: str, token: str) -> str:
    return text.replace(token, "<redacted>") if token else text


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def get_token(env: dict) -> str:
    token = env.get("ABS_API_KEY") or env.get("ABS_TOKEN")
    if not token:
        raise ApplyError("ABS_API_KEY (or legacy ABS_TOKEN) is required — "
                         "environment only, never argv, never printed")
    return token


def parse_item(raw: str) -> tuple[Path, Path]:
    spec_raw, separator, audio_raw = raw.partition("=")
    if not separator or not spec_raw or not audio_raw:
        raise ApplyError(f"--item must be '<spec_path>=<optimized_audio_path>': {raw}")
    return Path(spec_raw), Path(audio_raw)


class Client:
    """Small injectable HTTP client. Empty/plain-text bodies are tolerated."""

    def __init__(self, base_url: str, token: str, timeout: int = 60):
        self.base_url = base_url.rstrip("/")
        self.token = token
        self.timeout = timeout

    def _request(self, method: str, path: str, payload: dict | None = None,
                 *, binary: bool = False) -> urllib.request.Request:
        data = None if payload is None else json.dumps(payload).encode("utf-8")
        headers = {"Authorization": "Bearer " + self.token,
                   "Accept": "application/octet-stream" if binary else "application/json"}
        if data is not None:
            headers["Content-Type"] = "application/json"
        return urllib.request.Request(self.base_url + path, data=data,
                                      headers=headers, method=method)

    def json(self, method: str, path: str, payload: dict | None = None) -> dict:
        request = self._request(method, path, payload)
        try:
            with urllib.request.urlopen(request, timeout=self.timeout) as response:
                raw = response.read()
        except urllib.error.HTTPError as exc:
            raise ApplyError(f"API {method} {path} failed: HTTP {exc.code}") from None
        except urllib.error.URLError:
            raise ApplyError(f"API {method} {path} failed: transport error") from None
        if not raw:
            return {}
        try:
            return json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            # DELETE and scan answer with an empty or plain-text body in some versions.
            return {}

    def download_stream(self, path: str):
        request = self._request("GET", path, binary=True)
        try:
            return urllib.request.urlopen(request, timeout=self.timeout)
        except urllib.error.HTTPError as exc:
            raise ApplyError(f"API GET {path} failed: HTTP {exc.code}") from None
        except urllib.error.URLError:
            raise ApplyError(f"API GET {path} failed: transport error") from None


def current_item(client: Client, spec: dict, title: str) -> dict:
    """Resolve by abs_item_id and confirm the exact title through a GET."""
    item_id = str(spec.get("abs_item_id") or "")
    if not item_id:
        raise ApplyError(f"spec has no abs_item_id: {title}")
    try:
        detail = client.json("GET", f"/api/items/{item_id}")
    except ApplyError as exc:
        raise ApplyError(f"current item lookup failed for {title}: {exc}") from None
    if not detail or not detail.get("id"):
        raise ApplyError(f"current item missing: {item_id} ({title})")
    media = detail.get("media") or {}
    actual = (media.get("metadata") or {}).get("title") or detail.get("title")
    if actual != title:
        raise ApplyError(f"title mismatch for {item_id}: {actual!r} != {title!r}")
    files = media.get("audioFiles") or []
    if not files:
        raise ApplyError(f"current item has no audio file: {item_id}")
    size = int((files[0].get("metadata") or {}).get("size") or 0)
    if size <= 0:
        raise ApplyError(f"current item has no measured size: {item_id}")
    return {"id": item_id, "title": title, "size": size}


def download_backup(client: Client, item: dict, backup_dir: Path) -> dict:
    """Stream the current audio to a new backup plus a sha256 manifest."""
    backup_dir.mkdir(parents=True, exist_ok=True)
    safe_id = re.sub(r"[^A-Za-z0-9._-]", "_", item["id"])
    backup = backup_dir / f"{safe_id}.audio"
    manifest_path = backup_dir / f"{safe_id}.manifest.json"
    if backup.exists() or manifest_path.exists():
        raise ApplyError(f"backup already exists, refusing to overwrite: {backup}")

    raw = backup_dir / f"{safe_id}.download"
    if raw.exists():
        raise ApplyError(f"download temp already exists, refusing to overwrite: {raw}")
    with client.download_stream(f"/api/items/{item['id']}/download") as response, \
         raw.open("xb") as handle:
        while True:
            chunk = response.read(CHUNK)
            if not chunk:
                break
            handle.write(chunk)

    digest = hashlib.sha256()
    size = 0
    if zipfile.is_zipfile(raw):
        with zipfile.ZipFile(raw) as archive:
            members = [name for name in archive.namelist() if not name.endswith("/")]
            if len(members) != 1:
                raise ApplyError(f"ABS download zip has {len(members)} members, expected 1")
            with archive.open(members[0]) as source, backup.open("xb") as handle:
                while True:
                    chunk = source.read(CHUNK)
                    if not chunk:
                        break
                    handle.write(chunk)
                    digest.update(chunk)
                    size += len(chunk)
        raw.unlink()
    else:
        raw.rename(backup)
        with backup.open("rb") as handle:
            while True:
                chunk = handle.read(CHUNK)
                if not chunk:
                    break
                digest.update(chunk)
                size += len(chunk)

    manifest = {
        "item_id": item["id"],
        "title": item["title"],
        "preset": PRESET,
        "backup": str(backup),
        "bytes": size,
        "measured_bytes": item["size"],
        "sha256": digest.hexdigest(),
        "guard_matches": size == item["size"],
        "downloaded_at": datetime.now(timezone.utc).date().isoformat(),
    }
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
                             encoding="utf-8")
    if size != item["size"]:
        raise ApplyError(f"guard failed for {item['title']}: downloaded {size} bytes "
                         f"!= measured {item['size']} bytes; backup kept at {backup}")
    return manifest


def find_by_title(client: Client, library_id: str, title: str) -> str | None:
    query = urllib.parse.urlencode({"limit": 100})
    page = client.json("GET", f"/api/libraries/{library_id}/items?{query}")
    hits = [item for item in page.get("results", [])
            if (((item.get("media") or {}).get("metadata") or {}).get("title")
                or item.get("title")) == title]
    if len(hits) > 1:
        raise ApplyError(f"title match is not unique: {title} ({len(hits)})")
    return str(hits[0]["id"]) if hits else None


def poll_for_title(client: Client, library_id: str, title: str,
                   timeout: int) -> str:
    for _ in range(max(1, timeout // 2)):
        found = find_by_title(client, library_id, title)
        if found:
            return found
        time.sleep(2)
    raise ApplyError(f"item did not appear after scan: {title}")


def local_duration(audio: Path, run=None) -> float:
    run = run or subprocess.run
    completed = run(["ffprobe", "-v", "error", "-show_entries",
                     "format=duration", "-of", "default=nw=1:nk=1", str(audio)],
                    capture_output=True, text=True)
    if completed.returncode != 0:
        raise ApplyError(f"ffprobe failed for {audio}")
    try:
        duration = float((completed.stdout or "").strip())
    except ValueError:
        raise ApplyError(f"ffprobe returned no duration for {audio}") from None
    if duration <= 0:
        raise ApplyError(f"ffprobe returned a non-positive duration for {audio}")
    return duration


def local_codec(audio: Path, run=None) -> str:
    run = run or subprocess.run
    completed = run(["ffprobe", "-v", "error", "-select_streams", "a:0",
                     "-show_entries", "stream=codec_name",
                     "-of", "default=nw=1:nk=1", str(audio)],
                    capture_output=True, text=True)
    codec = (completed.stdout or "").strip().lower()
    if completed.returncode != 0 or not codec:
        raise ApplyError(f"ffprobe returned no codec for {audio}")
    return codec


def verify_item(client: Client, item_id: str, audio: Path, duration: float,
                expected_codec: str | None = None) -> dict:
    detail = client.json("GET", f"/api/items/{item_id}")
    files = (detail.get("media") or {}).get("audioFiles") or []
    if not files:
        raise ApplyError(f"new item has no audio file: {item_id}")
    media = files[0]
    codec = str(media.get("codec") or "").lower()
    expected = expected_codec or local_codec(audio)
    if codec != expected:
        raise ApplyError(f"codec mismatch for {item_id}: {codec} != {expected}")
    size = int((media.get("metadata") or {}).get("size") or 0)
    local_size = audio.stat().st_size
    if size != local_size:
        raise ApplyError(f"size mismatch for {item_id}: {size} != {local_size}")
    remote_duration = float(media.get("duration") or 0)
    if remote_duration <= 0 or abs(remote_duration - duration) > 1.0:
        raise ApplyError(f"duration mismatch for {item_id}: "
                         f"{remote_duration} vs {duration}")
    return {"id": item_id, "codec": codec, "size": size,
            "duration": remote_duration}


def planned_path(spec: dict, title: str, audio: Path | None = None) -> str:
    old_rel = str((spec.get("paths") or ["/audiobooks/placeholder"])[0])
    source = next((entry for entry in spec.get("provenance") or []
                   if entry.get("role") == "source-dump"), None)
    if source is None:
        raise ApplyError(f"spec has no source-dump provenance: {title}")
    video_id = urllib.parse.parse_qs(
        urllib.parse.urlparse(str(source.get("url") or "")).query).get("v", [None])[0]
    parent = str(PurePosixPath(old_rel).parent)
    if parent in ("", "."):
        parent = f"/audiobooks/{title}"
    stem = video_id or PurePosixPath(old_rel).stem
    suffix = audio.suffix if audio is not None else ".opus"
    return f"{parent.rstrip('/')}/{stem}{suffix}"


def update_spec(spec_path: Path, spec: dict, new_id: str, audio: Path,
                before_bytes: int, preset: str = PRESET,
                source_sha: str = "") -> str:
    title = spec["metadata"]["title"]
    source = next((entry for entry in spec.get("provenance") or []
                   if entry.get("role") == "source-dump"), None)
    if source is None:
        raise ApplyError(f"spec has no source-dump provenance: {title}")
    new_rel = planned_path(spec, title, audio)
    spec["abs_item_id"] = new_id
    spec["paths"] = [new_rel]
    spec.setdefault("provenance", []).append({
        "url": source.get("url"),
        "retrieved_at": datetime.now(timezone.utc).date().isoformat(),
        "role": "audio-optimization",
        "preset": preset,
        "one_pass": preset != "source-copy",
        "source_dump_sha256": source.get("sha256"),
        "output_sha256": _sha256(audio),
        "before_bytes": int(before_bytes),
        "after_bytes": audio.stat().st_size,
        "script": SCRIPT_REL,
        "script_sha256": _sha256(Path(__file__).resolve()),
        **({"source_audio_sha256": source_sha} if source_sha else {}),
    })
    spec_path.write_text(json.dumps(spec, indent=2, ensure_ascii=False) + "\n",
                         encoding="utf-8")
    return new_rel


def run_enricher(spec_path: Path, url: str, token: str, run=None) -> str:
    run = run or subprocess.run
    cmd = [sys.executable, str(ENRICHER_PATH), "--apply",
           "--title", str(spec_path), "--url", url]
    completed = run(cmd, cwd=str(REPO_ROOT), capture_output=True, text=True)
    if completed.returncode != 0:
        detail = _redact((completed.stderr or completed.stdout or "").strip()[:200],
                         token)
        raise ApplyError(f"metadata applier failed for {spec_path.name}: {detail}")
    lines = (completed.stdout or "").strip().splitlines()
    return _redact(lines[-1], token) if lines else ""


def fix_collection(client: Client, old_id: str, new_id: str) -> tuple[str, int]:
    def collection():
        found = [c for c in (client.json("GET", "/api/collections").get("collections")
                             or []) if c.get("name") == COLLECTION_NAME]
        if len(found) != 1:
            raise ApplyError(f"collection match is not unique: {COLLECTION_NAME}")
        return found[0]

    col = collection()
    col_id = str(col["id"])
    ids = [str(b.get("id")) for b in col.get("books") or []]
    if old_id in ids and old_id != new_id:
        client.json("DELETE", f"/api/collections/{col_id}/book/{old_id}")
    if new_id not in ids:
        client.json("POST", f"/api/collections/{col_id}/book", {"id": new_id})

    current_ids = [str(b.get("id")) for b in collection().get("books") or []]
    if old_id in current_ids or new_id not in current_ids:
        raise ApplyError(f"collection membership readback failed: {COLLECTION_NAME}")
    return col_id, len(current_ids)


def verify_source_copy(audio: Path, backup_dir: Path) -> str:
    """Prove the caller supplied untouched native source bytes, not stale opus."""
    if audio.suffix.lower() == ".opus":
        raise ApplyError("source-copy mode refuses .opus input; use the native YouTube source")
    manifest = Path(backup_dir) / f"{audio.name}.manifest.json"
    if not manifest.is_file():
        raise ApplyError(f"source-copy manifest is missing: {manifest}")
    try:
        data = json.loads(manifest.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise ApplyError(f"source-copy manifest is invalid: {manifest}") from exc
    expected = str(data.get("input_sha256") or "")
    actual = _sha256(audio)
    if not expected or expected != actual:
        raise ApplyError(f"source-copy bytes changed: {audio.name} sha256 {actual} != manifest {expected}")
    return actual


def apply_item(spec_path: Path, audio: Path, *, library: str, backup_dir: Path,
               client: Client, token: str, url: str, timeout: int,
               dry_run: bool, source_copy: bool = False) -> None:
    spec = json.loads(spec_path.read_text(encoding="utf-8"))
    title = str(spec["metadata"]["title"])
    item = current_item(client, spec, title)
    source_sha = verify_source_copy(audio, backup_dir) if source_copy else ""
    mode = "source-copy" if source_copy else "encode"
    print(f"TITLE {title}: id={item['id']} current_bytes={item['size']} "
          f"audio_bytes={audio.stat().st_size} mode={mode}", flush=True)

    if dry_run:
        print(f"dry-run plan for {title}: {planned_path(spec, title, audio)} "
              "(no backup, no delete, no upload, no spec write)", flush=True)
        return

    manifest = download_backup(client, item, backup_dir)
    print(f"BACKUP {title}: bytes={manifest['bytes']} sha256={manifest['sha256']}",
          flush=True)
    client.json("DELETE", f"/api/items/{item['id']}?hard=1")
    print(f"DELETED {title}: id={item['id']} hard=1", flush=True)

    library_id, folder_id = uploader.resolve_library((url, token), library)
    uploader.upload_file(url, token, library_id, folder_id, title, audio)
    print(f"UPLOADED {title}: bytes={audio.stat().st_size} folder={folder_id}",
          flush=True)
    uploader.api_request(url, token, f"/api/libraries/{library_id}/scan",
                         method="POST")
    print(f"SCAN {title}: requested", flush=True)

    new_id = poll_for_title(client, library_id, title, timeout)
    duration = local_duration(audio)
    expected_codec = local_codec(audio) if source_copy else "opus"
    verified = verify_item(client, new_id, audio, duration, expected_codec)
    print(f"VERIFY {title}: id={new_id} codec={verified['codec']} "
          f"size={verified['size']} duration={verified['duration']:.3f}", flush=True)

    preset = "source-copy" if source_copy else PRESET
    new_rel = update_spec(spec_path, spec, new_id, audio, item["size"], preset,
                          source_sha=source_sha)
    print(f"SPEC {title}: path={new_rel} id={new_id}", flush=True)
    for attempt in range(2):
        last = run_enricher(spec_path, url, token)
        print(f"APPLY {title} pass{attempt + 1}: {last}", flush=True)
        if attempt == 1:
            match = re.search(r"\b(\d+)\s+updated\b", last)
            if match is None or int(match.group(1)) != 0:
                raise ApplyError(f"metadata applier is not idempotent for {title}: "
                                 "second pass did not report 0 updated")

    col_id, count = fix_collection(client, item["id"], new_id)
    print(f"COLLECTION {col_id}: {count} book(s)", flush=True)


def main(argv=None, env=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--item", required=True, action="append",
                        help="'<spec_path>=<optimized_audio_path>' (repeatable)")
    parser.add_argument("--library", default="audiobooks")
    parser.add_argument("--backup-dir", required=True, type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--dry-run", action="store_true", help="read only; write nothing (default)")
    mode.add_argument("--apply", action="store_true", help="mutate ABS and the spec")
    parser.add_argument("--url", default=None, help="ABS base URL (default: ABS_URL, else homelab)")
    parser.add_argument("--timeout", type=int, default=60, help="seconds to poll after scan")
    parser.add_argument("--source-copy", action="store_true",
                        help="replace with source audio bytes; no re-encode, codec read from file")
    args = parser.parse_args(argv)

    env = os.environ if env is None else env
    token = ""
    try:
        token = get_token(env)
        url = (args.url or env.get("ABS_URL") or DEFAULT_URL).rstrip("/")
        if not url.startswith(("http://", "https://")):
            raise ApplyError("--url must start with http:// or https://")
        if args.timeout <= 0:
            raise ApplyError("--timeout must be positive")

        items = []
        for raw in args.item:
            spec_path, audio = parse_item(raw)
            if not spec_path.is_file():
                raise ApplyError(f"spec file is missing: {spec_path}")
            if not audio.is_file():
                raise ApplyError(f"optimized audio is missing: {audio}")
            items.append((spec_path, audio))

        client = Client(url, token, timeout=args.timeout)
        dry_run = not args.apply
        for spec_path, audio in items:
            apply_item(spec_path, audio, library=args.library,
                       backup_dir=args.backup_dir, client=client, token=token,
                       url=url, timeout=args.timeout, dry_run=dry_run,
                       source_copy=args.source_copy)
        print(f"{'dry-run' if dry_run else 'applied'}: {len(items)} item(s)",
              flush=True)
        return 0
    except (ApplyError, uploader.UploadError, OSError, ValueError, KeyError,
            TypeError) as exc:
        print(f"abs-audio-apply: {_redact(str(exc), token)}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
