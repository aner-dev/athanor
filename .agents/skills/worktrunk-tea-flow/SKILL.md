---
name: worktrunk-tea-flow
description: "Trigger: worktrunk, wt switch, wt create, gt PR, agent worktree, ODD feature branch, k3d local dev, disposable validation cluster, pre-merge k8s validation. Creates and closes agent worktrees via worktrunk (not native git worktree) and closes via gt PR (not wt merge)."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

> Name debt (kept on purpose, 2026-11-02): `tea` in the skill name is historic
> (retired in #241; closure is via `gt pr`). Renaming the directory would break
> live references for zero functional gain, so the name stays and this note
> records the decision.

Use this skill when an agent must create, work inside, and close a feature worktree for ODD implementation (2+ non-trivial files, or stacked slices). Never use native `git worktree`; coordination (hooks, markers, `wt list`) requires `worktrunk` (pinned 0.80.0, `mise.toml`).

Use when:
- ODD task needs a feature branch (`feat/*`, `fix/*`, `refine/*`), spans slices/lanes, or needs a spawned worktree (`wt switch --create --base forgejo/main`).
- Kubernetes pre-merge validation slice: route through the `k3d-local-dev` skill.

Do not use for:
- One-off docs edits in the principal checkout (direct inline suffices).
- Trivial single-commit exceptions per `branch-worktree-naming.md` (may use `wt merge`; this flow never does).

## Hard Rules

- `wt` is the only worktree manager; native `git worktree` loses hooks and markers (`worktrunk-standard.md`).
- Before `wt switch --create`, declare `private`/`shared`; show `git rev-parse @{u}`; cite `update-strategy.md` rule 4 (shared/pushed → merge only). `forgejo/main` is canonical; local `main` is a mirror.
- After creation: `wt hook pre-merge --dry-run` previews gates. First real run needs one-time human approval; never `approvals add --yes` blindly.
- Work inside the assigned worktree; never switch branches inside it. Never commit to principal `~/workspaces/homelab`.
- New slices from verified `forgejo/main`; stacked slices use `--base=@`; parent merges before child rebases (`branch-worktree-naming.md`).
- Close only after fresh-session review (`worktree-workflow.md` §4): new session, verify diff/scope/secrets, green L2+L3, then `gt pr merge`, `wt remove`, clear marker. Never `wt merge` here.
- Secrets: name only, never print (`AGENTS.md` boundary; `docs/guides/homelab-secret-management.md`).
- Cluster lifecycles only inside the `k3d-local-dev` disposable loop; never outside without session/worktree authorization (S8). Live cluster is post-merge single-writer only (convention + gate rows, no lockfile until an incident proves need).

## Decision Gates

| Situation | Action |
|---|---|
| Analysis ready, feature decided (phase 1→2 trigger) | Validate slug against `branch-worktree-naming.md` (13 prefixes) → `wt switch --create <type>/<slug> --base forgejo/main` (base mandatory) → write `odd/tasks/<slug>.md` as commit #1 with `Status: Active` + `Lane:` (`docs/conventions/odd-plan-standard.md` rule 7) → record `lane:` verdict; state trigger, never `@` invocation |
| Feature branch, 2+ files | `wt switch --create --base forgejo/main` |
| PR ready, green gates, fresh review done | `gt pr create` → review → `gt pr merge` → `wt remove` |
| Trivial docs, single commit, justified in PR | `wt merge` allowed (exception) |
| Abandoned worktree / stale marker / collision | `wt list`; clear marker; ask human |
| Stale base (local `main` behind `forgejo/main`) | `git fetch forgejo`; never commit onto stale base |
| Slice on top of an existing slice | No nesting; parent merges first, child rebases (`--base=@`) |
| Round on an existing feature branch (review findings, fix round) | Extend `odd/tasks/<slug>.md`: new task IDs + one verbatim `## Log` entry. Never a second live document for one branch (`branch-worktree-naming.md`) |
| Kubernetes pre-merge validation slice | Via `k3d-local-dev`: classify lane per diff (docs/values→L2-L3 local; app→instant bare k3s; CNP/net/Flux-structure→disposable-full; live→post-merge only), record `lane:` in feature doc; then create → bootstrap Flux → validate CNPs/connectivity → SOPS decrypt → destroy |
| Live cluster access | Post-merge single-writer only (one writer at a time by convention); pre-merge live from a second worktree is a misroute — reroute to a lane above |

## Execution Steps

1. Declare `shared` with `git rev-parse @{u}` evidence; `wt switch --create --base forgejo/main -- '<task-slug>'`.
2. Work inside the new worktree; never checkout another branch in it.
3. Per unit: edit, test (`wt hook pre-merge --dry-run`), commit (Conventional Commit).
4. Before push: `check-base-integrity.sh --base forgejo/main --all`; record the commit in `odd/tasks/<feature>.md`.
5. Push to `forgejo`; open the PR with `gt pr create` (template plus one `type:*` label). Command shape and flags: `gt-pr-workflow` — agent form is `mise run gt:agent -- pr create -R forgejo_admin/athanor ...` (never nest `scripts/gt-forgejo.sh` inside `gt:agent`; explicit `-R` always).
6. Wait for CI green plus fresh-session review (§4). Never merge from the execution session.
7. Merge via `gt` (or UI) once review passed and the human authorized the order; confirm `forgejo/main` advances.
8. Post-merge: fast-forward local main, `wt remove`, clear marker, log in the feature doc.
9. Verification needing a new session: start one; never reuse the execution session (§5).

## Output Contract

Return: worktree path, branch, `wt list` state, PR URL, commit identity, gate results, `wt remove` status. For delegated slices, give allowed edit surfaces and ask which `S#` were covered.

## References

- `docs/conventions/odd-plan-standard.md` — plan shape, `Lane:` verdict (rule 7), Status lifecycle.
- `docs/conventions/worktrunk-standard.md` — lifecycle, hooks, security.
- `docs/conventions/worktree-workflow.md` — gates, review session, markers.
- `docs/conventions/branch-worktree-naming.md` — naming, stacked flow, `wt merge` exception.
- `docs/conventions/pr-standard.md` — `gt` PR creation, labels, merge authorization.
- `AGENTS.md` — worktree/human rules, secrets, base integrity, `forgejo` canonical.
- `docs/conventions/scrape-contract.md` §5/B5 — absence semantics (planned ADR-092 not yet on `main`; see victoriametrics PR-3 plan).
- `odd/tasks/victoriametrics-round-fix.md` — R3-R7 execution evidence.
- `docs/til/k3d-agentic-harness-research.md` — K3D research behind the loop.
