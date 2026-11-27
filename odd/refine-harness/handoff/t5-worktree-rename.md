# Handoff T5 — rename to `worktree-lifecycle`, workflow-first reframe

Date: 2026-11-11. Route: delegated writer (`gentle-ai-worker`), lane `L2-L3 local`.

## What landed

- `git mv .agents/skills/worktrunk-tea-flow .agents/skills/worktree-lifecycle` — git
  reports a single rename pair (R100), not an add+delete.
- 79 → 96 lines. Theory now leads: `## The lane model` (why a worktree at all: principal
  checkout stays on `main`, isolation, resumability, one writer per live cluster, a lane
  closes by merged PR) then `## Invariants`, then
  `## Bindings: which command does what` where the tools live (`wt switch --create …
  --base forgejo/main`, `wt hook pre-merge`, `gt pr create`, `gt pr merge`, `wt remove`,
  worktrunk 0.80.0 mise pin). The decision-gate table gained a `Binding` column.
- The 2026-11-02 name-debt blockquote is deleted, not replaced: the owner reverted that
  debt (S4), so the note is now false.
- Frontmatter `name: worktree-lifecycle`; `description` rewritten to trigger on the
  WORKFLOW and checked for `wt|gt|tea|worktrunk` substrings — zero hits.

## What was preserved (content audit against the old file)

8 hard rules, 10 gate rows, 9 execution steps, the output contract and 8 references are
all still present, re-expressed or moved into their binding cell. This is a reframe plus
rename, not a content cut.

## Reference count — the spec's number was wrong

S4 said "8 references". Measured: **20 hits across 10 files**, of which only three are
live — `SKILL.md:2` (the skill's own name) and `docs/til/k3d-agentic-harness-research.md:62,106`.
All the rest are historical mentions inside `odd/tasks/**` (harness-transition, tea-removal,
grafana-polish, k3d-instant-validation, k3d-agentic-testing-infrastructure, gt-migration,
feat-harness-cleanup, refine-harness). Those are append-only ODD evidence and were left
untouched on purpose: rewriting them would falsify the record of what was true then.

## Registry

`.agents/skills/catalog.yaml` + `catalog-lock.yaml` are **not** the house registry — they
are Flux `Catalog` CRs pinning the vendor-synced `gitops-*` skills, and `catalog-lock.yaml`
says `DO NOT EDIT`. The house registry is `.atl/skill-registry.md`: gitignored
(`.gitignore:108`), absent from this worktree, refreshed by the human-run
`/skill-registry:refresh`. So the resync is a **human step, still pending**, not a repo
write — see the plan's Log.

## Checks

- `rg -n 'worktrunk-tea-flow' .agents/ docs/ AGENTS.md` → zero hits (exit 1).
- `rg -n 'worktree-lifecycle' .agents/ docs/` → 3 hits (name line + the two TIL lines).
- `bash scripts/check-vocabulary.sh` → exit 0.
