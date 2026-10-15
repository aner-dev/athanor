# Worktree Workflow (mental model)

How to think and work inside a worktree in this repo. Tool config lives in
`worktrunk-standard.md`; naming in `branch-worktree-naming.md`; PR closure in
`pr-standard.md`. This is the human/agent operating model on top of those.

## 1. You don't run code — you prove manifests in layers

There is no debugger and no localhost here. "Does it work" splits in two:

- **Validation** (no cluster): is the manifest correct? L1 syntax → L2 render
  (`kustomize build`) → L3 schema (`kubeconform`) → policy signal.
- **Testing** (live cluster): does it behave? Smoke tests in `tests/`, post-merge.

Each layer answers ONE question; a red lower layer skips the upper ones (see
`testing-and-validation.md`). Stop asking "does it run" — ask "which layer
proves this". Run `wt hook pre-merge` locally before opening the PR; CI
re-runs the same scripts as GATE.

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
  and merge parent-first.

## Worktree lifecycle checklist

1. `wt switch --create <type>/<slug>` (pre-start runs `mise trust`).
2. Work in work-unit commits, Conventional Commits, no attribution trailers.
3. `wt hook pre-merge` green locally (L2+L3, zero new failures).
4. Push to Forgejo, open tea PR from the template, one `type:*` label.
5. Fresh-session review, merge, `wt remove` (delete branch; history lives in
   `main` + ADRs).
