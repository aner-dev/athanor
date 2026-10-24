---
name: worktrunk-tea-flow
description: "Trigger: worktrunk, wt switch, wt create, tea PR, agent worktree, ODD feature branch, k3d local dev, disposable validation cluster, pre-merge k8s validation. Creates and closes agent worktrees via worktrunk (not native git worktree) and closes via tea PR (not wt merge)."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Use this skill when an agent must create, work inside, and close a feature worktree for ODD implementation (2+ non-trivial files, or stacked slices). Never use native `git worktree`; this repo's coordination layer (hooks, markers, `wt list` dashboard) requires `worktrunk` (pinned 0.80.0, `mise.toml`).

Use when:
- ODD task requires a feature branch (`feat/*`, `fix/*`, `refine/*`).
- Work spans multiple slices (e.g., victoriametrics PR-1b … PR-5) or parallel agent lanes.
- The human places the agent inside a worktree, or the agent needs to spawn one via `wt switch --create --base forgejo/main`.
- Kubernetes pre-merge validation slice: run the disposable validation loop through the `k3d-local-dev` house skill (`.agents/skills/k3d-local-dev/SKILL.md`).

Do not use for:
- One-off docs edits in the principal checkout (direct inline is sufficient).
- Trivial single-commit docs exceptions already handled by `branch-worktree-naming.md` (those may use `wt merge` with justification; this flow never does).

## Hard Rules

- `wt` (worktrunk) is the only worktree manager; native `git worktree` is unsupported (loses hooks, markers, `wt list`; see `worktrunk-standard.md`).
- Before any `wt switch --create`, declare `private` or `shared`; show `git rev-parse @{u}` evidence; cite `docs/conventions/update-strategy.md` rule 4 (shared/pushed → merge only, never rewrite). `forgejo/main` is canonical; `main` local is a mirror.
- After creation: `wt hook pre-merge --dry-run` previews gates (`validate-kustomize.sh`, `validate-kubeconform.sh`, `check-adr.sh`, `check-base-integrity.sh --base forgejo/main --all`). First real run requires one-time human approval (`❯`); agents never `approvals add --yes` blindly.
- Work inside the assigned worktree; never `wt switch` to a different branch inside it. Never commit to principal `~/workspaces/homelab` (`main` stays mirror).
- Base new slices from verified `forgejo/main`; stacked slices declare `--base=@`; parent merges to `main` before child rebase/merge (see `branch-worktree-naming.md`).
- Close only after fresh-session review (`worktree-workflow.md` §4): new session (never reuse execution session), verify diff, scope matches task, no secrets, green L2+L3, then `tea pr merge` (or Forgejo UI), then `wt remove`, then `wt config state marker clear`. `wt merge` is never the default closure.
- Secrets: never print or dereference; name only (`AGENTS.md` secrets boundary; `docs/conventions/secret-management.md`).
- Kubernetes pre-merge validation runs through the `k3d-local-dev` house skill; never run a cluster lifecycle outside the disposable validation loop without human authorization.

## Decision Gates

| Situation | Action |
|---|---|
| Need isolated feature branch, 2+ files, multi-slice | `wt switch --create --base forgejo/main` (this skill) |
| PR ready, green gates, fresh session done | `tea pulls create` / UI → review → `tea pr merge` → `wt remove` |
| Trivial docs, single commit, explicit justification in PR | `wt merge` may be used (exception, not this flow) |
| Worktree abandoned / stale marker / collision with another agent | `wt list`; `wt config state marker clear`; ask human |
| Base stale (`main` local behind `forgejo/main`) | `git fetch forgejo`; do not commit onto stale base |
| Worktree/branch needed on top of an existing slice | No nesting (hard rule, `branch-worktree-naming.md`); stacked flow — parent merges to `main` first, then child rebases onto `main` (`--base=@`) |
| Kubernetes pre-merge validation slice | Route through the `k3d-local-dev` house skill: create K3D cluster → bootstrap Flux from the test branch → apply → validate CNPs (`cilium-dbg preflight validate-cnp`) and connectivity (`cilium connectivity test`) → SOPS decrypt (`sops-age`) → destroy |

## Execution Steps

1. Declare `shared` (forgejo canonical). Show `git rev-parse @{u}` for base.
2. `wt switch --create --base forgejo/main -- '<task-slug>'` (agent context in one command; path follows `worktree-path` template).
3. Work inside new worktree; never checkout different branch inside it.
4. Per task/unit: edit, test (`wt hook pre-merge --dry-run`), commit with Conventional Commit.
5. Before push: verify ancestry (`check-base-integrity.sh --base forgejo/main --all`) and no tree drift; record commit in `odd/tasks/<feature>.md`.
6. Push branch to `forgejo`; open PR with `tea pulls create` (use `.forgejo/PULL_REQUEST_TEMPLATE.md`), one `type:*` label.
7. Wait for CI green + fresh-session review (`worktree-workflow.md` §4). Do not merge from execution session.
8. Merge via `tea` (or Forgejo UI) — after the fresh-session review completed (new session, never reuse execution session) and the human authorized the order; once authorized, the agent executes the merge itself (the dev does not run it manually). Confirm `forgejo/main` advances.
9. Post-merge: sync local main (`git fetch forgejo && git merge --ff-only forgejo/main`), then close worktree (`wt remove`; clear marker), document in feature doc (`## Log`).
10. If new session needed for verification: start new session; do not reuse ODD execution session (`worktree-workflow.md` §5; `R7` in victoriametrics docs).

## Output Contract

Return: worktree path, branch name, `wt list` state, PR URL/index, commit identity, gate results (L2/L3 pass/fail), and whether `wt remove` completed. If a slice requires delegation (2+ non-trivial independent units), specify allowed edit surfaces (`odd/tasks/<feature>.md` paths/globs) and ask which `S#` were covered before writing.

## References

- `docs/conventions/worktrunk-standard.md` — lifecycle, hooks, security, rejected capabilities.
- `docs/conventions/worktree-workflow.md` — mental model, gates, review session, marker coordination.
- `docs/conventions/branch-worktree-naming.md` — naming, stacked flow, `wt merge` exception rule.
- `docs/conventions/pr-standard.md` — `tea` PR creation, label, CI gate, merge authorization.
- `AGENTS.md` — worktree/human rules, secrets boundary, base integrity, remote canonical (`forgejo`).
- `odd/tasks/victoriametrics-round-fix.md` — concrete R3-R7 execution evidence for this repo.
- `docs/adr/092-absence-semantics-and-deadman-switch.md` — PR-3 / R6 reference (absence rules, watchdog).
- `docs/til/k3d-agentic-harness-research.md` — K3D deep research behind the disposable validation loop.
