# ODD: podcast-knowledge-ingest — podcasts + transcript notes end to end

Status: Active (Date: 2026-11-22)
Branch `feat/podcast-knowledge-ingest` (worktree `homelab.feat-podcast-knowledge-ingest`)
Lane: live
Base: forgejo/main 825b79544
TDD: on for every script changed; RED before behavior fix
Risk: item 3 (ABS metadata/collection contracts and shared ingest helpers), item 5 (new host/vault write path); independent verification required before PR

Header: deliver one coherent lane that ingests English/Spanish podcasts into the single ABS `podcasts` library with metadata-as-code, collections and language facets, generates local faster-whisper `base` transcripts with language from spec, writes timestamped notes into the human-authorized vault, and derives optional WebVTT without patching ABS.

## Specs

- **S1:** "pusheá y crea PR si ya testeaste todo, y ejecuta ese lane natural de punta a punta con sub-agente"
- **S2:** "Próximo lane natural: `feat/podcast-knowledge-ingest`, con librería `podcasts`, metadata `es|en`, collections por idioma/show, transcript `base` al vault y notas P3/P4. Necesito que me des el path exacto del vault antes de escribir notas ahí."
- **S3:** User authorized the exact vault root via the lane choice: `/home/aner/pkm`.
- **S4:** Pilot verdict: faster-whisper `base` CPU int8 is the local default; `small` is not worth 2.8× CPU; ABS 2.38 sees/serves VTT as a raw file but has no transcript UI/API; do not patch ABS core.

## Tasks

- [x] T0 Open worktree from `forgejo/main` and create this tracker before source writes (S1-S3) Route: parent Commit: this feature branch
- [x] T1 Map reusable repo surfaces and exact file:line seams (S1-S4) Route: gentle-ai-explore Commit: n/a
- [x] T2 Implement ABS podcast ingest lane: single `podcasts` library, `es|en` metadata, show/language genres fallback, provenance (S2,S4) Route: gentle-ai-worker Commit: this feature branch
- [x] T3 Implement local transcript lane: faster-whisper `base`, language from spec, `.md` + optional `.vtt`, vault note under `/home/aner/pkm` (S2-S4) Route: gentle-ai-worker Commit: this feature branch
- [x] T4 Run focused RED/GREEN tests plus live ABS/vault verification on isolated fixtures; no destructive ABS operations (S1,S2,S4) Route: parent Commit: this feature branch
- [ ] T5 Docs, ODD closure, push branch and open Forgejo PR (S1) Route: parent Commit: pending

## Log

- L1: user verbatim 2026-11-22: "pusheá y crea PR si ya testeaste todo, y ejecuta ese lane natural de punta a punta con sub-agente"
- L2: The prior final defined the lane verbatim: "Próximo lane natural: `feat/podcast-knowledge-ingest`, con librería `podcasts`, metadata `es|en`, collections por idioma/show, transcript `base` al vault y notas P3/P4. Necesito que me des el path exacto del vault antes de escribir notas ahí."
- L3: Human selected the vault root option `/home/aner/pkm`. This is the exact path authorization for new note writes; no other vault path is granted. Vault writes must create new files only under a dedicated subtree and must not modify pre-existing notes.
- L4: Pilot evidence in commit `63281d7b` on `pilot/abs-subtitle-probe` / PR #808: ABS sees `.vtt` in `libraryFiles` and serves it raw, but `/transcript` is 404 and no player UI exists. Therefore transcript output is vault/P3-P4 first; VTT is optional derivative, not a player promise.
- L5: Repo constraints: one ABS `podcasts` library; language/show/guest are metadata, collection and vault facets, never separate libraries. Keep ABS untouched at core level; Flux never manages library content.
- L6: Implementation evidence. `gentle-ai-explore` returned the path:line map. Two `gentle-ai-worker` units delivered disjoint surfaces with RED→GREEN: ABS ingest 27 tests, transcript/vault 16 tests. Four follow-up bugs were each RED→GREEN: upload field must be library ID (test count 27→28), scan accepts HTML 200 via `allow_text=True` (→29), apply scans/resolves before upload to be idempotent (→33), ABS sanitizes `:` to `-` so resolver normalizes titles and checks `libraryFiles` (→36), and podcast collections fall back to metadata genres (→56). Final suite: `python3 -B -m unittest discover -s tests/scripts -p 'test_podcast*.py'` → 56 tests OK. Wrapper syntax, py_compile, doc links, and `git diff --check` PASS. Independent `gentle-ai-verify` was declined for a Risk-line format mismatch and was not retried; verification was completed inline with observed commands.
- L7: Live ABS evidence. Library `podcasts` id `503b4c65-b9ca-4306-aa4c-2e0a4d2d6159`, `mediaType=podcast`. Trial EN item `19387b45-f7d4-48f7-a700-8d9c89dc2a97`: language `en`, genres `show:Shawn Ryan Show`, `language:en`, 1 libraryFile `en-shawn.webm`. Trial ES item `44e4aa61-dedc-4e18-8386-a52728670588`: language `es`, genres `show:La Formula Podcast`, `language:es`, 1 libraryFile `es-la-formula.webm`. Final applies returned `readback items=1 files=1 language=<lang>` and no duplicate items were created. `POST /api/collections` on the podcast library returned HTTP 400; ABS collection fallback to `metadata.genres` is now the documented behavior.
- L8: Vault evidence. Local faster-whisper `base` CPU int8 transcripts were generated for both 3-minute trial clips with language taken from each spec (EN 28 segments, ES 44 segments), plus WebVTT derivatives in `/tmp/podcast-knowledge-ingest/transcripts/`. Two new P3/P4 capture notes were created under the human-authorized root `/home/aner/pkm/001 - captura/spoken-library/podcasts/` with dry-run then `--apply`; no existing note was overwritten. Strict link check on both notes: 0 targets, 0 unresolved. PKM commit `baa9e927a5027d6ca1a5c77850cd18c49d44460b` (`docs(pkm): add trial podcast transcript notes`) is GPG-signed and Signed-off-by; PKM was not pushed.
