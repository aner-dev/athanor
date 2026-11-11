# Handoff T6 — lanes convention, per-lane gates, skill alignment

Date: 2026-11-11. Route: delegated writer (`gentle-ai-worker`), lane `L2-L3 local`.

## What landed

- New `docs/conventions/implementation-lanes.md` (100 lines): the single "which ceremony
  for which diff" document. Five values only — `L2-L3 local`, `instant`, `disposable-full`,
  `live`, `none` — each with blast radius, executor and proof obligation; the real
  `pr-gate.yaml` job census (8 GATE, 5 SIGNAL, `on: pull_request` for all paths, deliberately
  not path-scoped); the per-lane gate matrix; pointer-only links to ADR-115 (authorization)
  and ADR-112 (host plane).
- `docs/conventions/odd-plan-standard.md`: one row in "Where the repo-wide standards live"
  plus one pointer sentence in the `Lane:` contract. No taxonomy duplication.
- `AGENTS.md`: the existing lane clause in §Operating Boundaries now names the new doc.
- `.agents/skills/headscale-operator/SKILL.md` and `.agents/skills/bao-operator/SKILL.md`:
  one citation each naming ADR-115 as the authority for their existing read-only vs
  mutating split, plus "per operation, never standing". Both command lists are byte-identical
  in the diff — insertions only.

## The correction this task encodes (S5, measured)

S5 said the docs-only refinement "salta k3d/hooks/integrity". Evidence, measured:

- `scripts/validate-changed.sh:43-46` already exits 0 for a branch with no manifest scope.
  That is a gate proving itself inapplicable, not a gate skipped — the scorer stays honest.
- This repo has no git hooks (`core.hooksPath` unset, no `.githooks/`, no pre-commit config).
- `scripts/check-base-integrity.sh` is **branch-level** (`--ancestry` + `--tree-drift` are
  GATEs, `--stale` is a SIGNAL, ADR-087). A docs branch can still diverge from
  `forgejo/main` or drop files the base has, which is exactly what it catches. It is not
  skippable by lane.

So the implemented rule is: `L2-L3 local` skips the cluster-shaped proof (k3d lifecycle,
render/schema, CNP validation) because it cannot prove anything about a docs diff, and never
skips base-integrity, branch naming, vocabulary or ADR lint. The doc states plainly that no
gate is invented, weakened, or downgraded to make a small diff pass.

## Checks

- `bash scripts/check-vocabulary.sh` → exit 0.
- `bash scripts/check-adr.sh` → PASS (6/6), proving the ADR set still holds.
- `grep -rn 'Lane: .*docs-only'` over the five surfaces → 0 hits, so no illegal lane value
  exists or was introduced.
- `git diff --stat` over the four edited files → 14 insertions, 3 deletions, plus the new
  untracked doc.
