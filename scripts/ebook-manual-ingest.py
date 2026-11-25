#!/usr/bin/env python3
"""ebook:ingest orchestrator: host-side front door for manual ebook ingest.

Reads a host PDF/EPUB (quarantine `~/media/inbox/` per the sysadmin SSOT, or
any explicit path), derives the provenance record, stages the bytes into the
shared claim through a throwaway pod, hardlinks them into the Komga `ebooks`
library (same vfsmount, never a copy), scans the library via the Komga API
and verifies the item by exact title before reporting success.

Credentials live in the host environment only (never argv, never logs):
  KOMGA_EMAIL     Komga login email; read from OpenBao secret/host/agent/komga
  KOMGA_PASSWORD  Komga password; same record as above
  KOMGA_URL       optional base URL override (default https://komga.athanor.local)
"""

import argparse
import base64
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.request
import urllib.parse
from datetime import datetime, timezone
from pathlib import Path
from textwrap import dedent

PREFIX = "ebook:ingest:"
EXTENSIONS = (".pdf", ".epub")
IMPORT_SCRIPT = "/tmp/ebook-import.py"
PYTHON_IMAGE = (
    "docker.io/library/python:3.13-alpine@sha256:"
    "bf12ecc0bea3f171d55145dd02c78b5eeb09f30ee2ac9cc2b4c9e4e8f5e30741"
)
NAMESPACE = "media"
CLAIM = "qbittorrent-data"
DEFAULT_URL = "https://komga.athanor.local"
DEFAULT_LIBRARY = "ebooks"
STAGE_ROOT = "/data/torrents/incomplete/manual-ingest"
DEST_SUBPATH = "books/ebooks"


class IngestError(Exception):
    pass


class UsageError(IngestError):
    pass


def utc_now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def sha256_files(paths):
    digest = hashlib.sha256()
    for path in sorted(paths, key=lambda p: p.name):
        digest.update(path.name.encode("utf-8"))
        with open(path, "rb") as handle:
            for chunk in iter(lambda: handle.read(65536), b""):
                digest.update(chunk)
    return digest.hexdigest()


def collect_docs(path):
    candidate = Path(path).expanduser()
    if candidate.is_file():
        if candidate.suffix.lower() not in EXTENSIONS:
            raise UsageError(f"unsupported extension: {candidate.suffix} (want .pdf/.epub)")
        return [candidate]
    if candidate.is_dir():
        files = sorted(p for p in candidate.iterdir() if p.is_file())
        if not files:
            raise UsageError(f"no files in directory: {candidate}")
        suffixes = {p.suffix.lower() for p in files}
        if len(suffixes) > 1:
            raise UsageError(f"mixed extensions in directory: {sorted(suffixes)}")
        if next(iter(suffixes)) not in EXTENSIONS:
            raise UsageError(f"unsupported extension: {sorted(suffixes)} (want .pdf/.epub)")
        return files
    raise UsageError(f"no such file or directory: {path}")


def split_identity(filename):
    stem = Path(filename).stem
    if " - " in stem:
        title, author = stem.split(" - ", 1)
        return title.strip(), author.strip()
    return stem, ""


def derive_record(paths, title=None, author=None, area="", source_id=None,
                   source_url="", license_note="local-manual"):
    suffixes = {p.suffix.lower() for p in paths}
    if len(suffixes) > 1:
        raise UsageError("mixed extensions are rejected: one format per ingest")
    suffix = paths[0].suffix.lower()
    if suffix not in EXTENSIONS:
        raise UsageError(f"unsupported extension: {suffix}")
    guess_title, guess_author = split_identity(paths[0].name)
    record = {
        "source": "manual",
        "title": title or guess_title,
        "author": author or guess_author,
        "area": area,
        "source_id": source_id or f"manual:{sha256_files(paths)[:12]}",
        "source_url": source_url or "local-manual",
        "license": license_note,
        "doc_file_count": len(paths),
        "doc_bytes": sum(p.stat().st_size for p in paths),
        "source_sha256": sha256_files(paths),
        "captured_at": utc_now(),
        "suffix": suffix,
    }
    if not record["title"] or not record["author"]:
        raise UsageError("title and author are required (filename heuristic failed)")
    return record


def ask(prompt, default=None, input_fn=input):
    label = f"{prompt} [{default}]: " if default else f"{prompt}: "
    try:
        answer = input_fn(label).strip()
    except EOFError:
        raise UsageError("no input available (use --yes with --title/--author for non-interactive)")
    if answer:
        return answer
    if default is not None:
        return default
    while not answer:
        try:
            answer = input_fn(f"{prompt} (required): ").strip()
        except EOFError:
            raise UsageError("no input available")
    return answer


def confirm(input_fn=input, plan_fn=None):
    while True:
        try:
            answer = input_fn("confirm [w]rite / [i]nspect / [q]uit: ").strip().lower()
        except EOFError:
            raise UsageError("no input available")
        if answer == "w":
            return True
        if answer == "q":
            return False
        if answer == "i" and plan_fn is not None:
            plan_fn()
        else:
            print("answer w, i or q")


def choose_path(candidates, input_fn=input):
    for index, path in enumerate(candidates, 1):
        print(f"  [{index}] {path}")
    while True:
        try:
            answer = input_fn("pick a number (or q to quit): ").strip().lower()
        except EOFError:
            raise UsageError("no input available")
        if answer == "q":
            raise UsageError("cancelled by operator")
        if answer.isdigit() and 1 <= int(answer) <= len(candidates):
            return candidates[int(answer) - 1]
        print(f"enter 1-{len(candidates)} or q")


def discover_docs():
    roots = [Path.home() / "media" / "inbox", Path.home() / "Downloads", Path.cwd()]
    found = []
    for root in roots:
        if not root.is_dir():
            continue
        for path in sorted(root.iterdir()):
            if path.is_file() and path.suffix.lower() in EXTENSIONS:
                found.append(path)
    return found


class SubprocessRunner:
    def __init__(self, calls=None):
        self.calls = calls if calls is not None else []

    def run(self, argv, **kwargs):
        self.calls.append(list(argv))
        return subprocess.run(argv, **kwargs)


class KomgaClient:
    def __init__(self, base_url, email, password):
        self.base_url = base_url.rstrip("/")
        token = base64.b64encode(f"{email}:{password}".encode("utf-8")).decode("ascii")
        self.headers = {"Authorization": f"Basic {token}", "Accept": "application/json"}

    def _get(self, path, params=None):
        url = self.base_url + path
        if params:
            url += "?" + urllib.parse.urlencode(params)
        request = urllib.request.Request(url, headers=self.headers)
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.loads(response.read().decode("utf-8"))

    def _post(self, path):
        request = urllib.request.Request(
            self.base_url + path, data=b"", headers=self.headers, method="POST"
        )
        with urllib.request.urlopen(request, timeout=60) as response:
            return response.status

    def resolve_library(self, name):
        libraries = self._get("/api/v1/libraries")
        matches = [lib for lib in libraries if lib.get("name") == name]
        if len(matches) != 1:
            raise IngestError(
                f"library {name!r}: found {len(matches)} matches (need exactly 1); never created here"
            )
        return matches[0]["id"]

    def scan(self, library_id):
        self._post(f"/api/v1/libraries/{library_id}/scan")

    def find_series(self, library_id, title):
        page = self._get("/api/v1/series", {"library_id": library_id, "search": title})
        items = page.get("content", page if isinstance(page, list) else [])
        return [s for s in items if (s.get("metadata") or {}).get("title") == title]


def pod_manifest(pod):
    return dedent(
        f"""\
        apiVersion: v1
        kind: Pod
        metadata:
          name: {pod}
          namespace: {NAMESPACE}
          labels:
            app.kubernetes.io/name: ebook-ingest
            app.kubernetes.io/component: manual-ingest
        spec:
          restartPolicy: Never
          securityContext:
            runAsNonRoot: true
            runAsUser: 568
            runAsGroup: 568
            fsGroup: 568
            seccompProfile:
              type: RuntimeDefault
          containers:
            - name: ingest
              image: {PYTHON_IMAGE}
              command: ["sleep", "3600"]
              securityContext:
                allowPrivilegeEscalation: false
                capabilities:
                  drop: ["ALL"]
                readOnlyRootFilesystem: true
              resources:
                requests:
                  cpu: 10m
                  memory: 32Mi
                limits:
                  cpu: 100m
                  memory: 64Mi
              volumeMounts:
                - name: claim
                  mountPath: /data
          volumes:
            - name: claim
              persistentVolumeClaim:
                claimName: {CLAIM}
        """
    )


def verify_series(client, library_id, title, timeout):
    deadline = time.time() + timeout
    while True:
        matches = client.find_series(library_id, title)
        if matches:
            return matches[0]
        if time.time() >= deadline:
            raise IngestError(f"series {title!r} not visible after scan ({timeout}s)")
        time.sleep(5)


def perform_write(record, paths, runner, client, library, timeout, repo_root, input_script):
    pod = f"ebook-ingest-{record['source_sha256'][:8]}"
    stage = f"{STAGE_ROOT}/{record['source_id'].replace(':', '-')}"
    manifest = pod_manifest(pod)
    apply_proc = runner.run(
        ["kubectl", "apply", "-n", NAMESPACE, "-f", "-"],
        input=manifest.encode("utf-8"), capture_output=True,
    )
    if apply_proc.returncode != 0:
        raise IngestError(f"pod apply failed: {apply_proc.stderr.decode()[:300]}")
    wait_proc = runner.run(
        ["kubectl", "wait", "-n", NAMESPACE, f"pod/{pod}",
         "--for=condition=Ready", "--timeout=120s"], capture_output=True,
    )
    if wait_proc.returncode != 0:
        raise IngestError("ingest pod never became Ready; staged pod kept for inspection")
    try:
        exec_base = ["kubectl", "exec", "-n", NAMESPACE, pod, "--"]
        runner.run(exec_base + ["mkdir", "-p", stage], capture_output=True, check=True)
        for path in paths:
            cp = runner.run(
                ["kubectl", "cp", "-n", NAMESPACE, str(path), f"{pod}:{stage}/"],
                capture_output=True,
            )
            if cp.returncode != 0:
                raise IngestError(f"kubectl cp failed for {path.name}; staged pod kept")
        runner.run(
            ["kubectl", "cp", "-n", NAMESPACE, input_script, f"{pod}:{IMPORT_SCRIPT}"],
            capture_output=True, check=True,
        )
        area_args = ["--area", record["area"]] if record["area"] else []
        imp = runner.run(
            exec_base + ["python3", IMPORT_SCRIPT, "--record", json.dumps(record),
                         "--source", stage, "--dest-root", "/data/media"]
            + area_args + ["--suffix", record["suffix"]],
            capture_output=True,
        )
        if imp.returncode != 0:
            raise IngestError(
                f"in-pod import failed: {imp.stderr.decode()[:300]}; staged pod kept"
            )
        library_id = client.resolve_library(library)
        client.scan(library_id)
        series = verify_series(client, library_id, record["title"], timeout)
        return series
    finally:
        runner.run(["kubectl", "delete", "-n", NAMESPACE, "pod", pod, "--wait=false"],
                   capture_output=True)


def print_plan(record, paths, library, out):
    dest = f"/data/media/{DEST_SUBPATH}/"
    if record["area"]:
        dest += f"{record['area']}/"
    dest += f"{record['title']} - {record['author']}/"
    out.write(
        f"{PREFIX} plan\n"
        f"  source:   {', '.join(str(p) for p in paths)}\n"
        f"  sha256:   {record['source_sha256']}\n"
        f"  bytes:    {record['doc_bytes']} in {record['doc_file_count']} file(s)\n"
        f"  title:    {record['title']}\n"
        f"  author:   {record['author']}\n"
        f"  area:     {record['area'] or '(none)'}\n"
        f"  library:  {library} (Komga, exact name; never created here)\n"
        f"  dest:     {dest}\n"
        f"  source:   {record['source_url']}\n"
        f"  license:  {record['license']}\n"
    )


def build_parser():
    parser = argparse.ArgumentParser(description="Ingest a host ebook into Komga ebooks")
    parser.add_argument("path", nargs="?", help="Host PDF/EPUB file or directory")
    parser.add_argument("--title", help="Book title (prompted when omitted)")
    parser.add_argument("--author", help="Book author (prompted when omitted)")
    parser.add_argument("--area", default="", help="Area subdir under ebooks (optional)")
    parser.add_argument("--source-id", help="Manual provenance id (default manual:<sha12>)")
    parser.add_argument("--source-url", default="", help="Origin URL recorded in the bib stub")
    parser.add_argument("--license", default="local-manual",
                        help="Rights note stored in the sidecar (default: local-manual)")
    parser.add_argument("--library", default=DEFAULT_LIBRARY,
                        help="Komga library exact name (default: ebooks). Never created here.")
    parser.add_argument("--url", default="",
                        help="Komga base URL override (default KOMGA_URL or https://komga.athanor.local)")
    parser.add_argument("--timeout", type=int, default=120,
                        help="Seconds to wait for series read-back (default: 120)")
    parser.add_argument("--dry-run", action="store_true",
                        help="Print the plan and exit; nothing is written")
    parser.add_argument("--yes", action="store_true",
                        help="Non-interactive: requires path, title and author. No prompts.")
    parser.add_argument("--json", action="store_true",
                        help="Emit only machine-readable JSON (plan or result)")
    return parser


def main(argv=None, runner=None, komga_client=None, input_fn=input,
         repo_root=None, out=None, err=None):
    out = out or sys.stdout
    err = err or sys.stderr
    args = build_parser().parse_args(argv)
    runner = runner or SubprocessRunner()
    repo_root = repo_root or str(Path(__file__).resolve().parents[1])

    if args.path:
        paths = collect_docs(args.path)
    elif args.yes:
        raise UsageError("--yes requires a path")
    else:
        candidates = discover_docs()
        if not candidates:
            raise UsageError("no PDF/EPUB found in ~/media/inbox, ~/Downloads or cwd; pass a path")
        paths = collect_docs(str(choose_path(candidates, input_fn)))

    title = args.title
    author = args.author
    if args.dry_run:
        # Diagnostic default: never prompt, never touch cluster or API.
        # Identity comes from flags or the filename heuristic, else fail.
        record = derive_record(
            paths, title=title, author=author, area=args.area,
            source_id=args.source_id, source_url=args.source_url,
            license_note=args.license,
        )
    else:
        if not args.yes:
            guess_title, guess_author = split_identity(paths[0].name)
            title = ask("title", title or guess_title, input_fn)
            author = ask("author", author or guess_author, input_fn)
        record = derive_record(
            paths, title=title, author=author, area=args.area,
            source_id=args.source_id, source_url=args.source_url,
            license_note=args.license,
        )

    if args.json and args.dry_run:
        out.write(json.dumps({"plan": record, "paths": [str(p) for p in paths],
                              "library": args.library}) + "\n")
        return 0
    if args.dry_run:
        print_plan(record, paths, args.library, out)
        return 0

    if not args.yes:
        print_plan(record, paths, args.library, out)
        if not confirm(input_fn, lambda: print_plan(record, paths, args.library, out)):
            out.write(f"{PREFIX} cancelled by operator\n")
            return 0

    email = os.environ.get("KOMGA_EMAIL", "")
    password = os.environ.get("KOMGA_PASSWORD", "")
    if not email or not password:
        raise UsageError("KOMGA_EMAIL and KOMGA_PASSWORD are required (OpenBao secret/host/agent/komga)")
    client = komga_client or KomgaClient(args.url or os.environ.get("KOMGA_URL", DEFAULT_URL),
                                         email, password)
    series = perform_write(record, paths, runner, client, args.library,
                           args.timeout, repo_root,
                           os.path.join(repo_root, "scripts", "ebook-import.py"))
    series_id = series.get("id", "")
    if args.json:
        out.write(json.dumps({"ok": True, "series_id": series_id,
                              "title": record["title"]}) + "\n")
    else:
        out.write(f"{PREFIX} ok series={series_id} title={record['title']!r}\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except UsageError as exc:
        print(f"{PREFIX} usage error: {exc}", file=sys.stderr)
        sys.exit(2)
    except IngestError as exc:
        print(f"{PREFIX} error: {exc}", file=sys.stderr)
        sys.exit(1)
