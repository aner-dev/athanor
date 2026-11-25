---
name: ebook-ingest
description: "Trigger: ingest ebook, importar PDF/EPUB a Komga, ebook manual ingest, llevar un paper al cluster, host-to-PVC documents. Manual host→Komga ebooks lane: quarantine, provenance, hardlink publish, scan + verify-by-title."
license: Apache-2.0
metadata:
  author: "aner"
  version: "1.0"
  status: active
  guides:
    - "docs/guides/ebook-manual-ingest.md"
    - "~/sysadmin/docs/guides/legal-book-sources.md"
  tags: "ebooks,komga,ingest,manual-lane,provenance"
---

# Ebook Ingest

## Activation Contract

Apply when the operator (human or agent) wants a host-held PDF/EPUB inside
the Komga `ebooks` library: ingest a paper, a book, a manual, stage host
documents for cluster reading. **The host path is ingress, never a second
library root.** Ingress quarantine is `~/media/inbox/`; canonical host home
is `~/media/books/<area>/` with one `.bib.md` stub per item.

Governing records: `docs/guides/ebook-manual-ingest.md` (normative),
`~/sysadmin/docs/guides/legal-book-sources.md` (source gate),
`odd/tasks/ebook-ingest.md` (feature log).

## Hard Rules

- **Source gate first.** Only origins from the legal-book-sources table enter
  the inbox. Anything else goes by purchase or library loan — never through
  this lane. Record `--source-url` and the license note in the sidecar and
  the bib stub.
- **Never download directly at the PVC.** Bytes cross host → throwaway pod
  (`kubectl cp` to staging) → **hardlink** into
  `/data/media/books/ebooks/` (same vfsmount; `EXDEV` means the mount shape
  is wrong, never fall back to copy). One volume entry per pod on the shared
  claim.
- **Verify by exact title, never by "scan OK".** Resolve the library by exact
  unique name (`ebooks`; never create it), `POST .../scan`, then poll
  `/api/v1/series?library_id=&search=` until the title matches or the
  timeout fires. Count-only growth is not success.
- **Credentials are env-only.** `KOMGA_EMAIL`/`KOMGA_PASSWORD` from OpenBao
  `secret/host/agent/komga` into the one process. Never in argv, stdout,
  stderr, plan output, JSON output or logs. Never print values; naming the
  record is allowed.
- **`file` before ingest.** Confirm a real PDF/EPUB; mixed-extension
  directories are rejected, one format per ingest.
- **Fail-closed identity.** No `Title - Author` heuristic hit and no explicit
  `--title`/`--author` means exit 2, never a guessed import.
- **Cleanup is scoped.** On success delete only this run's stage directory
  and pod. On failure keep the staged pod and say so.
