# ABS audio optimization standard and agentic skill
Status: Closed
Lane: feat/abs-audio-standard

## Specs

**S1** — "Vamos a extender la documentación y crear el estándar e incluso la Gentic Skill para que se aplique toda esta compresión estandarizada a todos los audiolibros que descarguemos en audiobookshelf, completar toda esa documentación y demás en esta pasada."

**S2** — Behavioral contract already proven in `feat/abs-audio-onepass40`: one-pass Opus 40k mono VBR from the YouTube WebM source, backup before overwrite, guard by measured size/codec, ABS API delete → upload → scan, metadata reapplier, collection membership, and read-back of duration/size/cover/authors. Four AMA books went from 1,056 GiB to 0,336 GiB (−68,1 %).

**S3** — Existing assets: `scripts/abs-audio-optimize.py` (local conversion + optional API readback), `scripts/abs-batch-upload.py`, `scripts/abs-metadata-enrich.py`, `docs/conventions/audio-optimization.md`, `.agents/skills/spoken-library/SKILL.md`, `.agents/skills/youtube-vendor/`. The ephemeral `/tmp/abs-onepass-apply.py` orchestrator proved the end-to-end flow but is not in the repo.

**S4** — Non-negotiables: no new encoder dependency (ffmpeg/libopus), no UI clicks, `ABS_API_KEY` env-only, no overwrite without backup, no claim of success from item count alone, and no competing SSOT — the convention owns values, skills only point to it.

## Tasks

- **T1** (S1-S4): map skill-registry conventions and decide the skill shape; record the verdict in the tracker. Commit: `0306bf082`.
- **T2** (S2-S4): productize the end-to-end applier into `scripts/` with offline tests (guard, empty-body tolerance, fail-closed, token secrecy). Commit: `c4ed86a35`.
- **T3** (S1-S4): turn `docs/conventions/audio-optimization.md` into the complete standard (scope: every downloaded audiobook, decision tree, presets, one-pass rule, procedure, rollback, exceptions). Commit: `8f80a832e`.
- **T4** (S1-S4): create the Gentle skill with valid frontmatter, register it, and wire mandatory pointers from `spoken-library` / `youtube-vendor`. Commit: `8f80a832e`.
- **T5** (S1-S4): cross-links, INDEX rows and operating guide so the flow is discoverable and resumable. Commit: `8f80a832e`.
- **T6** (S1-S4): final checks (`unittest discover`, doc links, diff, base integrity, signatures), tracker close and PR. Commit: `e329eaf3e`.

## Log

**L1** (user, verbatim): "Vamos a extender la documentación y crear el estándar e incluso la Gentic Skill para que se aplique toda esta compresión estandarizada a todos los audiolibros que descarguemos en audiobookshelf, completar toda esa documentación y demás en esta pasada."

**L2** (2026-11-20): lane opened from `forgejo/main` `1dd77bf30`, immediately after PR #774 merged. The proven one-pass 40k flow is the behavioral baseline; this lane makes it a repo-wide standard and an agentic skill.

**L3** (2026-11-20, T1): skill-shape verdict. A dedicated `.agents/skills/audio-optimization/SKILL.md` is justified because it has a distinct trigger (optimize/compress an audiobook before ABS) and gates a destructive live operation; preset values stay in `docs/conventions/audio-optimization.md` (SSOT) so the skill does not become a competing source. `spoken-library` gets a mandatory step and `youtube-vendor` a reference pointer. the machine-local skill registry under `.atl/` is gitignored, so the deliverable documents `/skill-registry:refresh` instead of versioning a registry row. No local skill validator exists; frontmatter follows the global style guide (name/description/license) and section order Activation Contract → Hard Rules → Decision Gates → Execution Steps → Output Contract → References.

**L4** (2026-11-20, T2-T5): two independent writers delivered the tool and the documentation package. `scripts/abs-audio-apply.py` productizes the proven end-to-end flow with a guarded pre-delete API backup (sha256 manifest), env-only credential, exact-title/item guards, empty-body tolerance for DELETE/scan, upload + scan + read-back, spec provenance update, two-pass metadata applier gate (`0 updated` required) and collection repair. `tests/scripts/test_abs_audio_apply.py` adds 10 offline tests (RED: 10 missing-module errors; GREEN: 10 OK); full suite 373 tests OK. `docs/conventions/audio-optimization.md` is now the SSOT standard for every ABS audiobook (scope, decision tree, evidence, procedure, rollback, failure modes, prohibitions). New `.agents/skills/audio-optimization/SKILL.md` has valid 3-field frontmatter, required section order and 443 heuristic tokens in the body; `spoken-library` makes optimization mandatory before item creation/scan and `youtube-vendor` points to it for audio-only ABS outputs. `docs/guides/spoken-library-audio-optimization.md` carries one-book and batch commands, preflight, API read-back, rollback, FAQ and registry-refresh note; it and the convention are indexed in `docs/guides/README.md`. `scripts/check-doc-links.sh --list` on the six changed docs → 0 findings; `git diff --check` clean. `/skill-registry:refresh` remains a machine-local human step because the registry lives under gitignored `.atl/`.

**L5** (2026-11-20, T6): final checks — `python3 -m unittest discover -s tests/scripts` → 374 tests OK; `git diff --check` clean; `scripts/check-doc-links.sh --list` on the six changed docs → 0 findings; `scripts/check-base-integrity.sh --base forgejo/main --all` → PASS, 0 behind and 0 tree drift; all commits verify `G` with matching `Signed-off-by`. A real dry-run of `scripts/abs-audio-apply.py --item '<hua-hu-ching spec>=<local opus>' --dry-run` resolved the live item by API, printed the plan and created no backup, proving the CLI is wired to the real API without mutating anything. No live replacement was performed in this lane; the standard and skill only make the proven one-pass flow repeatable.

**L6** (2026-11-20, fresh review fix): `gentle-ai-verify` returned **NO-GO** for one fail-open blocker: the applier's idempotence gate used `"0 updated" not in last`, which accepts `apply: 10 updated / 0 unchanged`. Added a regression test with that exact second-pass line (RED: exit 0), then replaced the substring check with a numeric regex requiring exactly zero updates (GREEN). Focused applier suite → 11 tests OK; full suite → 374 tests OK; `git diff --check` clean. Reviewer advisories also fixed: the convention References now list `tests/scripts/test_abs_audio_apply.py`, and the tracker no longer hardcodes a commit count that changes with each evidence commit. The reviewer's 373-test run hit a workstation prerequisite gap (`sops/age` key needed by an unchanged mise-wrapper test); the lane-local run is 374 OK.
