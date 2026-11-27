# T3 + T4 + T6 handoff — gate drill and final verdict

Tasks: T3/S4, T4/S5, T6/S7. Routes: inline.

## G2 / G3 evidence

Plain files at `app-data/documents/org_<id>/originals/doc_<id>.<ext>` (53-byte `.txt`, 18838-byte PNG), API download SHA256 equal to the original (`b7acf16913f8fc473f3b786efdf7b0b5653bc838bbe36936c56365b19616b76d`), `sqlite3 .dump` 38520 bytes, `documents` rows 4. Whole `app-data` copied to `/tmp/papra-g3-restored`; fresh container on `:1222` with the same `AUTH_SECRET` ready in 6 s, search count 1, hash match yes, rows 4. Verdict: G2 PASS with the two-artifact caveat; G3 PASS locally, S3/RustFS target still OPEN.

## G4 evidence

sign-in 200 (initial signup 422 only because the smoke user already existed), API key create 200, organization create 200, upload 200, list/search 200, download 200 with matching hash. REST, API keys, CLI and webhooks are documented in the primary docs; CLI itself was not installed in this smoke and MCP was not verified. Verdict: PASS for the REST agent workflow.

## G1 OCR completion

Single-page PNG with unique token `ZAFIRO2026` became searchable in 2129 ms with baseline 0. A 5-page image-only PDF (no text layer, `qpdf --check` clean) became searchable in 8238 ms with baseline 1. Combined with the 340.2 MiB RSS / ~0 CPU footprint, G1 is PASS.

## Final decision recorded in T6

Spanish §10 of `docs/research/document-management-alternatives.md` now carries the gate table and **NO integrar Papra hoy**. Gates pass technically, but no ADR-128 phase-2 trigger holds (~12 docs/year, no habitual phone intake, no weekly search, no shared vault). Reopening requires a promotion slice with pinned digest, S3 storage on `athanor-backups/documents/`, joint DB/files/KEK backup and a RustFS restore drill. ADR-128 remains Proposed on `forgejo/main`; ADR-144 supersedes ADR-143 only.
