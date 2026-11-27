# Worktree Workflow (mental model)

How to think and work inside a worktree in this repo. Tool config lives in
`worktrunk-standard.md`; naming in `branch-worktree-naming.md`; PR closure in
`pr-standard.md`. This is the human/agent operating model on top of those.

## 1. You don't run code — you prove manifests in layers

There is no debugger and no localhost here. "Does it work" splits in two:

- **Validation** (no cluster): is the manifest correct? L1 syntax → L2 render
  (`kustomize build`) → L3 schema (`kubeconform`) → policy signal.
- **Testing** (live cluster): does it behave? Smoke tests in `tests/`, post-merge.
  Kubernetes pre-merge validation uses the disposable K3D loop
  (`.agents/skills/k3d-local-dev/SKILL.md`): create cluster → bootstrap Flux
  from the test branch → validate CNPs/connectivity → SOPS decrypt → destroy.
  Never run a cluster lifecycle outside this loop without human authorization.

Each layer answers ONE question; a red lower layer skips the upper ones (see
`testing-and-validation.md`). Stop asking "does it run" — ask "which layer
proves this". Run `wt hook pre-merge` locally before opening the PR; CI
re-runs the same scripts as GATE.

`pre-merge` is a project hook and needs a one-time approval per command
(`❯` in `wt hook show`); the human grants it, never an agent. `wt hook
pre-merge --dry-run` previews the commands without running or approving them.
These hooks were absent from 2026-10-02 to 2026-10-20 while this file and
`worktrunk-standard.md` asserted they ran — check `wt hook show`, not the doc.

## 2. Think in work units, not files

One branch = one deliverable behavior with its tests and docs traveling in the
same commits (`work-unit-commits`). Never split by file type (manifests here,
tests there). If the branch mixes two ideas, the unit is wrongly defined — the
~400-line budget is a symptom of that, never a target to code-golf toward.

## 3. Scoped-gate, not perfectionism

The trunk is sometimes red. The merge question is never "is everything green"
but "did I add ZERO new failures vs baseline". This frees you from fixing the
world in every PR and forbids dirtying it. Paste observed L2+L3 evidence in the
PR body; never invent a green.

## 4. Review as a stranger

The author's brain cannot see its own bugs — that is why fresh-review in a NEW
session (never the implementation session) is a gate, not advice. Checklist:
diff read fresh, scope matches the linked task, no secret values (names only).
If you cannot explain the diff in three bullets, it is not ready.

## 5. You are the orchestrator, not the operator

With parallel agents, your job is visible state, not speed:

- Principal worktree stays on `main`; feature work lives in secondaries.
- Never check out another branch inside the worktree you were given.
- One marker/owner per branch (`wt config state marker set`, `vars`) so
  `wt list` shows who runs where. Two orchestrators on overlapping paths is a
  coordination failure, not parallelism.
- Base new work off verified `main` HEAD; stacked branches declare `--base=@`
  and merge parent-first. Verify, do not assume: `scripts/check-base-integrity.sh
  --base forgejo/main --all` reports ancestry, tree drift, staleness and file
  overlap (ADR-087). Local `main` is a read-only mirror of `forgejo/main` —
  never commit to it, never merge a branch into it locally.

## 6. You close TWO lifecycles, and they end at different moments

This is the phase nobody wrote down, and the reason branches, worktrees and
trackers accumulate. Every feature runs two lifecycles at once:

| Lifecycle | Runs through | Ends when |
|---|---|---|
| **Code** | branch → worktree → work-unit commits → gt PR → merge | `wt remove` retires the worktree |
| **Knowledge** | ODD plan → execution → review → fix round → close | the tracker reaches a terminal state, the outcome is in Engram, and follow-ups are routed |

They usually track 1:1, which is exactly why it is tempting to treat "PR
merged" as "done". It is not. Merging closes the code lifecycle. The knowledge
lifecycle is still open, and closing it is the part that compounds.

The order is not a preference, it is a dependency:

1. **The tracker's terminal state must be committed BEFORE the PR.** `wt remove`
   deletes the branch, so after merge `main`'s copy is frozen. A tracker merged
   mid-flight stays looking unfinished forever, and there is no branch left to
   fix it on. **When auto-merge is armed the deadline is green, not merge**: the
   PR lands itself the moment the checks pass and the branch is deleted, so a
   post-green push recreates the deleted ref and moves the merged PR's head
   (measured 2026-10-31). Auto-merge is armed per PR by the operator, so a green
   PR that was never armed stays open — check the PR, do not infer the merge.
   Commit the terminal state before opening the PR; anything discovered later
   goes in a follow-up PR.
2. **Close the knowledge lifecycle BEFORE retiring the worktree.** The tracker,
   the evidence and the working state live in the worktree. `wt remove` first,
   and the raw material for the close-out is gone.
3. **Sync local `main` before starting the next feature**, so "verified main"
   has one unambiguous meaning. Fast-forward only: the git-hardening rule is
   that `refs/heads/main` may only move to a commit reachable from
   `forgejo/main`, which is exactly what `merge --ff-only` guarantees and what
   a local commit on `main` violates.

Follow-ups are part of the close, not an afterthought: a plan's unauthorised
follow-ups either become draft tasks (`odd/tasks/`, landed via a `docs/`
batch PR) or they are dropped with a reason. Leaving them in a merged tracker
means nobody will ever read them.

### Post-merge verification is a third moment, not a fix round

Some changes can only be proven at the merge revision — Flux-reconciled state,
Gateway listeners, anything the cluster materialises from `main` and never from
a branch. For those, "merged" is not "verified". The review verdict (`FIX ROUND:
YES|NO`, checklist step 6) does not cover it either: a NO means the diff needs
no more commits, not that the behavior is proven live.

The slot is a `## Post-merge (pending — PR #N)` section in the tracker, written
before merge, holding copy-pasteable commands (reconcile, probes, controls), the
expected evidence per step, and the close rule. Two copies, two moments: the PR
body carries the same steps (that is the copy the human reads at merge time);
the tracker carries the PR link and the status (that is the copy a fresh session
resumes from). The inventory is a grep: `rg -l "## Post-merge \(pending" odd/tasks/`.

Header contract: `(pending — PR #N)` until every box is ticked with observed
output, then `(done YYYY-MM-DD)`. The knowledge lifecycle closes at that flip,
not at merge. `wt remove` still retires the worktree on schedule — the section
lives on in `main`'s frozen copy, and flipping it later is a small `docs/`
commit (or part of the verifying session's own trail), never a reason to keep
the worktree alive.

## Worktree lifecycle checklist

1. `wt switch --create <type>/<slug>` (pre-start runs `mise trust`).
2. Work in work-unit commits, Conventional Commits, no attribution trailers.
   Assert the branch before every commit: `git branch --show-current` (a silent
   misfire after a tangle once landed commits on `main`).
3. Base check before pushing: `scripts/check-base-integrity.sh --base
   forgejo/main --all` and, when `docs/adr/` changed, `scripts/check-adr.sh
   --base forgejo/main` (ADR-087).
4. `wt hook pre-merge` green locally — zero failures in the scopes this branch
   changes, not "the tree is green" (scoped-gate doctrine; the baseline is green
   since the known-red closure, see `testing-and-validation.md`). Note this hook
   does NOT fire on the PR flow:
   closure goes through a gt PR, not `wt merge`, so `wt hook pre-merge` is an
   on-demand command. CI is the gate that actually blocks.
5. Push to Forgejo, open gt PR from the template, one `type:*` label.
6. Fresh-session review in a NEW session, scoped to the diff. The verdict is
   `FIX ROUND: YES|NO`, not prose.
7. **Commit the tracker's terminal state** (all tasks checked, final `## Log`
   verification entry) — before merging, because the branch dies at step 11.
   Terminal means nothing left that can be done pre-merge: a `## Post-merge
   (pending — PR #N)` section counts as terminal, not as unfinished (see §6).
8. Merge the PR: the agent runs `gt pr merge` through CLI once the human gave the approval token (`mergeá`/`apruebo`) and steps 3-7 are green. The Forgejo UI is never the merge path — the human approves by voice/chat, the agent executes. Risk tier never changes who merges, only which gates had to pass first.
9. Sync local `main`: `git fetch forgejo && git merge --ff-only forgejo/main` (agent step under the same session authorization; fast-forward only, never a local commit).
10. **Close the knowledge lifecycle**: record the outcome in Engram, route each
    follow-up to a draft task or drop it with a reason, advance the reviewed
    boundary. When no follow-up remains, the agent emits `mem_session_summary`
    plus a didactic human-oriented summary of the worktree changes; the human's
    `limpia` token then authorizes the full clean (step 11).
11. Retire the worktree: the agent runs `wt remove <branch>`, `wt config state marker clear <branch>` and `git push forgejo --delete <branch>` once the human gave the `limpia` token — full clean of branch + worktree, verified with `wt list`. The `pre-remove` hook (`scripts/worktree-retire.sh`) still reports whether the branch is merged, mints a `backup/<branch>-<sha>` ref when it is NOT (so unmerged work can never become unreachable), and warns about a dirty worktree — because `wt remove` refuses one unless `-f` is passed and `-f` discards the changes. History lives in `main` + ADRs, never in stale branches.
12. Fleet hygiene: `wt step prune` to sweep worktrees and branches already merged into the default branch.
