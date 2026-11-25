# ebook-ingest — manual host-to-PVC ingest for Komga ebooks

Operator-approved build: mirror of the audiobook manual-ingest lane for
PDF/EPUB documents into the Komga `ebooks` library. Single writer,
hardlink publish, verify-by-title, dry-run default.

## Specs

- S1 (destination): "¿A qué librería van tus PDFs/ebooks del host?" →
  "Solo Komga ebooks". Library exact name `ebooks`, root
  `/data/media/books/ebooks` (subPath `media/books/ebooks` of the
  `qbittorrent-data` claim, Komga mounts it read-only).
- S2 (host standard): ingest follows the sysadmin SSOT, not a new
  invention — quarantine `~/media/inbox/` (union view; backing
  `~/sysadmin/media/`), canonical home `~/media/books/<area>/` + stub
  `.bib.md` with source URL + license
  (`~/sysadmin/docs/guides/legal-book-sources.md`,
  `~/sysadmin/media/AGENTS.md` §Semantic SSOT).
- S3 (skill): "necesito una agentic skill y agentic integration para que
  la gente lea cierto path en el host y haga las operaciones necesarias
  para integrar esa data dentro del PVC del workload" → new skill
  `.agents/skills/ebook-ingest/` + `mise run ebook:ingest` automation
  form (`--yes --json`) for agents, interactive picker for humans.
- S4 (no direct download): "No puedo descargar directamente desde internet
  al PVC, cierto." → correct; bytes cross via host staging +
  `kubectl cp` into a throwaway pod + hardlink into the library (same
  vfsmount, else EXDEV). Mirrors
  `docs/guides/audiobook-manual-ingest.md` §5.
- S5 (source gate): "si no está acá, va por compra o biblioteca, no por
  inbox" (legal-book-sources) → the guide mandates the source table; the
  task records `--source-url` + license note in the sidecar and bib stub.
  `file` confirms PDF/EPUB before ingest.
- S6 (real-file test pending): "cuando me diga se lo hago y testeamos con
  los actual files" → live test with operator files is post-merge,
  out of scope here; this lane ships offline-tested only.
- S7 (UX parity): same contract as `audiobook:ingest` — picker +
  prompts + confirm (`w`/`i`/`q`), `--dry-run` default diagnostic,
  exit 0/1/2, token never in argv/logs.

## Tasks

- T1 (S1, S4, S7): `scripts/ebook-manual-ingest.py` + `mise/tasks/ebook/ingest`
  wrapper (stdlib only; Komga scan + verify-by-title; sidecar
  `.ebook-ingest.json` + `.bib.md` stub).
- T2 (S5, S7): offline tests `tests/scripts/test-ebook-manual-ingest.py`
  (derive/record/prompts/CLI with fake runner + fake Komga) +
  `tests/scripts/test-ebook-ingest-surface.sh` (no secret/credential/host
  literals). Target: all green, mirroring the audiobook suite shape.
- T3 (S2, S3, S5): `.agents/skills/ebook-ingest/SKILL.md` (thin, house
  frontmatter) + `docs/guides/ebook-manual-ingest.md` (normative).
- T4: gates (`check-doc-links` NEW 0, `check-workload-plan` untouched),
  work-unit commits on this branch, push, PR.

## Log

- L1 (2026-11-25): user: "ok perfecto, si, ejecuta todo de ese siguiente
  paso natural" — build the ebook ingest skill lane (Komga ebooks
  destination decided; host standard per sysadmin SSOT analysis).
