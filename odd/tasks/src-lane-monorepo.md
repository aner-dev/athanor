# ODD: Monorepo `src/` Lane + ADR-074

## Objective

Give first-party software-engineering projects a governed home (`src/<app>/`)
in the homelab monorepo, record the decision as ADR-074, and chunk the draft
rationale (`docs/guides/src-lane-monorepo-draft.md`) into its final places.
Pilot app: `voice-notes` (FastAPI + embedded faster-whisper) — scaffolded
only after the lane exists.

## Why

Single-dev homelab is crossing from operators-only (third-party charts) to
dev-team-of-one. Flux documents the `src` + `deploy` same-repo pattern; the
repo's `no application code` rule needs an exception lane, not a deletion.

## Scope (authorized)

- ADR-074 (Proposed): src/ lane + recorded secondary decisions (keep 5
  layers, ArtifactGenerator phase 2, OCI-for-images-only).
- `src/AGENTS.md` lane rules + AGENTS.md root line rewrite.
- INDEX.md row for 074.
- Chunk/retire the draft guide (keep as history or fold in).

## Non-goals

- No Flux topology changes (5 layers stay; separate future ADR if ever).
- No ArtifactGenerator rollout now (phase 2, needs layer-05 green + trigger).
- No voice-notes implementation (pilot track, after lane).
- No fix for pre-existing 072/073 number collisions (recorded as debt in ADR).

## Checklist

- [ ] ADR-074 written + INDEX row (this track, docs only)
- [ ] `src/AGENTS.md` lane rules
- [ ] Root AGENTS.md line rewrite (`no application code` → lane exception)
- [ ] Draft guide chunked/retired
- [ ] Pilot: `src/voice-notes/` scaffold (separate track)

## Authorized scope / evidence

- Commit per work unit, conventional messages, no push without explicit auth.
- Verification: L1-L4 (`validate-kustomize.sh` etc.) must stay green; new dirs
  must not be referenced by any Flux Kustomization (`rg "src/" apps clusters
  infrastructure` empty).
