# Handoff T1 — feature doc as commit #1

Date: 2026-11-11. Branch `refine/harness`, base `forgejo/main` `30fb8645`.

Written before any source write, per the ODD tracking rule: two- or three-line header,
`## Specs` with S1–S5 quoting the owner's strings, `## Tasks` with T1–T7, `## Log` last.

Commit: `317f7984 docs(odd): refine/harness feature doc as commit #1` (GPG-signed,
`Signed-off-by`). Worktree `~/workspaces/homelab.refine-harness`, created by the owner's
authorization (L8 verdict: the earlier block was agent caution, not a harness gate).

Defect carried into that commit, found and fixed in T6/this round: the header said
`Lane: docs-only`, which `scripts/check-odd-plan.sh:154-166` rejects — the closed
vocabulary is `L2-L3 local|instant|disposable-full|live|none`. Corrected to
`Lane: L2-L3 local` with the reasoning inline.
