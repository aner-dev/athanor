#!/usr/bin/env python3
"""Turn YouTube URLs into organized Audiobookshelf entries, guarded.

Reuses the repo's existing harness: yt-dlp metadata/audio, opus40 optimizer,
ABS API uploader, spoken-library metadata applier, and exact-title read-back.
No library is created; AMA Audiolibros is a collection inside `audiobooks`.
"""

import argparse
import json
import os
import re
import subprocess
import sys
import urllib.request
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath

PREFIX = "audiobook:url-ingest:"
REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_LIBRARY = "audiobooks"
DEFAULT_COLLECTION = "AMA Audiolibros"
DEFAULT_URL = "https://audiobookshelf.athanor.local"
TITLE_ROOT = Path(os.environ.get("SPOKEN_LIBRARY_ROOT", str(REPO_ROOT / "config" / "spoken-library" / "titles"))).expanduser()


class IngestError(Exception):
    """Fail-closed operational error."""


class UsageError(IngestError):
    """Input/usage error: exit 2."""


class SubprocessRunner:
    def run(self, argv, capture=True):
        return subprocess.run(argv, text=True, capture_output=capture, check=False)


class AbsClient:
    def __init__(self, url, token):
        if not token:
            raise IngestError("ABS_API_KEY (or legacy ABS_TOKEN) is required for --apply")
        self.url = url.rstrip("/")
        self.token = token

    def _request(self, method, path):
        request = urllib.request.Request(
            self.url + path,
            method=method,
            headers={"Authorization": f"Bearer {self.token}", "Accept": "application/json"},
        )
        with urllib.request.urlopen(request, timeout=120) as response:
            body = response.read().decode("utf-8")
        return json.loads(body) if body else {}

    def libraries(self):
        return self._request("GET", "/api/libraries")

    def library_items(self, library_id):
        query = "?minified=1&limit=10000"
        return self._request("GET", f"/api/libraries/{library_id}/items{query}")

    def item(self, item_id):
        return self._request("GET", f"/api/items/{item_id}")

    def collections(self):
        return self._request("GET", "/api/collections")


def fetch_bytes(url):
    with urllib.request.urlopen(url, timeout=60) as response:
        return response.read()


def resolve_library(client, name):
    payload = client.libraries()
    rows = payload.get("libraries", payload) if isinstance(payload, dict) else payload
    matches = [row for row in rows if row.get("name") == name]
    if len(matches) != 1:
        raise IngestError(f"ABS library {name!r}: expected exactly one match, got {len(matches)}")
    folders = matches[0].get("folders") or []
    if not folders:
        raise IngestError(f"ABS library {name!r} has no folder")
    return str(matches[0]["id"]), str(folders[0]["id"])


def item_title(item):
    return item.get("media", {}).get("metadata", {}).get("title") or item.get("title")


def slugify(value, video_id):
    text = re.sub(r"[^a-z0-9]+", "-", value.lower()).strip("-")
    return f"{text[:48]}-{video_id.lower()}" if text else video_id.lower()


def split_source_title(raw):
    cleaned = re.sub(r'"[^"]*"', " ", raw)
    cleaned = re.sub(r"\([^)]*\)|\[[^\]]*\]", " ", cleaned)
    cleaned = re.sub(r"\s+(?:audio\s*libro|audiolibro)\b.*$", " ", cleaned, flags=re.IGNORECASE)
    parts = [part.strip() for part in re.split(r"\s+[-–]\s+", cleaned) if part.strip()]
    if len(parts) < 2:
        raise UsageError(f"source title has no creator/title split: {raw!r}")
    return parts[0], re.sub(r"\s+", " ", parts[1])


# Denied acquisition markers are opaque; the rationale lives outside this repo:
# See XREF-007 / XREF-017 in docs/research/external-research-index.md
DENY_DESCRIPTION_TOKENS = (
    "paypal", "amazon", "amzn to", "amzn", "audible", "goodreads",
    "denied acquisition source", "google books", "books google", "google play", "apple books",
    "itunes", "kobo", "unirte", "suscriptor", "donaciones",
)


def safe_description(info, title, author):
    """Keep reviewable synopsis lines, dropping promo/DENY and chapter timestamps."""
    lines = []
    for raw in str(info.get("description") or "").splitlines():
        line = raw.strip()
        if not line or re.match(r"^\[?\d{1,2}:\d{2}", line):
            continue
        folded = re.sub(r"[^a-z0-9 ]+", " ", line.casefold())
        if any(token in folded for token in DENY_DESCRIPTION_TOKENS):
            continue
        lines.append(line)
    text = " ".join(lines).strip()
    if len(text) < 40:
        text = f"Audiolibro completo en español: {title}, de {author}. Fuente: AMA Audiolibros."
    return text


def validate_cover(data):
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    raise IngestError("source thumbnail is neither JPEG nor PNG")


def ensure_cover_bytes(data, runner, work, video_id):
    """yt-dlp often returns WebP; normalize it to JPEG for the repo cover."""
    try:
        validate_cover(data)
        return data
    except IngestError:
        if not (data.startswith(b"RIFF") and data[8:12] == b"WEBP"):
            raise
    work = Path(work)
    work.mkdir(parents=True, exist_ok=True)
    source = work / f"{video_id}.thumb.webp"
    target = work / f"{video_id}.thumb.jpg"
    source.write_bytes(data)
    converted = runner.run(["ffmpeg", "-v", "error", "-y", "-i", str(source), str(target)])
    if converted.returncode != 0 or not target.is_file():
        raise IngestError(f"cover conversion failed for {video_id}")
    result = target.read_bytes()
    validate_cover(result)
    return result


def skeleton(info, title_dir, library, collection, retrieved_at, cover_rel, cover_mode="repo_file"):
    author, short = split_source_title(info["title"])
    video_id = info["id"].strip()
    channel = info["channel"].strip()
    return {
        "schema_version": 1,
        "identity": {"p0": f"{channel}:{video_id}", "isbn": None, "olid": None},
        "library": library,
        "paths": [f"/audiobooks/{collection}/{slugify(short, video_id)}.opus"],
        "abs_item_id": "",
        "metadata": {
            "title": short,
            "authors": [author],
            "narrators": [],
            "series": [],
            "genres": [tag for tag in (info.get("tags") or [])
                       if isinstance(tag, str) and not tag.lower().startswith("http")],
            "description": safe_description(info, short, author),
            "isbn": None,
            "language": "es",
            "_review_required": {"series": True, "isbn": True, "description": True},
        },
        "cover": {
            "mode": cover_mode,
            "value": cover_rel,
            "provenance": f"yt-dlp source thumbnail from https://www.youtube.com/watch?v={video_id}",
        },
        "collections": [collection],
        "pkm": {
            "note": f"{slugify(short, video_id)}.md",
            "dedup": "gap",
            "watch_status": "pending",
            "_review_required": {"note": True, "dedup": True, "watch_status": True},
        },
        "provenance": [],
    }


def dump_info(url, work, runner, index):
    work.mkdir(parents=True, exist_ok=True)
    out = work / f"{index:02d}.info.json"
    result = runner.run(["yt-dlp", "--dump-single-json", "--skip-download",
                         "--no-playlist", url])
    if result.returncode != 0:
        raise IngestError(f"yt-dlp metadata failed for {url}: {(result.stderr or '').strip()[:300]}")
    out.write_text(result.stdout, encoding="utf-8")
    info = json.loads(result.stdout)
    for key in ("id", "channel", "title"):
        if not isinstance(info.get(key), str) or not info[key].strip():
            raise IngestError(f"yt-dlp dump missing {key} for {url}")
    return out, info


def prepare_spec(info, work, title_root, index, library, collection, retrieved_at, runner, fetch):
    video_id = info["id"].strip()
    author, short = split_source_title(info["title"])
    title_dir = Path(title_root) / slugify(short, video_id)
    title_path = title_dir / "title.json"
    try:
        cover_rel = title_dir.relative_to(REPO_ROOT).as_posix() + "/cover.jpg"
        cover_mode = "repo_file"
    except ValueError:
        # Outside the repo (e.g. SPOKEN_LIBRARY_ROOT): absolute repo_file values
        # are rejected by the applier, so declare an absolute local path instead.
        cover_rel = str(title_dir / "cover.jpg")
        cover_mode = "local_path"
    title_dir.mkdir(parents=True, exist_ok=True)

    cover = fetch(info["thumbnail"]) if info.get("thumbnail") else b""
    cover = ensure_cover_bytes(cover, runner, work, video_id)
    (title_dir / "cover.jpg").write_bytes(cover)

    spec = skeleton(info, title_dir, library, collection, retrieved_at, cover_rel, cover_mode)
    title_path.write_text(json.dumps(spec, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    discover = runner.run([
        "python3", str(REPO_ROOT / "scripts" / "abs-metadata-discover.py"),
        "--info", str(work / f"{index:02d}.info.json"),
        "--title", str(title_path),
        "--cover", str(title_dir / "cover.jpg"),
        "--retrieved-at", retrieved_at,
    ])
    if discover.returncode != 0:
        raise IngestError(f"metadata discovery failed for {video_id}: {(discover.stderr or discover.stdout).strip()[:300]}")
    return title_path, spec["identity"]["p0"]


def download_and_optimize(url, info, downloads, backups, runner, mode="source"):
    video_id = info["id"].strip()
    output = downloads / f"{video_id}.opus"
    if mode == "encode" and output.is_file():
        # Resume only for encode mode; source mode must never reuse lossy opus.
        return output, probe_audio(output, runner)
    expected_duration = float(info.get("duration") or 0)
    source = None
    formats = ("bestaudio/best",
               "140/bestaudio[ext=m4a]/bestaudio/best",
               "251/bestaudio[ext=webm]/bestaudio/best",
               "234")
    for spec in formats:
        result = runner.run([
            "yt-dlp", "-f", spec, "-o", str(downloads / f"{video_id}.%(ext)s"), url,
        ])
        if result.returncode != 0:
            continue
        candidates = [p for p in downloads.glob(f"{video_id}.*")
                      if p.suffix.lower() in (".webm", ".m4a", ".mp4", ".mp3")
                      and p.name != output.name]
        for candidate in sorted(candidates):
            probed = probe_audio(candidate, runner)
            drift = abs(probed["duration"] - expected_duration) if expected_duration else 0
            if drift <= max(1.0, expected_duration * 0.005):
                source = candidate
                break
            candidate.unlink(missing_ok=True)  # our own truncated temp source
        if source is not None:
            break
    if source is None:
        raise IngestError(f"yt-dlp audio failed or duration drifted for {video_id}")
    if mode == "source":
        target = downloads / f"{video_id}{source.suffix.lower()}"
        if source != target:
            os.replace(source, target)
        audio = probe_audio(target, runner)
        audio["codec"] = probe_codec(target, runner)
        return target, audio
    optimized = runner.run([
        "python3", str(REPO_ROOT / "scripts" / "abs-audio-optimize.py"),
        "--input", str(source), "--source", str(source), "--preset", "opus40",
        "--backup-dir", str(backups), "--decode-check",
    ])
    if optimized.returncode != 0:
        raise IngestError(f"opus40 failed for {video_id}: {(optimized.stderr or optimized.stdout).strip()[:300]}")
    output = source.with_suffix(".opus")
    if not output.is_file():
        raise IngestError(f"opus40 output missing for {video_id}: {output}")
    canonical = downloads / f"{video_id}.opus"
    if output != canonical:
        os.replace(output, canonical)  # same temp dir; uploader expects <videoId>.opus
    audio = probe_audio(canonical, runner)
    audio["codec"] = "opus"
    return canonical, audio


def probe_audio(output, runner):
    probe = runner.run([
        "ffprobe", "-v", "error", "-show_entries", "format=duration,size",
        "-of", "json", str(output),
    ])
    if probe.returncode != 0:
        raise IngestError(f"ffprobe failed for {output.name}: {(probe.stderr or '').strip()[:300]}")
    fmt = json.loads(probe.stdout).get("format", {})
    return {"size": int(fmt["size"]), "duration": float(fmt["duration"]),
            "path": str(output)}


def probe_codec(output, runner):
    probe = runner.run([
        "ffprobe", "-v", "error", "-select_streams", "a:0",
        "-show_entries", "stream=codec_name", "-of",
        "default=nw=1:nk=1", str(output),
    ])
    codec = (probe.stdout or "").strip().lower() if probe.returncode == 0 else ""
    if not codec:
        raise IngestError(f"ffprobe returned no codec for {output.name}")
    return codec


def write_abs_item_ids(specs, client, library_id):
    rows = client.library_items(library_id).get("results", [])
    for spec_path in specs:
        title = json.loads(spec_path.read_text(encoding="utf-8"))["metadata"]["title"]
        matches = [row for row in rows if item_title(row) == title]
        if len(matches) != 1:
            raise IngestError(f"ABS item {title!r}: expected exactly one match, got {len(matches)}")
        spec = json.loads(spec_path.read_text(encoding="utf-8"))
        spec["abs_item_id"] = str(matches[0]["id"])
        spec_path.write_text(json.dumps(spec, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def preflight_urls(urls, library, collection, work, runner, retrieved_at):
    """Read-only source checks: dump metadata and run discoverer --check."""
    work = Path(work)
    work.mkdir(parents=True, exist_ok=True)
    preflight = work / "preflight"
    preflight.mkdir(parents=True, exist_ok=True)
    plans = []
    for index, source_url in enumerate(urls, 1):
        info_path, info = dump_info(source_url, work, runner, index)
        author, title = split_source_title(info["title"])
        spec_path = preflight / f"{index:02d}.title.json"
        spec = skeleton(info, preflight, library, collection, retrieved_at,
                        "preflight/no-cover.jpg")
        spec_path.write_text(json.dumps(spec, indent=2, ensure_ascii=False) + "\n",
                             encoding="utf-8")
        checked = runner.run([
            "python3", str(REPO_ROOT / "scripts" / "abs-metadata-discover.py"),
            "--info", str(info_path), "--title", str(spec_path),
            "--retrieved-at", retrieved_at, "--check",
        ])
        if checked.returncode != 0:
            raise IngestError(f"preflight failed for {source_url}: {(checked.stderr or checked.stdout).strip()[:300]}")
        plans.append({"url": source_url, "video_id": info["id"], "title": title,
                      "author": author})
    return plans


def collection_view(client, name):
    payload = client.collections()
    rows = payload.get("collections", payload) if isinstance(payload, dict) else payload
    matches = [row for row in rows if isinstance(row, dict) and row.get("name") == name]
    if len(matches) != 1:
        raise IngestError(f"ABS collection {name!r}: expected exactly one match, got {len(matches)}")
    row = matches[0]
    books = {str(book.get("id")) for book in (row.get("books") or []) if isinstance(book, dict)}
    return str(row["id"]), books


def apply_urls(urls, library, collection, url, work, downloads, backups,
               title_root, runner, client, fetch, retrieved_at, audio_mode="source"):
    library_id, _folder_id = resolve_library(client, library)
    seen = {item_title(row) for row in client.library_items(library_id).get("results", [])}
    specs, identities = [], []

    for index, source_url in enumerate(urls, 1):
        info_path, info = dump_info(source_url, work, runner, index)
        _author, title = split_source_title(info["title"])
        if title in seen:
            raise IngestError(f"ABS already has item {title!r}; refusing duplicate")
        seen.add(title)
        title_path, identity = prepare_spec(info, work, title_root, index, library, collection,
                                            retrieved_at, runner, fetch)
        output, audio = download_and_optimize(source_url, info, downloads, backups, runner,
                                              mode=audio_mode)
        spec = json.loads(title_path.read_text(encoding="utf-8"))
        spec["paths"] = [str(PurePosixPath(spec["paths"][0]).with_suffix(output.suffix))]
        title_path.write_text(json.dumps(spec, indent=2, ensure_ascii=False) + "\n",
                              encoding="utf-8")
        specs.append(title_path)
        identities.append({"video_id": info["id"], "identity": identity, "title": title,
                           "info": str(info_path), "audio": audio})

    if not specs:
        raise UsageError("no URLs supplied")

    upload = runner.run([
        "python3", str(REPO_ROOT / "scripts" / "abs-batch-upload.py"),
        *[arg for path in specs for arg in ("--spec", str(path))],
        "--library", library, "--url", url, "--downloads", str(downloads),
    ])
    if upload.returncode != 0:
        raise IngestError(f"ABS upload failed: {(upload.stderr or upload.stdout).strip()[:500]}")

    write_abs_item_ids(specs, client, library_id)

    for spec_path in specs:
        enrich = runner.run([
            "python3", str(REPO_ROOT / "scripts" / "abs-metadata-enrich.py"),
            "--apply", "--title", str(spec_path), "--url", url,
        ])
        if enrich.returncode != 0:
            raise IngestError(f"metadata apply failed for {spec_path}: {(enrich.stderr or enrich.stdout).strip()[:400]}")

    target_collection, collection_members = collection_view(client, collection)
    verified = []
    for entry in identities:
        spec = json.loads(next(p for p in specs
                               if json.loads(p.read_text(encoding="utf-8"))["identity"]["p0"] == entry["identity"]).read_text(encoding="utf-8"))
        detail = client.item(spec["abs_item_id"])
        if item_title(detail) != entry["title"]:
            raise IngestError(f"ABS readback title mismatch for {entry['video_id']}")
        media = detail.get("media") or {}
        audio_files = media.get("audioFiles") or []
        duration = (sum(float(f.get("duration") or 0) for f in audio_files)
                    or float(detail.get("duration") or 0))
        size = (sum(int((f.get("metadata") or {}).get("size") or 0) for f in audio_files)
                or int(detail.get("size") or 0))
        codec = (audio_files[0].get("codec") if audio_files else None) or "unknown"
        expected_codec = entry["audio"].get("codec")
        item_id = spec["abs_item_id"]
        collection_ok = item_id in collection_members
        expected = entry["audio"]
        drift = abs(duration - expected["duration"])
        if drift > max(1.0, expected["duration"] * 0.005):
            raise IngestError(f"ABS duration drift for {entry['video_id']}: {duration} vs {expected['duration']}")
        if size != expected["size"]:
            raise IngestError(f"ABS size mismatch for {entry['video_id']}: {size} vs {expected['size']}")
        if expected_codec and codec.lower() not in (expected_codec, "unknown"):
            raise IngestError(f"ABS codec mismatch for {entry['video_id']}: {codec} != {expected_codec}")
        if not collection_ok:
            raise IngestError(f"ABS collection membership missing for {entry['video_id']}")
        verified.append({
            "video_id": entry["video_id"],
            "item_id": spec["abs_item_id"],
            "title": entry["title"],
            "duration": duration,
            "size": size,
            "codec": codec,
            "cover_path": media.get("coverPath") or detail.get("coverPath"),
            "collection_id": target_collection,
        })
    return {"library": library, "collection": collection, "items": verified}


def main(argv=None, runner=None, client=None, fetch=None, stdout=None, stderr=None,
         now=None, work=None, title_root=None):
    out = stdout or sys.stdout
    err = stderr or sys.stderr
    parser = argparse.ArgumentParser(prog="audiobook:url-ingest", description=__doc__)
    parser.add_argument("urls", nargs="+", help="YouTube URLs to ingest")
    parser.add_argument("--library", default=DEFAULT_LIBRARY)
    parser.add_argument("--collection", default=DEFAULT_COLLECTION)
    parser.add_argument("--url", default=os.environ.get("ABS_URL", DEFAULT_URL))
    parser.add_argument("--apply", action="store_true", help="perform live work; default is dry-run")
    parser.add_argument("--dry-run", action="store_true", help="explicit alias for the default plan mode")
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--audio-mode", choices=("source", "encode"), default="source",
                        help="source preserves YouTube bytes; encode uses opus40 (default: source)")
    args = parser.parse_args(argv)

    retrieved_at = (now or datetime.now(timezone.utc)).strftime("%Y-%m-%d")
    work = Path(work or os.environ.get("AUDIOBOOK_URL_WORK")
                or "/tmp/audiobook-url-ingest")
    downloads = work / "downloads"
    backups = work / "backups"
    titles = Path(title_root or TITLE_ROOT)

    try:
        if args.dry_run or not args.apply:
            checked = preflight_urls(args.urls, args.library, args.collection, work,
                                     runner or SubprocessRunner(), retrieved_at)
            plan = {"mode": "dry-run", "urls": args.urls, "library": args.library,
                    "collection": args.collection, "retrieved_at": retrieved_at,
                    "checked": checked}
            print(json.dumps(plan, ensure_ascii=False, sort_keys=True) if args.json
                  else f"{PREFIX} dry-run: {len(checked)} URL(s) validated; nothing uploaded",
                  file=out)
            return 0

        effective_client = client or AbsClient(
            args.url, os.environ.get("ABS_API_KEY") or os.environ.get("ABS_TOKEN"))
        result = apply_urls(
            args.urls, args.library, args.collection, args.url, work, downloads, backups,
            titles, runner or SubprocessRunner(), effective_client, fetch or fetch_bytes,
            retrieved_at, args.audio_mode,
        )
        print(json.dumps(result, ensure_ascii=False, sort_keys=True) if args.json
              else f"{PREFIX} ready: {len(result['items'])} item(s) in {args.library}", file=out)
        return 0
    except UsageError as exc:
        print(f"{PREFIX} {exc}", file=err)
        return 2
    except (IngestError, OSError, ValueError, KeyError, json.JSONDecodeError) as exc:
        print(f"{PREFIX} {exc}", file=err)
        return 1


if __name__ == "__main__":
    sys.exit(main())
