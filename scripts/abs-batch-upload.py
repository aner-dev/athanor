#!/usr/bin/env python3
"""Upload a batch of local audio files to an existing Audiobookshelf library.

Contract: library and folder are resolved by name/id through read-only GETs; the
destination path is created by ABS. Every item is verified by an item-count
read-back after scan. ABS_API_KEY is read from the environment only: it is
never printed, committed or passed in argv. No library is created here.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

DEFAULT_URL = "https://audiobookshelf.athanor.local"


class UploadError(Exception):
    """Fail-closed condition: nothing else should be written."""


def api_request(url: str, token: str, path: str, *, method: str = "GET",
                payload: dict | None = None) -> bytes:
    data = None
    headers = {"Authorization": f"Bearer {token}", "Accept": "application/json"}
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(url.rstrip("/") + path, data=data,
                                     headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            return response.read()
    except urllib.error.URLError as exc:
        raise UploadError(f"{method} {path} failed: {type(exc).__name__}") from None


def api_json(url: str, token: str, path: str, *, method: str = "GET",
             payload: dict | None = None) -> dict:
    raw = api_request(url, token, path, method=method, payload=payload)
    try:
        return json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, ValueError) as exc:
        raise UploadError(f"{method} {path} returned non-JSON") from None


def resolve_library(client: tuple[str, str], name: str) -> tuple[str, str]:
    url, token = client
    libraries = api_json(url, token, "/api/libraries").get("libraries", [])
    matches = [item for item in libraries if item.get("name") == name]
    if len(matches) != 1:
        raise UploadError(f"library match is not unique: {name}")
    folders = matches[0].get("folders") or []
    if not folders:
        raise UploadError(f"library has no folders: {name}")
    return str(matches[0]["id"]), str(folders[0]["id"])


def item_total(client: tuple[str, str], library_id: str) -> int:
    url, token = client
    query = urllib.parse.urlencode({"minified": 1, "limit": 1})
    page = api_json(url, token, f"/api/libraries/{library_id}/items?{query}")
    return int(page.get("total", 0))


def upload_file(url: str, token: str, library_id: str, folder_id: str,
                title: str, path: Path) -> None:
    """Multipart POST built in-process: no shell, no token in argv or logs."""
    boundary = "----absbatchupload"
    fields = [("title", title), ("library", library_id), ("folder", folder_id)]
    parts = []
    for name, value in fields:
        parts.append(
            f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n'
            f'{value}\r\n'.encode("utf-8"))
    parts.append(
        (f'--{boundary}\r\nContent-Disposition: form-data; name="0"; '
         f'filename="{path.name}"\r\nContent-Type: application/octet-stream\r\n\r\n').encode("utf-8"))
    parts.append(path.read_bytes())
    parts.append(f"\r\n--{boundary}--\r\n".encode("utf-8"))
    request = urllib.request.Request(
        url.rstrip("/") + "/api/upload", data=b"".join(parts),
        headers={"Authorization": f"Bearer {token}",
                 "Content-Type": f"multipart/form-data; boundary={boundary}"},
        method="POST")
    try:
        with urllib.request.urlopen(request, timeout=600) as response:
            response.read()
    except urllib.error.URLError as exc:
        raise UploadError(f"upload failed for {title}: {type(exc).__name__}") from None


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--spec", required=True, action="append",
                        help="title.json with metadata.title and one local path (repeatable)")
    parser.add_argument("--library", default="audiobooks")
    parser.add_argument("--url", default=os.environ.get("ABS_URL", DEFAULT_URL))
    parser.add_argument("--downloads", type=Path,
                        default=Path("/tmp/ama-abs-download"),
                        help="directory holding <videoId>.mp3 files")
    parser.add_argument("--timeout", type=int, default=12, help="post-scan polls")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)

    token = os.environ.get("ABS_API_KEY") or os.environ.get("ABS_TOKEN")
    if not token:
        print("abs-batch-upload: ABS_API_KEY is required (host-plane only)", file=sys.stderr)
        return 2

    specs = []
    for raw in args.spec:
        spec = json.loads(Path(raw).read_text(encoding="utf-8"))
        title = spec["metadata"]["title"]
        rel = spec["paths"][0]
        source = next((entry for entry in spec.get("provenance", [])
                       if entry.get("role") == "source-dump"), None)
        if source is None:
            raise UploadError(f"spec has no source-dump provenance: {raw}")
        video_id = urllib.parse.parse_qs(
            urllib.parse.urlparse(source["url"]).query).get("v", [None])[0]
        if not video_id:
            raise UploadError(f"source URL has no video id: {source['url']}")
        suffix = Path(rel).suffix or ".mp3"
        local = args.downloads / f"{video_id}{suffix}"
        if not local.is_file():
            raise UploadError(f"audio file is missing for {title}: {local}")
        specs.append((title, local, rel))

    client = (args.url, token)
    library_id, folder_id = resolve_library(client, args.library)
    print(f"resolved library={library_id} folder={folder_id}", flush=True)
    if args.dry_run:
        print(f"dry-run: {len(specs)} item(s), nothing uploaded")
        return 0

    baseline = item_total(client, library_id)
    for title, local, _ in specs:
        upload_file(args.url, token, library_id, folder_id, title, local)
        print(f"uploaded: {title}", flush=True)
    # ABS answers the scan trigger with an empty or text body in some versions.
    # The proof is the item-count read-back below, never the scan response.
    api_request(args.url, token, f"/api/libraries/{library_id}/scan", method="POST")
    print("scan requested", flush=True)

    current = baseline
    for _ in range(args.timeout):
        current = item_total(client, library_id)
        if current - baseline >= len(specs):
            print(f"verified {len(specs)} item(s): {baseline} -> {current}", flush=True)
            return 0
        time.sleep(2)
    raise UploadError(
        f"scan completed but library total grew {current - baseline} of {len(specs)}")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (UploadError, OSError, KeyError, ValueError, json.JSONDecodeError) as exc:
        print(f"abs-batch-upload: {exc}", file=sys.stderr)
        sys.exit(1)
