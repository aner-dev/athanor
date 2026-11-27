#!/usr/bin/env python3
"""Ergonomic host-to-PVC audiobook ingest orchestrator (stdlib only).

The host path is an ingress, never a second library root. This script derives a
manual record, stages bytes into a throwaway pod that mounts the whole
`qbittorrent-data` claim at /data, runs the existing hardlink importer there,
triggers an ABS scan and verifies the item by exact title.

No credential is read from argv or printed. No cluster/API call happens in
dry-run. Cluster and ABS adapters are injectable so the public CLI is testable
offline.
"""

import argparse
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from textwrap import dedent

PREFIX = "audiobook:ingest:"
EXTENSIONS = (".mp3", ".m4b", ".flac", ".ogg", ".opus")
IMPORT_SCRIPT = "/tmp/free-audiobook-import.py"
PYTHON_IMAGE = (
    "docker.io/library/python:3.13-alpine@sha256:"
    "bf12ecc0bea3f171d55145dd02c78b5eeb09f30ee2ac9cc2b4c9e4e8f5e30741"
)
NAMESPACE = "media"
CLAIM = "qbittorrent-data"
DEFAULT_URL = "https://audiobookshelf.athanor.local"


class IngestError(Exception):
    """Operational failure: exit 1, stderr diagnostic, staged pod kept."""


class UsageError(IngestError):
    """Input/usage failure: exit 2, no cluster interaction."""


def utc_now():
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def sha256_files(paths):
    ordered = sorted(paths, key=lambda p: p.name)
    if len(ordered) == 1:
        return hashlib.sha256(ordered[0].read_bytes()).hexdigest()
    digest = hashlib.sha256()
    for path in ordered:
        digest.update(path.name.encode("utf-8") + b"\0")
        digest.update(hashlib.sha256(path.read_bytes()).hexdigest().encode("ascii") + b"\0")
    return digest.hexdigest()


def collect_audio(path):
    source = Path(path).expanduser().resolve()
    if source.is_file():
        if source.suffix.lower() not in EXTENSIONS:
            raise UsageError(f"unsupported audio extension: {source.suffix}")
        return [source]
    if source.is_dir():
        found = sorted((p for p in source.iterdir()
                        if p.is_file() and p.suffix.lower() in EXTENSIONS),
                       key=lambda p: p.name)
        if not found:
            raise UsageError(f"no audio files with extensions {EXTENSIONS} in {source}")
        return found
    raise UsageError(f"source path does not exist: {source}")


def derive_record(paths, title=None, author=None, source_id=None, license_note=None,
                  captured_at=None, now=None):
    for path in paths:
        if path.suffix.lower() not in EXTENSIONS:
            raise IngestError(f"unsupported audio extension: {path.suffix}")
    digest = sha256_files(paths)
    stem = paths[0].stem if len(paths) == 1 else paths[0].parent.name
    parts = [part.strip() for part in stem.split(" - ", 1)]
    guessed_title, guessed_author = (parts[0], parts[1]) if len(parts) == 2 else (stem, "")
    return {
        "source": "manual",
        "source_id": source_id or f"manual:{digest[:12]}",
        "title": title or guessed_title,
        "author": author or guessed_author,
        "license_url": license_note or "local-manual",
        "runtime_seconds": 0,
        "narrators": [],
        "audio_bytes": sum(p.stat().st_size for p in paths),
        "audio_file_count": len(paths),
        "captured_at": captured_at or (now or datetime.now(timezone.utc)).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "source_sha256": digest,
    }


def audio_suffix(paths):
    suffixes = {p.suffix.lower() for p in paths}
    if len(suffixes) != 1:
        raise UsageError(f"mixed audio extensions {sorted(suffixes)}; use one format per ingest")
    return suffixes.pop()


def ask(prompt, default=None, input_fn=input):
    suffix = f" [{default}]" if default not in (None, "") else ""
    for _ in range(3):
        try:
            raw = input_fn(f"{prompt}{suffix}: ")
        except (EOFError, KeyboardInterrupt):
            if default not in (None, ""):
                return default
            raise IngestError("interactive input required; pass --yes with --title and --author")
        value = (raw or "").strip()
        if value:
            return value
        if default not in (None, ""):
            return default
    raise IngestError(f"no value supplied for {prompt.lower()}")


def confirm(input_fn=input, plan_fn=None):
    while True:
        answer = ask("Write + scan + verify", default="n", input_fn=input_fn).lower()
        if answer in ("y", "yes", "w", "write"):
            return True
        if answer == "i" and plan_fn is not None:
            plan_fn()
            continue
        return False


def choose_path(candidates, input_fn=input):
    print("No path given. Recent audio files:", file=sys.stderr)
    for index, name in enumerate(candidates, 1):
        print(f"  {index}) {name}", file=sys.stderr)
    choice = ask("Select", default="1", input_fn=input_fn)
    if choice.isdigit() and 1 <= int(choice) <= len(candidates):
        return candidates[int(choice) - 1]
    return choice


def discover_audio():
    roots = [Path.home() / "Downloads", Path.cwd()]
    seen, found = set(), []
    for root in roots:
        if not root.is_dir():
            continue
        for path in root.iterdir():
            if not path.is_file() or path.suffix.lower() not in EXTENSIONS or path in seen:
                continue
            seen.add(path)
            found.append((path.stat().st_mtime, str(path)))
    found.sort(reverse=True)
    return [path for _, path in found[:20]]


class SubprocessRunner:
    def run(self, argv, input_text=None, capture=False):
        return subprocess.run(argv, input=input_text, text=True,
                              capture_output=capture, check=False)


class AbsClient:
    def __init__(self, url, token):
        if not token:
            raise IngestError("ABS_API_KEY (or legacy ABS_TOKEN) is required for the write path")
        self.url = url.rstrip("/")
        self.token = token

    def _request(self, method, path):
        request = urllib.request.Request(
            self.url + path,
            method=method,
            headers={"Authorization": f"Bearer {self.token}", "Accept": "application/json"},
        )
        with urllib.request.urlopen(request, timeout=15) as response:
            body = response.read().decode("utf-8")
        return json.loads(body) if body else {}

    def libraries(self):
        return self._request("GET", "/api/libraries")

    def scan(self, library_id):
        self._request("POST", f"/api/libraries/{library_id}/scan")

    def library_items(self, library_id):
        return self._request("GET", f"/api/libraries/{library_id}/items").get("results", [])

    def item(self, item_id):
        return self._request("GET", f"/api/items/{item_id}")


def pod_manifest(pod):
    return dedent(f"""\
        apiVersion: v1
        kind: Pod
        metadata:
          name: {pod}
          namespace: {NAMESPACE}
        spec:
          restartPolicy: Never
          terminationGracePeriodSeconds: 0
          containers:
            - name: ingest
              image: {PYTHON_IMAGE}
              command: ["sh", "-c", "sleep 3600"]
              securityContext:
                runAsNonRoot: true
                runAsUser: 568
                runAsGroup: 568
                allowPrivilegeEscalation: false
                capabilities:
                  drop: ["ALL"]
                seccompProfile:
                  type: RuntimeDefault
              volumeMounts:
                - name: media
                  mountPath: /data
          securityContext:
            fsGroup: 568
          volumes:
            - name: media
              persistentVolumeClaim:
                claimName: {CLAIM}
        """)


def resolve_library(client, name):
    payload = client.libraries()
    rows = payload.get("libraries", payload) if isinstance(payload, dict) else payload
    matches = [row for row in rows if row.get("name") == name]
    if len(matches) != 1:
        raise IngestError(f"ABS library {name!r}: expected exactly one match, got {len(matches)}")
    return matches[0]["id"]


def item_title(item):
    return item.get("media", {}).get("metadata", {}).get("title") or item.get("title")


def verify_item(client, library_id, title, timeout):
    for attempt in range(max(1, timeout)):
        matches = [row for row in client.library_items(library_id) if item_title(row) == title]
        if len(matches) == 1:
            detail = client.item(matches[0]["id"])
            if item_title(detail) == title:
                return detail["id"]
            raise IngestError("ABS scan produced an ambiguous item detail; pod kept for diagnosis")
        if attempt + 1 < timeout:
            time.sleep(1)
    raise IngestError(f"ABS item {title!r} not visible after scan; pod kept for diagnosis")


def perform_write(record, paths, suffix, runner, client, library, timeout, repo_root, input_script):
    pod = f"audiobook-ingest-{os.getpid()}"
    run_id = record["source_id"].replace(":", "-").replace("/", "-")
    stage = f"/data/torrents/incomplete/manual-ingest/{run_id}"
    runner.run(["kubectl", "-n", NAMESPACE, "apply", "-f", "-"], input_text=pod_manifest(pod))
    runner.run(["kubectl", "-n", NAMESPACE, "wait", f"pod/{pod}",
                "--for=condition=Ready", "--timeout=120s"])
    runner.run(["kubectl", "-n", NAMESPACE, "exec", pod, "--", "mkdir", "-p", stage])

    with tempfile.TemporaryDirectory(prefix="audiobook-manual-record-") as tmp:
        record_path = Path(tmp) / "record.json"
        record_path.write_text(json.dumps(record, sort_keys=True) + "\n", encoding="utf-8")
        for path in paths:
            runner.run(["kubectl", "-n", NAMESPACE, "cp", str(path), f"{pod}:{stage}/{path.name}"])
        runner.run(["kubectl", "-n", NAMESPACE, "cp", str(record_path), f"{pod}:{stage}/record.json"])
        runner.run(["kubectl", "-n", NAMESPACE, "cp", str(input_script), f"{pod}:{IMPORT_SCRIPT}"])

        result = runner.run(
            ["kubectl", "-n", NAMESPACE, "exec", pod, "--", "python3", IMPORT_SCRIPT,
             "--record", f"{stage}/record.json", "--source", stage, "--dest-root", "/data/media",
             "--suffix", suffix],
            capture=True,
        )
        if result.returncode != 0:
            raise IngestError(f"importer failed; pod {pod} kept for diagnosis: {result.stderr.strip()}")
        imported = json.loads(result.stdout)

    library_id = resolve_library(client, library)
    client.scan(library_id)
    item_id = verify_item(client, library_id, record["title"], timeout)
    removed = runner.run(["kubectl", "-n", NAMESPACE, "exec", pod, "--", "rm", "-rf", stage])
    deleted = runner.run(["kubectl", "-n", NAMESPACE, "delete", "pod", pod,
                           "--ignore-not-found", "--wait=false"])
    cleanup = ("deleted" if removed.returncode == 0 and deleted.returncode == 0
               else f"INCOMPLETE rm={removed.returncode} delete={deleted.returncode}; manual cleanup required")
    return {
        "destination": imported["destination"],
        "item_id": item_id,
        "title": record["title"],
        "library": library,
        "linked_count": imported["linked_count"],
        "linked_bytes": imported["linked_bytes"],
        "pod_cleanup": cleanup,
    }


def print_plan(record, paths, library, out):
    print(f"{PREFIX} source: {', '.join(str(p) for p in paths)}", file=out)
    print(f"{PREFIX} title: {record['title']} | author: {record['author']}", file=out)
    print(f"{PREFIX} source_id: {record['source_id']} | sha256: {record['source_sha256']}", file=out)
    print(f"{PREFIX} destination: /data/media/audiobooks/{record['title']} - {record['author']}", file=out)
    print(f"{PREFIX} ABS library: {library} (exact name, never created by this task)", file=out)


def main(argv=None, runner=None, abs_client=None, input_fn=input,
         stdout=None, stderr=None, now=None, token=None):
    out = stdout or sys.stdout
    err = stderr or sys.stderr
    parser = argparse.ArgumentParser(
        prog="audiobook:ingest",
        description="Interactively ingest a host audio file into the ABS audiobook library.",
    )
    parser.add_argument("path", nargs="?", help="host audio file or directory (optional)")
    parser.add_argument("--title", help="book title (interactive prompt if omitted)")
    parser.add_argument("--author", help="book author (interactive prompt if omitted)")
    parser.add_argument("--source-id", help="manual provenance id (default: manual:<sha12>)")
    parser.add_argument("--license", dest="license_note", help="rights note (default: local-manual)")
    parser.add_argument("--library", default="audiobooks", help="ABS library exact name")
    parser.add_argument("--url", default=os.environ.get("ABS_URL", DEFAULT_URL), help="ABS base URL")
    parser.add_argument("--timeout", type=int, default=60, help="seconds to wait for item read-back")
    parser.add_argument("--dry-run", action="store_true", help="print the plan, touch nothing")
    parser.add_argument("--yes", action="store_true", help="non-interactive: require identity flags")
    parser.add_argument("--json", action="store_true", help="emit only machine-readable JSON")
    args = parser.parse_args(argv)

    try:
        source = args.path
        if not source:
            if args.yes or args.dry_run:
                raise UsageError("no source path provided; pass a path or run interactively")
            candidates = discover_audio()
            if not candidates:
                raise UsageError("no source found in ~/Downloads or the current directory")
            source = choose_path(candidates, input_fn=input_fn)
        paths = collect_audio(source)
        suffix = audio_suffix(paths)

        record = derive_record(
            paths, title=args.title, author=args.author, source_id=args.source_id,
            license_note=args.license_note, now=now,
        )
        if not args.yes and not args.dry_run:
            if not args.title:
                record["title"] = ask("Title", default=record["title"] or None, input_fn=input_fn)
            if not args.author:
                record["author"] = ask("Author", default=record["author"] or None, input_fn=input_fn)
            if not args.source_id:
                record["source_id"] = ask("Source id", default=record["source_id"], input_fn=input_fn)
            if not args.license_note:
                record["license_url"] = ask("Rights note", default=record["license_url"], input_fn=input_fn)
        elif not record["title"] or not record["author"]:
            raise UsageError("--yes requires --title and --author (or a 'Title - Author' filename)")

        if not args.json:
            print_plan(record, paths, args.library, out)
            print(f"{PREFIX} format: {suffix}", file=out)

        if args.dry_run:
            if args.json:
                print(json.dumps({"mode": "dry-run", "record": record}, sort_keys=True), file=out)
            else:
                print(f"{PREFIX} dry-run; nothing written", file=out)
            return 0

        plan_stream = err if args.json else out
        if not args.yes and not confirm(
                input_fn=input_fn,
                plan_fn=lambda: print_plan(record, paths, args.library, plan_stream),
        ):
            print(f"{PREFIX} cancelled; nothing written", file=out)
            return 0

        effective_token = token if token is not None else (
            os.environ.get("ABS_API_KEY") or os.environ.get("ABS_TOKEN")
        )
        client = abs_client or AbsClient(args.url, effective_token)
        repo_root = Path(__file__).resolve().parents[1]
        summary = perform_write(
            record, paths, suffix, runner or SubprocessRunner(), client, args.library,
            args.timeout, repo_root, repo_root / "scripts" / "free-audiobook-import.py",
        )
        if summary["pod_cleanup"] != "deleted":
            print(f"{PREFIX} WARNING: {summary['pod_cleanup']}", file=err)
        if args.json:
            print(json.dumps(summary, sort_keys=True), file=out)
        else:
            print(f"{PREFIX} ready: {summary['title']} -> {summary['item_id']}", file=out)
        return 0
    except UsageError as exc:
        print(f"{PREFIX} {exc}", file=err)
        return 2
    except (IngestError, ValueError, OSError, KeyError, json.JSONDecodeError) as exc:
        print(f"{PREFIX} {exc}", file=err)
        return 1


if __name__ == "__main__":
    sys.exit(main())
