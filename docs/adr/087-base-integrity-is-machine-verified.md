# ADR-087: Base Integrity Is Machine-Verified

## Status
Accepted

- **Date:** 2026-10-19
- **Last Reviewed:** 2026-10-19 (accepted in the `refine/base-integrity-gates` worktree; the gates are wired but the `base-integrity` job has not yet run on a merged PR)
- **Deciders:** Aner
- **Technical Domain:** Repository / CI governance
- **Supersedes:** None (new decision; complements ADR-053 lifecycle and ADR-055 governance)

## Context and Problem Statement

The repository already states the rules that keep parallel branches integrable. `pr-standard.md`
(§ Anti-contamination) requires "Base = verified `main` … rebase onto current `main` before opening";
`worktree-workflow.md` (§ 5) requires basing new work off verified `main` HEAD;
`update-strategy.md` (rule 4) requires publishing rebased or merging `main` in. All three are prose.
No mechanical check enforces any of them, and the failure class repeats.

| Incident | Date | Cost |
|---|---|---|
| `feat/secrets-payload-contract` became an orphan history (root commit with no merge base against `main`); 13 PRs (64–76) were opened one commit each, every merge attempt carrying a diff of 53–127 files and −2,706…−3,130 deletions | 2026-10-19 | 13 PRs closed by hand |
| ADR number collision against the base, twice: `085-github-mirror-credential-classes` vs `085-app-template-workload-identity-standard`, and `086-secret-payload-contract` vs `086-cilium-peer-selection-platform-actors` | 2026-10-19 | invisible until after merge |
| Local `main` accumulated 11 commits upstream did not have (5 of them patch-equivalent duplicates) while missing 61 upstream commits | 2026-10-19 | manual audit plus a reset |
| Concurrent edits in the shared principal worktree made `checkout -b` land on moving HEADs; one misfire committed onto `main` (Engram obs #555, "Rebuilt orphan PRs independent after concurrency tangle") | 2026-10-14 | rebuild of 5 PRs |
| Nine worktrees drifted from `main`, two of them to 381 and 358 commits behind, one with a PR open since 2026-10-12 | 2026-10-19 | unreviewable PRs |

The root cause is one sentence: **the PR gate validates the branch in isolation and never
`base ∪ head`**.

- `scripts/check-adr.sh` check 5 (`NNN uniqueness`) scans the worktree tree only. An ADR number that
  collides with the base is invisible on the branch and breaks `main` after the merge.
- No job runs `git merge-base --is-ancestor`. An orphan history crosses the gate silently.
- Nothing measures staleness or file overlap, so a branch 358 commits behind is indistinguishable
  from a fresh one until a reviewer reads a 250-file diff.
- The lesson recorded after the 2026-10-14 incident — "ancestry lies after tangles; verify
  TREE-level diff per PR" — was written down and never mechanised.

## Decision Drivers

- **Deterministic, not judgmental.** The four invariants are computable with `git` alone: no cluster,
  no network, no reviewer taste.
- **Base-relative verdicts.** A PR must be judged against the base it is merging into, not against
  itself.
- **Doctrine already exists.** This ADR adds enforcement, not new rules; nothing here contradicts
  `pr-standard.md`, `worktree-workflow.md`, or `update-strategy.md`.
- **Signal before gate.** A new check that can redden a legitimate PR is introduced as a SIGNAL and
  promoted only with evidence, matching how `yamllint` and `kube-linter` were adopted.

## Decision

Base integrity is machine-verified by two scripts wired into the PR gate.

### 1. I1 — the branch shares history with the base (GATE)

`scripts/check-base-integrity.sh --ancestry --base <ref>` fails when HEAD and the base share no
history at all: an orphan/unrelated branch, which `git merge` itself refuses. Being merely *behind*
is not a gate failure but a reported note — forking from an older `main` is still mergeable, and
gating distance would redden every long-lived branch the moment `main` moves. Distance is I3's job.

### 2. I2 — ADR numbers are a global resource (GATE)

`scripts/check-adr.sh --base <ref>` extends check 5 from the branch tree to `base ∪ head`: it fails
when the head introduces `docs/adr/NNN-*` and the base already holds `docs/adr/NNN-*` under a
different filename. The failure message names the colliding number and tells the author to renumber.
ADR numbers are allocated from the base, not from the branch's own view of the world.

### 3. I3 — staleness plus file overlap (SIGNAL)

`scripts/check-base-integrity.sh --stale --base <ref>` reports two numbers: how many commits the head
is behind, and which files were changed on **both** sides since the merge base. Overlap is the
conflict predictor; being behind alone is not. This job never fails a PR — it prints the same
`::warning::` annotations the existing SIGNAL jobs use.

### 4. I4 — local `main` is an FF-only mirror (convention, not a gate)

`main` in a local checkout mirrors `forgejo/main` and is never a commit destination; local divergence
is repaired by aligning to the remote, not by merging branches into it. This cannot be a CI gate (it
describes local state), so it is an `AGENTS.md` boundary plus the closure checklist in
`worktree-workflow.md`.

### 5. Parents and trees, both (GATE)

`--ancestry` answers "does this branch belong to the base's history at all". `--tree-drift` answers
"what would the merge delete": it performs the merge in memory (`git merge-tree --write-tree`) and
reads the removals relative to the base, excluding files the branch deleted on purpose relative to
its own fork point. The 2026-10-14 lesson stands — ancestry alone lies after a tangle — and the
inverse error is just as real: a plain diff answering the tree question reported 150 phantom
deletions on `feat/desec-io` (388 behind), where the true merge removes none.

## Consequences

### Positive

- The orphan-history class fails at PR time with a named cause instead of reaching a reviewer.
- ADR number collisions fail on the branch, where renumbering is one commit, instead of on `main`
  after the merge.
- Staleness becomes visible with the number that matters (overlapping files), so a 358-commits-behind
  docs branch does not get treated like a conflict-prone manifest branch.
- The gate's own regression set is the real incidents, in both directions: the orphan head and the
  `085` collision branch must fail; a merged branch and a branch 388 commits behind must pass.

### Negative / Trade-offs

- Two more CI jobs on every PR; the ancestry and drift checks are pure `git`, well under the L2
  render cost.
- `--stale` will warn on almost every PR after a busy merge window. Accepted as SIGNAL noise, with
  promotion criteria recorded in the convention rather than assumed.
- The check cannot see the base at merge time; a PR that goes stale after approval still needs the
  human merge-order rule in `update-strategy.md` rule 4.
- `--tree-drift` needs `git merge-tree --write-tree` (git 2.38+) and fails closed with the manual
  command when it is unavailable instead of guessing a verdict.

## Considered Options

- **Trust the prose in `pr-standard.md`.** Rejected by the evidence table: the prose was already
  there for every incident above.
- **Forgejo-native "require branch up to date" branch protection.** Preferred if it existed as a
  merge-time gate. It is a repository setting, not reviewable in this repo, and it blocks on any
  concurrent merge instead of naming the overlap; revisit if the platform gains per-file diagnostics.
- **One script for everything.** Rejected: ADR numbering is ADR governance (`check-adr.sh` owns the
  six lifecycle checks); mixing it into a git-integrity script would duplicate the ADR parser.
- **Make `--stale` a GATE immediately.** Rejected: it would fail PRs that touched nothing the base
  changed, and the repo's own doctrine is SIGNAL-first.

## Related ADRs

- ADR-053 (lifecycle) and ADR-055 (governance) — I2 extends their numbering discipline to the base
  tree; both stay live, no supersession.

## References

- `scripts/check-base-integrity.sh`, `scripts/check-adr.sh` — the mechanical checks.
- `.forgejo/workflows/pr-gate.yaml` — `base-integrity` GATE job and `adr-lint --base`.
- `docs/conventions/pr-standard.md` (§ Anti-contamination), `docs/conventions/worktree-workflow.md`
  (§ 5 and the lifecycle checklist), `docs/conventions/update-strategy.md` (rule 4) — the doctrine
  this ADR enforces.
- `docs/guides/testing-and-validation.md` — GATE vs SIGNAL ladder.
- Engram obs #555 (2026-10-14) — "ancestry lies after tangles; verify TREE-level diff per PR".
