# Homelab — Agent Guidelines

## Purpose

Declarative GitOps Kubernetes cluster (homelab, single-node). IaC by default; first-party app code lives only under `src/` per ADR-074. CLI workflow uses Rust replacements for classic Unix 70s tools (`rg`/`fd`/`sd`), pinned via `mise`. See `docs/conventions/tooling-mise.md`.

## Context

Single-node homelab k8s cluster. Search/edit/replace tooling is Rust-written replacements for `grep`/`find`/`sed` (`rg`, `fd`, `sd`), pinned in `mise.toml` (`mise install --locked`). Operational boundaries and ADR references below apply to this declarative-first repo (IaC + governed `src/` lane per ADR-074).

## Tooling

Rust CLI replacements for Unix 70s tools (search/edit/replace): `rg` (grep), `fd` (find), `sd` (sed). Pinned via `mise.toml`; prefer `Edit` over `sed`/`sd`, reserve `sd` for scripts. See `docs/conventions/tooling-mise.md`.

Human interactive shell is **zsh**: any command handed to the user must be zsh-safe. A bash-ism such as `read -p`/`read -rsp` fails with `-p: no coprocess` and leaves the variable EMPTY, so the real error surfaces two commands later (empty credential, nonexistent alias) and points at the wrong thing. Use `read -s "VAR?prompt: "` or command substitution; scripts declare their own shebang. And zsh does **not** word-split an unquoted `$VAR` (bash does): `for f in $LIST`, or `rg ... $FILES`, passes ONE argument — and with stderr suppressed the empty result reads as "no findings". Split explicitly (`$=VAR`, `xargs`, or `"$@"`), and never call a search clean without proving the searcher actually matches.

## Repository Layout

| Path | Contents |
|------|----------|
| `apps/` | Workloads (HelmRelease + Kustomize per service) |
| `clusters/` | Flux entrypoints, sources, bootstrap layers |
| `infrastructure/` | Shared platform pieces (CRDs, controllers, configs) |
| `tofu/` | OpenTofu provisioning (bootstrap, OpenBao, Forgejo) |
| `docs/` | ADRs, conventions, guides, TILs |
| `mirrors/` | HTTP mirror configs for external resources |
| `scripts/` | Operational helpers |
| `src/` | First-party app code (governed lane, ADR-074; Flux never references it) |
| `tests/` | Smoke tests and validation manifests |

## Non-Negotiable Constraints

- **Tofu provisions, GitOps reconciles.** Never manage the same resource from both.
- **Secrets:** SOPS + Teller. Never print values. Never read `.sops.yaml`, `.teller.yaml`, or any file matching `*secret*`, `*credential*`, `*key*` — and never dereference a live cluster `Secret`: name it, never print or derive its value, because `custom-columns='X:.data'` and `-o jsonpath='{.data}'` DO print it (key names need `-o go-template`). Verify by effect, never by reading the artifact. See `docs/guides/homelab-secret-management.md` §6. (pending `external-secrets-operator` context)
- **Labels:** Kustomization is SSOT. Never duplicate label declarations in resources (ADR-045).
- **Cilium:** Namespace-prefixed matchLabels mandatory (ADR-040).
- **Buckets:** 4-bucket taxonomy (`athanor-backups`, `athanor-vault`, `athanor-media`, `athanor-public`) (ADR-047).
- **Paths:** Follow ADR-007 pathing convention for all IaC resources.
- **Overlays:** `base/` is env-agnostic shape, `production/`/`staging/` hold env-only instantiating values. See `docs/conventions/kustomize-overlays.md` — read it before touching overlays.


## Operating Boundaries

- **Inspect before mutating.** Read the relevant manifests, explain the change, then edit.
- **Stay inside this repo.** Outside paths only when explicitly named by the user, and read-only unless requested otherwise.
- **Ask before destructive operations.** Any command that deletes, prunes, or overwrites requires explicit user confirmation.
- **Worktrees are human-only.** Never run `wt switch`, `wt merge`, `wt remove`,
  or `git worktree` commands. Work inside the worktree the user provides and never check out a different branch in it; work where placed.
- **Branches are born in worktrees, never in the principal checkout.** The principal worktree
  (`~/workspaces/homelab`) stays on `main` and is never a branch workspace. Never run
  `git switch -c`, `git checkout -b`, `git branch <new>`, or `git switch <branch>` from it. The
  human creates every feature worktree with `wt`; agents work only inside the worktree they
  were placed in.
- **ODD delegation is size-routed, not default.** Direct mode (no scouts): task touches ≤2 areas, or is recall/status/orientation, or the task file is <~20 lines. Full coordinator + parallel scouts only when: 3+ areas involved, unknown codebase region, or the task file explicitly mandates it. Orientation/recall questions NEVER spawn subagents — answer with `git log`, `git status`, and `git worktree list` (`git orient` alias).
- **ODD tasks ship with delegation + committed base.** Every `odd/tasks/*.md` that mandates full delegation carries an explicit sub-agent delegation mandate (coordinator synthesizes, scouts explore). Hard gate: coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only, coordinator synthesizes. Commit the task plus its normative files (ADRs, skills) to `main` BEFORE any worktree branches from it — an uncommitted task breaks Step 0. Exception: agent MAY commit a new `odd/tasks/*.md` as a single-file conventional commit (no push) immediately after drafting it.
- **Worktree closure: fresh session, PR before merge.** When a worktree reports ready, open a NEW session (never reuse the ODD execution session) for the review: PR readiness, gaps, plan compliance. Merge from a `tea` PR, not with local `wt merge`.
- **Git integration gate:** no-upstream/private → rebase allowed; pushed/shared/`main` → merge only, never rewrite. See `docs/conventions/update-strategy.md` rule 4.
- Before ANY branch rebase, merge, or force-push, declare "private" or "shared", show `git rev-parse @{u}` output as evidence, and cite the rule. No evidence → no operation.
- **Remotes: forgejo is canonical.** Push branches and open `tea` PRs against `forgejo` only. `github`, `github-backup`, and `origin` (codeberg) are mirrors/backups — never push feature work to them, never open PRs against them. Destination ambiguity is resolved by this line: do not ask which remote, ask only for push authorization.


## References

### ADRs
The full index lives at `docs/adr/INDEX.md`. Domains:
- **GitOps & Repository:** 001, 005, 007, 010, 030, 031, 038, 045
- **Networking (Cilium):** 011, 022, 025, 026, 027, 037, 040, 041, 042, 044, 049, 050
- **Storage:** 004, 012, 023, 039
- **Security & Secrets:** 017, 018, 019, 021, 028, 029, 032, 035, 048
- **Observability:** 016, 024, 036, 051, 052
- **S3 / RustFS:** 034, 035, 047, 052

Read the relevant ADRs before proposing architectural changes.
When creating an ADR, follow ADR-053 lifecycle + ADR-055 governance + atomic INDEX update — see skill adr-author.

### Other References
- **Conventions:** `docs/conventions/` — naming, labels, file structure, manifest patterns.
- **Guides:** `docs/guides/` — operational procedures (networking, secrets, storage, CI).
- **TILs:** `docs/til/` — non-obvious learnings and gotchas.
- **Deployment Intent:** `docs/conventions/deployment-intent.md` — paste at session start when onboarding a workload; `workload-decision-review` Q-1 skips rediscovery when present.
- **Host-level agent / LLM config — the SSOT lives OUTSIDE this repo.** Read these before touching any model, provider, price, or agent-config decision. **Reference the paths; never copy their content here** — a duplicate in this repo rots (`docs/conventions/llm-usage-tracking.md` is the cautionary example: it under-reported spend 3x and named the wrong default model).
  - `~/sysadmin/docs/guides/openrouter-provider-economics.md` — how to evaluate an OpenRouter provider without fooling yourself: the seven traps, the cache-hit crossover, the candidate-test protocol.
  - `~/sysadmin/docs/guides/pi-openrouter-pin.md` — the pinned provider, its routing, and how to verify it by effect.
  - `~/sysadmin/odd/tasks/openrouter-harness.md` — the harness spec: the paid-model allowlist, the output-price ceiling, the fail-closed subagent rule, and the watchers. (Pointers only: the ceiling value itself lives in that document — do not restate a number here, it rotates.)
  - `~/sysadmin/configs/` — the Pi/gentle-shell config SSOT (`models.json`, `settings.json`, `profiles.json`), applied to the live homes with `mise run pi-config:apply` (inspect with `mise run pi-config:check`).
  - The inference API key has **exactly one** home — Pi's `auth.json`, resolved by `!command` (sysadmin ADR-009). Never export it, never copy it, never seed it into OpenBao: ADR-009 chose a single home so a leak has one remediation and no second copy to purge.

### Validation
Pre-reconcile layers L1→L6 (gate/signal/planned) plus post-reconcile smoke tests: [testing-and-validation](docs/guides/testing-and-validation.md). Run L1→L4 locally before declaring infrastructure changes done; L6 needs kubeconfig and never runs blind in CI.
