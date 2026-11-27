# Manual ebook ingest — design and operator guide

Manual lane for PDF/EPUB documents into the Komga `ebooks` library. Mirror
of the audiobook manual-ingest lane (`docs/guides/audiobook-manual-ingest.md`),
adapted to documents: quarantine `~/media/inbox/` per the sysadmin SSOT,
sidecar `.ebook-ingest.json` plus human `.bib.md` stub, Komga scan with
verify-by-exact-title.

## 1. Purpose and non-goals

- Purpose: let the operator (or an agent, via `--yes --json`) move a legally
  held PDF/EPUB from the host into the cluster library with provenance, in
  minutes, without touching manifests or the Komga deployment.
- Non-goals: bulk acquisition (that is Librarr + Prowlarr once it schedules),
  format conversion (`convertToCbz` stays false everywhere), OCR or full-text
  extraction, metadata enrichment (PanSofía owns P3/P4), library creation.

## 2. Source-of-truth and path contract

```text
HOST (ingress, not SSOT)
  ~/media/inbox/paper.pdf          <- quarantine; ia/gutenberg/official only
        |
        | mise run ebook:ingest + kubectl cp
        v
K8s claim qbittorrent-data (RWO xfs, Longhorn retain)
  /data/torrents/incomplete/manual-ingest/<source-id>/   <- staged bytes
  /data/media/books/ebooks/[<area>/]<Title - Author>/    <- SSOT, hardlinks
      document files (names and bytes unchanged)
      .ebook-ingest.json                                 <- provenance (machine)
      .bib.md                                            <- provenance (human)
        |
        | Komga library "ebooks" mounts media/books/ebooks at /data/... read-only
        v
  Komga series item
```

Why the pod mounts the **whole claim** at `/data` instead of the
`media/books/ebooks` subPath:

- `link(2)` between two `subPath` views returns `EXDEV`; the repo measured
  this and rejected multi-subPath shapes
  (`apps/media/qbittorrent/base/helm-release.yaml`).
- One vfsmount for source and destination keeps inode/device identity, so the
  import is a hardlink and never a silent copy.
- Two volume entries pointing at the same PVC hang the kubelet silently at
  `ContainerCreating`. The pod manifest has exactly one `volumes:` entry.

Komga continues to read its bounded `ebooks` subPath read-only. Nothing else
in its deployment changes.

Host-side SSOT (sysadmin, not this repo): `~/media/inbox/` is quarantine,
`~/media/books/<area>/` is the canonical home with one `.bib.md` stub per
item (source URL + license) — see `~/sysadmin/docs/guides/legal-book-sources.md`
and `~/sysadmin/media/AGENTS.md` §Semantic SSOT. The cluster import does not
replace that step; it publishes from it.

## 3. Source gate

Only sources from the legal-book-sources table enter the inbox: Internet
Archive (`ia download --destdir ~/media/inbox/`), Gutenberg via offline
catalogs/OPDS/Gutendex (never scrape `gutenberg.org`), Standard Ebooks,
Wikisource, OpenStax, LibreTexts, OAPEN/DOAB, arXiv, PMC, PD HathiTrust,
LOC. **If it is not on that table, it goes by purchase or library loan,
never through this ingest.** `file` must confirm a real PDF/EPUB before the
ingest runs; the task records `--source-url` and the license note in both
the sidecar and the bib stub.

## 4. Ergonomic UX contract

| Invocation | Behavior |
|---|---|
| `mise run ebook:ingest` | Shows a numbered picker of PDF/EPUB files in `~/media/inbox`, `~/Downloads` and cwd, then prompts for missing identity and confirmation. |
| `mise run ebook:ingest <path>` | Uses the path; derives identity defaults from `Title - Author.ext`; prompts only where confidence is low. |
| `mise run ebook:ingest <path> --dry-run` | Prints the plan, never prompts, touches no cluster and no API. Diagnostic default. |
| `mise run ebook:ingest <path> --area neuro --yes --json` | Automation form: zero prompts, machine-readable result. Requires `--title` and `--author`, or a `Title - Author` filename. |

Prompt order is fixed and progressive:

1. **Source** — path or numbered choice; size and sha256 shown.
2. **Identity** — title, author, area (optional), source URL, rights note, each with a suggested default; Enter accepts the default.
3. **Destination** — exact library path and Komga library name shown once.
4. **Confirm** — `w` writes, `i` repeats the plan, `q` cancels. Nothing is written before `w`.

Exit codes (enforced by tests):

| Code | Meaning |
|---|---|
| `0` | plan printed, write verified, or operator cancelled |
| `1` | operational failure (importer, Komga scan/verify, cluster command); staged pod is kept |
| `2` | usage error (no source, unsupported/mixed extension, missing identity with `--yes`) |

## 5. Record and provenance

Manual records are honest about their origin (sidecar `.ebook-ingest.json`):

```json
{
  "source": "manual",
  "source_id": "manual:<first-12-of-sha256>",
  "title": "...",
  "author": "...",
  "area": "neuro",
  "source_url": "https://...",
  "license": "local-manual | CC-BY | PD ...",
  "doc_file_count": 1,
  "doc_bytes": 43482,
  "source_sha256": "<sha256 of exact bytes>",
  "captured_at": "2026-11-25T12:34:56Z",
  "suffix": ".pdf"
}
```

- For one file, `source_sha256` is the hash of its bytes; for a directory it
  is a stable hash over sorted `(name, sha256)` pairs.
- `license: local-manual` is a rights **note**, not a public-domain claim.
  The operator must already be entitled to import the bytes.
- The sibling `.bib.md` carries the same facts in human form (title, author,
  source URL, license, sha256, ingest timestamp) per the sysadmin stub rule.
- A directory with mixed extensions is rejected; one format per ingest.

## 6. Cluster execution contract

The orchestrator creates a throwaway pod in `media`:

- image: the already-pinned `python:3.13-alpine` digest used by qBit's init
  container (no new pin);
- command: `sleep 3600`, terminated by the task on success;
- identity: uid/gid 568, `fsGroup: 568`;
- PSS-restricted: `runAsNonRoot`, `allowPrivilegeEscalation: false`, drop
  `ALL`, `RuntimeDefault`;
- one volume entry: `persistentVolumeClaim: qbittorrent-data` at `/data`.

Sequence:

1. `kubectl apply -f -` with the manifest.
2. `kubectl wait --for=condition=Ready`.
3. `mkdir -p /data/torrents/incomplete/manual-ingest/<source-id>`.
4. `kubectl cp` each document, the sidecar record and
   `scripts/ebook-import.py` into the pod.
5. `kubectl exec python3 /tmp/ebook-import.py --record ... --source ... --dest-root /data/media [--area ...] --suffix <ext>`.
6. Resolve the Komga library by exact name (`ebooks`), `POST /api/v1/libraries/<id>/scan`.
7. Poll `/api/v1/series?library_id=<id>&search=<title>` for an exact title
   match, then accept. Count-only growth or a successful scan response is
   **not** success.
8. Remove only this run's stage directory and delete the pod.

## 7. Komga and credential boundary

- Library: exact unique name `ebooks`, resolved through `GET /api/v1/libraries`.
  No match or multiple matches is a hard failure. The task never creates a library.
- Credential: `KOMGA_EMAIL` + `KOMGA_PASSWORD` from OpenBao
  `secret/host/agent/komga` (keys `email`, `password`), exported into the one
  process. `KOMGA_URL` optionally overrides the base URL.
- The password is used only in an HTTP `Authorization: Basic` header. It is
  never in argv, stdout, stderr, plan output, JSON output or logs.
- The task never touches stats, collections, users or server settings.

## 8. Failure ownership and recovery

| Failure | Behavior | Operator action |
|---|---|---|
| unsupported/mixed extension, no source, missing identity with `--yes` | exit 2, no cluster call | fix input and rerun |
| pod never Ready | exit 1, nothing staged | inspect node pressure (`Insufficient cpu` blocks this lane like any pod) |
| importer validation fails | exit 1, staged pod kept | `kubectl exec` into the kept pod, fix, rerun |
| scan succeeds but title never appears | exit 1, staged pod kept | check Komga scan logs; library root mismatch is the usual cause |
| credential missing | exit 2, no cluster call | export via the OpenBao host-plane task |

## 9. Testability

- `tests/scripts/test-ebook-manual-ingest.py`: derive/record rules, prompts,
  CLI (dry-run purity, JSON shape, yes-path with fake runner + fake Komga,
  importer keep-pod-on-failure, credential requirement), importer
  hardlink + sidecars + rejections, docs boundary declarations.
- `tests/scripts/test-ebook-ingest-surface.sh`: no credential-shaped
  literals, no credential CLI flags, no vault-root literals.
- Live Komga read-back against the real server is a post-merge operator
  attestation with real files, never claimed by these suites.

## 10. Sample session

```text
$ mise run ebook:ingest
  [1] /home/aner/media/inbox/paper.pdf
pick a number (or q to quit): 1
title [Some Paper]: Attention Is All You Need
author []: Vaswani et al.
area (optional) []: ml
…
ebook:ingest: plan
  source:   /home/aner/media/inbox/paper.pdf
  …
  library:  ebooks (Komga, exact name; never created here)
  dest:     /data/media/books/ebooks/ml/Attention Is All You Need - Vaswani et al./
confirm [w]rite / [i]nspect / [q]uit: w
ebook:ingest: ok series=<id> title='Attention Is All You Need'
```

## 11. References

- `~/sysadmin/docs/guides/legal-book-sources.md` — the only sanctioned source table.
- `~/sysadmin/media/AGENTS.md` §Semantic SSOT — `~/media` union view vs backing store.
- Audiobook lane (pattern source): `docs/guides/audiobook-manual-ingest.md`,
  `mise/tasks/audiobook/ingest`, `scripts/audiobook-manual-ingest.py`.
- Komga ebooks library: `apps/media/komga/base/`, `scripts/komga-bootstrap.sh`,
  `odd/tasks/komga-ebooks-library.md`.
- Feature doc: `odd/tasks/ebook-ingest.md`.
