---
name: worktree-lifecycle
description: "Trigger: a feature needs its own working tree, parallel slices on one branch, resuming an in-flight lane in a fresh session, closing a lane by merged PR, or a disposable validation lane for pre-merge Kubernetes work. Owns the whole lane lifecycle: open it off forgejo/main, keep one writer per live cluster, prove the gates, land it through review, retire it — and names the concrete commands only as bindings."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Use this skill when a change needs an **isolated, resumable work lane**: its own branch, its own working tree, its own feature document, and a closure that ends at a merged PR. One lane = one branch = one working tree = one live feature document.

Use when:
- ODD implementation spans slices or lanes, or touches 2+ non-trivial files and must not disturb the principal checkout.
- Two or more slices of the same feature run in parallel and need separate trees.
- You are resuming a lane that another session (or a pre-compaction agent) started: read the feature document, the lane state, then continue.
- A Kubernetes pre-merge validation slice needs a lane of its own — the *validation* routes through the `k3d-local-dev` skill; the lane lifecycle stays here.

Do not use for:
- One-off docs edits in the principal checkout (direct inline suffices).
- A trivial single-commit docs exception per `branch-worktree-naming.md` (a local merge is allowed there; this lifecycle never closes that way).

## The lane model

A feature lane is an isolated, resumable working tree on its own branch, opened off `forgejo/main` and retired by a merged PR. The tree is an implementation detail of that idea; the idea is what has to hold:

- **The principal checkout stays on `main`.** `~/workspaces/homelab` is a read-only mirror of `forgejo/main` (ADR-087). Branch work never happens there, so "what is on my desk" and "what is on the trunk" can never be confused for one another.
- **A lane is isolated.** Its commits, its gates, its `odd/tasks/<slug>.md` and its working state live in one place and nowhere else. Two lanes touching overlapping paths is a collision, not parallelism.
- **A lane is resumable.** Someone who was not in the original session — a fresh review session, an agent after a compaction — can read exactly one feature document plus the lane state and continue. That is why the tracker is commit #1 and why markers record who runs where.
- **One writer per live cluster.** The live cluster is post-merge single-writer only (convention; no lockfile until an incident proves the need — verdict 2026-11-13: the host-spike incident was CPU/IO contention, not a write conflict, so the need is still not proven; see `odd/tasks/agent-churn-guards.md` L6). A second lane probing it pre-merge is a misroute, rerouted to a disposable validation lane.
- **A lane closes by a merged PR, never by a local merge.** Two lifecycles end at different moments: the *code* lifecycle ends at the merge, the *knowledge* lifecycle ends when the tracker reaches a terminal state and follow-ups are routed (`worktree-workflow.md` §6). The tracker's terminal state is committed **before** the PR, because retiring the tree deletes the branch the tracker would have to be fixed on.

## Invariants

- **Base is `forgejo/main`.** Never a stale local `main`. Stacked slices start from the parent (`--base=@`); parent merges before the child rebases. New slices from verified `forgejo/main`.
- **Branch names follow `branch-worktree-naming.md`** (closed set of 13 prefixes, `<type>/<slug>`, slug under ~30 chars). The agent proposes the name; the human overrides only by naming branch+base.
- **Never nest worktrees inside the repo** — it pollutes Flux `kustomization` globs and `rg` results. Sibling directories only.
- **Work inside the lane you were given; never switch branches inside it.** The agent never checks out a different branch in the tree it was placed in.
- **Plumbing is the agent's; decisions are the human's.** Opening the lane (`wt switch --create --base forgejo/main`), pushing it (`git push forgejo <branch>`), opening its PR (`mise run gt:agent -- pr create -R forgejo_admin/athanor`), merging it (`gt pr merge`) and retiring it (`wt remove`, marker clear, branch delete) are agent steps once the session is authorized — the human authorizes the session or the operation, never each command. The human's act is the voice/chat approval token (`mergeá`/`apruebo` for the merge, `limpia` for the retire), given after fresh-session review; the UI is never the merge path. Still prohibited to the agent: checking out another branch in the tree it was given and working in the principal checkout.
- **Private/shared is declared, not assumed.** Before any rebase, merge, or force-push: declare `private` or `shared`, show `git rev-parse @{u}` as evidence, cite `update-strategy.md` rule 4 (pushed/shared/`main` → merge only, never rewrite).
- **One live feature document per branch.** `odd/tasks/<slug>.md` is the branch's commit #1 with `Status: Active` + `Lane:` (`odd-plan-standard.md` rule 7). A round on the same branch extends it (new task IDs, one verbatim `## Log` entry) — never a second live document.
- **Markers are cleared on completion.** Never leave a marker on a branch you no longer own; the agent clears the marker at retire under the `limpia` token (`worktree-workflow.md` step 11).
- **Gates before push.** `scripts/check-base-integrity.sh --base forgejo/main --all` (ancestry + tree drift; ADR-087), plus `scripts/check-adr.sh --base forgejo/main` when `docs/adr/` changed. The local pre-merge gate previews what CI will run as GATE; a first real run needs one-time human approval, never a blind `--yes`.
- **Close only after fresh-session review.** New session (never the execution session): diff read fresh, scope matches the linked task, no secret values, green L2+L3 — then the human gives the `mergeá`/`apruebo` token and the agent merges through CLI.
- **Secrets are named, never printed.** `AGENTS.md` boundary and `docs/guides/homelab-secret-management.md` apply inside every lane.
- **Cluster lifecycles only inside the `k3d-local-dev` disposable loop**; never outside without session/worktree authorization (S8). Live cluster access is post-merge single-writer only.
- **Heavy loops are staggered, not parallel.** Before starting a host-heavy loop — `validate-*` suites, `cilium connectivity test`, CCNP variant cycling, multi-deploy scaling — check `ps` for sibling heavy loops in other lanes and stagger yours. Concurrent loops spiked the host to load 20 with swap-thrash on 2026-11-13 (`odd/tasks/agent-churn-guards.md`). No lockfile script: compliance would be equally voluntary and it adds stale-lock/deadlock modes for a first-time event; convention + the recorded lesson is the proportionate guard until a second incident says otherwise.
- **Live ops are recorded, read-only kubectl is free.** `get`/`describe`/`logs` against any context need no ceremony. Every live *mutation* (patch, scale, rollout, delete) goes in the lane's feature doc with the ceremony that authorized it (ADR-115 §4) — an unrecorded live mutation is a lane defect, even when the outcome was correct.

## Decision Gates

| Situation | Lane action (tool-agnostic) | Binding |
|---|---|---|
| Analysis ready, feature decided (phase 1→2 trigger) | Validate the slug against `branch-worktree-naming.md` (13 prefixes) → open the lane off `forgejo/main` (base mandatory) → write `odd/tasks/<slug>.md` as commit #1 with `Status: Active` + `Lane:` → record the `lane:` verdict; state the trigger, never an `@` invocation | `wt switch --create <type>/<slug> --base forgejo/main` |
| Feature branch, 2+ files | Open a lane off `forgejo/main` | `wt switch --create --base forgejo/main` |
| PR ready, green gates, fresh review done | Open and push the PR (agent) → fresh-session review → human approval token (`mergeá`/`apruebo`) → agent merges + retires via CLI | `gt pr create` → `gt pr merge` → `wt remove` |
| Trivial docs, single commit, justified in the PR | Local merge allowed (exception; agent-executed under the approval token, justified in the PR body) | `wt merge` |
| Abandoned lane / stale marker / collision | Inspect lane state; clear the marker; ask the human | `wt list`, `wt config state marker clear` |
| Stale base (local `main` behind `forgejo/main`) | Fetch the canonical remote; never commit onto a stale base | `git fetch forgejo` |
| Slice on top of an existing slice | No nesting; parent merges first, child rebases | `--base=@` |
| Round on an existing feature branch (review findings, fix round) | Extend `odd/tasks/<slug>.md`: new task IDs + one verbatim `## Log` entry. Never a second live document for one branch (`branch-worktree-naming.md`) | — |
| Kubernetes pre-merge validation slice | Via `k3d-local-dev`: classify the lane per diff (docs/values→L2-L3 local; app→instant bare k3s; CNP/net/Flux-structure→disposable-full; live→post-merge only), record `lane:` in the feature doc; then create → bootstrap Flux → validate CNPs/connectivity → SOPS decrypt → destroy | `k3d-local-dev` skill |
| Live cluster access | Post-merge single-writer only (one writer at a time by convention); pre-merge live from a second lane is a misroute — reroute to a lane above | — |

## Bindings: which command does what

The lane model above is the contract; these are the commands this repo currently binds it to. They are interchangeable in principle, and this is the only place in the skill where a tool name belongs. Worktree management is `worktrunk` (pinned 0.80.0 in `mise.toml`, `mise install --locked`); native `git worktree` is unsupported because it loses hooks, markers, and `wt list` coordination (`worktrunk-standard.md`). Closure is `gt` (Forgejo CLI, `pr-standard.md`).

| Phase | Lane action | Command |
|---|---|---|
| 1. Declare | Classify the branch private/shared with upstream evidence; validate the slug | `git rev-parse @{u}` + `branch-worktree-naming.md` |
| 2. Open | Create the lane off the canonical base (agent, under the authorized session) | `wt switch --create --base forgejo/main -- '<task-slug>'` |
| 3. Occupy | Work inside the new tree; never check out another branch in it | — |
| 4. Per work unit | Edit, test, commit (Conventional Commit); preview the local gates | `wt hook pre-merge --dry-run` |
| 5. Pre-push | Base-integrity and ADR checks; record the commit in the feature doc | `scripts/check-base-integrity.sh --base forgejo/main --all` |
| 6. Publish | Push to `forgejo`; open the PR with the template plus one `type:*` label (agent step under the authorized session). Agent form is `mise run gt:agent -- pr create -R forgejo_admin/athanor ...` — never nest `scripts/gt-forgejo.sh` inside `gt:agent`, and pass `-R` explicitly | `gt pr create` (shape and flags: `gt-pr-workflow`) |
| 7. Prove | Wait for CI green **plus** fresh-session review; never merge from the execution session | — |
| 8. Land | Agent step once the human gave the `mergeá`/`apruebo` token after review passed: merge through CLI; confirm `forgejo/main` advanced. The UI is never the merge path | `gt pr merge` |
| 9. Retire | Agent step once the human gave the `limpia` token: fast-forward local `main`, remove the tree, clear the marker, delete the branch, log the close in the feature doc | `wt remove`, `wt config state marker clear`, `git push forgejo --delete` |
| 10. Verify | Anything that needs a new session gets one; never reuse the execution session | — |

Pin note: `worktrunk` 0.80.0 via `mise.toml`. Verify hooks by effect (`wt hook show`), not by reading `worktrunk-standard.md` — that file records an 18-day window where the doc asserted hooks that did not exist.

## Output Contract

Return: worktree path, branch, lane state (`wt list`), PR URL, commit identity, gate results, retirement status (`wt remove`), and which `S#` the lane covered. For delegated slices, give allowed edit surfaces and ask which `S#` were covered.

## References

- `docs/conventions/odd-plan-standard.md` — plan shape, `Lane:` verdict (rule 7), Status lifecycle.
- `docs/conventions/worktrunk-standard.md` — lifecycle, hooks, security (the tool layer behind the bindings).
- `docs/conventions/worktree-workflow.md` — operating model, gates, review session, the two lifecycles, markers.
- `docs/conventions/branch-worktree-naming.md` — naming, stacked flow, local-merge exception.
- `docs/conventions/pr-standard.md` — PR creation, labels, merge authorization.
- `AGENTS.md` — worktree/human rules, secrets, base integrity, `forgejo` canonical.
- `docs/conventions/scrape-contract.md` §5/B5 — absence semantics (planned ADR-092 not yet on `main`; see victoriametrics PR-3 plan).
- `odd/tasks/victoriametrics-round-fix.md` — R3-R7 execution evidence.
- `docs/til/k3d-agentic-harness-research.md` — K3D research behind the validation loop.
