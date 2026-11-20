# ABS audio optimization standard and agentic skill
Status: Active
Lane: feat/abs-audio-standard

## Specs

**S1** — "Vamos a extender la documentación y crear el estándar e incluso la Gentic Skill para que se aplique toda esta compresión estandarizada a todos los audiolibros que descarguemos en audiobookshelf, completar toda esa documentación y demás en esta pasada."

**S2** — Behavioral contract already proven in `feat/abs-audio-onepass40`: one-pass Opus 40k mono VBR from the YouTube WebM source, backup before overwrite, guard by measured size/codec, ABS API delete → upload → scan, metadata reapplier, collection membership, and read-back of duration/size/cover/authors. Four AMA books went from 1,056 GiB to 0,336 GiB (−68,1 %).

**S3** — Existing assets: `scripts/abs-audio-optimize.py` (local conversion + optional API readback), `scripts/abs-batch-upload.py`, `scripts/abs-metadata-enrich.py`, `docs/conventions/audio-optimization.md`, `.agents/skills/spoken-library/SKILL.md`, `.agents/skills/youtube-vendor/`. The ephemeral `/tmp/abs-onepass-apply.py` orchestrator proved the end-to-end flow but is not in the repo.

**S4** — Non-negotiables: no new encoder dependency (ffmpeg/libopus), no UI clicks, `ABS_API_KEY` env-only, no overwrite without backup, no claim of success from item count alone, and no competing SSOT — the convention owns values, skills only point to it.

## Tasks

- **T1** (S1-S4): map skill-registry conventions and decide the skill shape; record the verdict in the tracker. Commit: pending.
- **T2** (S2-S4): productize the end-to-end applier into `scripts/` with offline tests (guard, empty-body tolerance, fail-closed, token secrecy). Commit: pending.
- **T3** (S1-S4): turn `docs/conventions/audio-optimization.md` into the complete standard (scope: every downloaded audiobook, decision tree, presets, one-pass rule, procedure, rollback, exceptions). Commit: pending.
- **T4** (S1-S4): create the Gentle skill with valid frontmatter, register it, and wire mandatory pointers from `spoken-library` / `youtube-vendor`. Commit: pending.
- **T5** (S1-S4): cross-links, INDEX rows and operating guide so the flow is discoverable and resumable. Commit: pending.
- **T6** (S1-S4): final checks (`unittest discover`, doc links, diff, base integrity, signatures), tracker close and PR. Commit: pending.

## Log

**L1** (user, verbatim): "Vamos a extender la documentación y crear el estándar e incluso la Gentic Skill para que se aplique toda esta compresión estandarizada a todos los audiolibros que descarguemos en audiobookshelf, completar toda esa documentación y demás en esta pasada."

**L2** (2026-11-20): lane opened from `forgejo/main` `1dd77bf30`, immediately after PR #774 merged. The proven one-pass 40k flow is the behavioral baseline; this lane makes it a repo-wide standard and an agentic skill.

**L3** (2026-11-20, T1): skill-shape verdict. A dedicated `.agents/skills/audio-optimization/SKILL.md` is justified because it has a distinct trigger (optimize/compress an audiobook before ABS) and gates a destructive live operation; preset values stay in `docs/conventions/audio-optimization.md` (SSOT) so the skill does not become a competing source. `spoken-library` gets a mandatory step and `youtube-vendor` a reference pointer. `.atl/skill-registry.md` is machine-local and gitignored, so the deliverable documents `/skill-registry:refresh` instead of versioning a registry row. No local skill validator exists; frontmatter follows the global style guide (name/description/license) and section order Activation Contract → Hard Rules → Decision Gates → Execution Steps → Output Contract → References.
