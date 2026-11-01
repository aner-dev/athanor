# ODD: homelab-vocabulary skill (project-scoped canonical vocabulary)

- **Branch:** `feat/homelab-vocabulary` — **Base:** `forgejo/main @ b3970942` (rebased 2026-10-31; via `c3a702f6`, fork `359addb3`; ancestry + tree-drift PASS, 0 behind)
- **Worktree:** `~/workspaces/homelab.feat-homelab-vocabulary` (created via `wt switch -c feat/homelab-vocabulary --base forgejo/main`)
- **Route:** delegated direct (full coordinator + parallel scouts — 3 areas: `docs/conventions/`, `.agents/skills/`, `scripts/`). **Delegation mandate:** coordinator synthesizes, scouts explore; coordinator writes ZERO edits before parallel scouts return `file:line` evidence. Orientation/recall stays direct; implementation tasks go through scouts first.
- **TDD:** disabled for vocabulary authoring (source: no runnable deterministic unit tests for glossary prose; runner: n/a). Ordinary functional checks apply: `rg` alias sweep + `scripts/check-vocabulary.sh` run + `scripts/check-base-integrity.sh --base forgejo/main --all` before push.
- **Delivery:** `ask-on-risk` (default). Forecast: ~3 files, <400 authored lines → single PR expected, no chain.

## Objective

Ship a project-scoped vocabulary skill that fixes canonical homelab terms once (vocabulary-as-infrastructure), so agents and the dev team stop drifting on overloaded words. Seed with `image-pipeline`.

## Problem

Agents coin synonyms per session (`pipeline` / `container-pipeline` / `image-build` for one concept; `forgejo.athanor.local` vs `registry.athanor.local` precedent). Review misses them; debt compounds until a file reads foreign. No homelab SSOT records which word stays and which is forbidden.

## Why (path C — custom, decided 2026-10-31)

Research compared 4 references (evidence in parent session): Pocock `GLOSSARY.md` (MD contract format: `Avoid` + Relationships + Flagged ambiguities) + jscraik `ubiquitous-language` (extract→resolve→write + corrective-feedback pattern sweep with enforcement handoff) + ubilang governance (proposed/confirmed/rejected, human decides, rejected stays on record) + gentle-ai internal glossary (reference: embedded terms work, not a creation template). Adopt-none (no candidate is homelab-scoped + checkable); single-fork misses one of format/workflow/governance. Combination delivers project-scoped + enforceable + agent-consumable with zero new toolchain.

## Scope (authorized)

1. `.agents/skills/homelab-vocabulary/SKILL.md` (procedure; terms live in glossary, never duplicated).
2. `docs/conventions/ubiquitous-language.md` (glossary SSOT; Pocock entry schema + `image-pipeline` seed).
3. `scripts/check-vocabulary.sh` (SIGNAL-first alias sweep; promotable to GATE with its own change).
4. One-line `AGENTS.md` pointer + registry refresh (no term duplication — `llm-usage-tracking.md` rot lesson).
5. `odd/tasks/homelab-vocabulary.md` (this file) as feature-branch commit #1.

Out of scope: renaming existing code/docs beyond the sweep dispositions; SKOS/YAML toolchain; second registry home; pushing/merging (user decisions).

## Constraints

- Principal worktree stays on `main`; all work in the feature worktree. No `wt merge`/`wt remove`, no branch ops in principal.
- `forgejo` is canonical remote; push + `gt` PRs against `forgejo` only. Before any rebase/merge/force-push: declare private/shared with `git rev-parse @{u}` evidence (rule: `docs/conventions/update-strategy.md` §4).
- Slug `feat/homelab-vocabulary` validated against `docs/conventions/branch-worktree-naming.md` (feat/ + 19-char slug, no consecutive hyphens).
- Glossary entries: homelab-context terms only; 1–2 sentence definitions; every disputed term lists `Avoid` aliases; overloads get Flagged-ambiguity resolutions; rejected terms keep reason + date.
- `image-pipeline` seed verbatim: build (buildah via `podman build`) → tag → push to Forgejo Container Registry, produces OCI artifacts; forbidden: "container-pipeline", "image-build", "pipeline" (unqualified); relations `image-pipeline` → `oci-artifacts` → `forgejo-registry`, distinct from `ci-pipeline` and `flux-reconciliation`; "pipeline" alone always qualified.

## Tasks

- [x] **T1 (S1,S5)** — Scouts: map vocabulary-relevant surfaces. Route: delegated (mapping trigger: 4+ files). Areas: `docs/conventions/container-build-standard.md`, `docs/conventions/oci-artifact-standard.md`, `.agents/skills/forgejo-registry/SKILL.md`, `docs/conventions/ci-workflow-standard.md`, existing `pipeline`/`image-build` usages via `rg`. Return `file:line` evidence only. Commit: — (evidence handoff).
- [x] **T2 (S1,S2,S5)** — Author `.agents/skills/homelab-vocabulary/SKILL.md` from approved skeleton (frontmatter, intent, schema, workflow subset, enforcement). Route: delegated writer (bounded surface: `.agents/skills/homelab-vocabulary/**`). Commit: `9c9cabc5` `feat(vocabulary): add homelab-vocabulary skill`.
- [x] **T3 (S3,S5)** — Author `docs/conventions/ubiquitous-language.md` with `image-pipeline` seed + relations + flagged ambiguity. Route: delegated writer (surface: `docs/conventions/ubiquitous-language.md`). Commit: `4ad04ceb` `feat(vocabulary): seed ubiquitous-language glossary with image-pipeline`.
- [x] **T4 (S4,S5)** — Author `scripts/check-vocabulary.sh` (scoped `rg` sweep, baseline-aware exit codes, zero-NEW-failures doctrine). Route: inline or delegated (surface: `scripts/check-vocabulary.sh`). Checks: run sweep on self (must be clean), prove it flags a planted alias, remove plant. Commit: `15202d03` `feat(vocabulary): add vocabulary alias sweep script`.
- [x] **T5 (S4)** — Wire loading: `AGENTS.md` one-line pointer + `/skill-registry:refresh` + run `scripts/check-base-integrity.sh --base forgejo/main --all`. Route: inline (mechanical). Commit: `128b03d4` `docs(vocabulary): point AGENTS.md at homelab vocabulary`.

## Specs (verbatim user strings)

- **S1** — "single source of truth for project-specific terminology — a local, versioned reference that fixes canonical terms for agents and the dev team".
- **S2** — "project-scoped (not a general glossary), enforceable (aliases forbidden, ambiguities resolved), and consumable by agents (readable at task start, referencable in prompts)".
- **S3** — `image-pipeline`: "build (buildah/podman) → tagging → push to Forgejo Container Registry; produces OCI artifacts" / forbidden "container-pipeline", "image-build", "pipeline" (unqualified) / relations "`image-pipeline` → `oci-artifacts` → `forgejo-registry`; distinct from `ci-pipeline` (tests/validation) and `flux-reconciliation` (GitOps deploy)" / "pipeline alone is ambiguous; always qualify".
- **S4** — "Where it lives in the repo and how agents load it at task start (skill registry, `.atl/skill-registry.md`, or `AGENTS.md` pointer)".
- **S5** — "Comparison table of the 4 references (structure, enforcement, fit for homelab). Recommended path (A/B/C) in 3 lines. Draft SKILL.md skeleton."

## Acceptance criteria

- [x] Skill fires on vocabulary triggers; glossary is the only term SSOT (no duplication in SKILL.md or AGENTS.md).
- [x] `image-pipeline` entry matches S3 verbatim (definition, 3 forbidden aliases, 4 relations, ambiguity resolution).
- [x] Sweep script runs green on the repo and red on a planted alias (proven, plant removed).
- [x] `scripts/check-base-integrity.sh --base forgejo/main --all` green before push; PR against `forgejo` with `type:feature`.

## Log

- **L1 (2026-10-31, user, verbatim):** "# Task: Research & plan a project-scoped vocabulary skill for the homelab repo ..." (full brief in parent session; seed S3 + deliverables S5 as above).
- **L2 (2026-10-31, user, verbatim):** "ok, algo mas para decidir y/o investigar? O con un analisis final ya tenes la informacion suficiente para crear el worktree y commitear el ODD asi yo ejecuto en sesion fresca? estas autorizado"
- **L3 (2026-10-31, orchestrator):** Final analysis — no open product decisions; research complete (4 refs compared, path C chosen, skeleton drafted). Slug + base validated, worktree created, this doc is commit #1. Ready for fresh-session execution starting at T1.
- **L4 (2026-10-31, review session):** Fresh-session PR-readiness review — verdict ready-con-notas; all 4 acceptance boxes ticked. Evidence: `./scripts/check-vocabulary.sh` → `0 forbidden-alias hit(s), 0 NEW, clean exit 0`; pattern RED-proofed against isolated fixtures (`container-pipeline`, `image-build` both match); independent `rg` → zero hits outside `scripts/check-vocabulary.sh` + glossary (self-exclusions justified: SSOT must name aliases to forbid them). Base moved `359addb3 → c3a702f6` during review → rebased clean (6/6, AGENTS.md hunks disjoint as predicted); SHAs above refreshed post-rebase; base-integrity re-run green before push. Base moved again (`c3a702f6 → b3970942`, PR #237 cilium README, zero file overlap with this branch) → second clean rebase 6/6; SHAs refreshed again; force-push with lease to own private branch.
- **L5 (2026-10-31, CI fix):** CI failed the new script (`FAIL: scripts/check-vocabulary.sh invokes 'rg'`, test-gates-image-tools assertion 1 — rg is dev-only, absent from the CI image; SIGNAL status does not exempt `scripts/check-*.sh`). Ported FAIL scan + INFO census to `grep -rnI -E -i` (`-i` preserves old rg `-S` smart-case: uppercase aliases count). Differential proof on current repo: byte-identical outputs green (exit 0) and red on planted `container-pipeline`/`IMAGE-BUILD`/`image_pipeline` (exit 1, plant removed). Deltas vs rg documented in-script: `--exclude-dir=charts` (root .ignore) + census `--exclude='*tfplan*'` (tracked-but-gitignored til file, INFO-only; FAIL scan deliberately has no such exclusion). Guard re-run: 6/6 PASS.
