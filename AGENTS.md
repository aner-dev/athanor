# Homelab — Agent Guidelines

## Purpose

Declarative GitOps Kubernetes cluster (homelab, single-node). IaC by default; first-party app code lives only under `src/` per ADR-074. CLI workflow uses Rust replacements for classic Unix 70s tools (`rg`/`fd`/`sd`), pinned via `mise`. See `docs/conventions/tooling-mise.md`.

## Context

Single-node homelab k8s cluster. Search/edit/replace tooling is Rust-written replacements for `grep`/`find`/`sed` (`rg`, `fd`, `sd`), pinned in `mise.toml` (`mise install --locked`). Operational boundaries and ADR references below apply to this declarative-first repo (IaC + governed `src/` lane per ADR-074).

## Host shutdown — fixed rule

**`safeoff`, never bare `doas poweroff`.** Every ordinary shutdown or reboot of the athanor host goes through `scripts/safe-poweroff.sh` via the chezmoi-managed `safeoff` / `saferestart` aliases; the interactive `doas` confirmation is the human gate and is mandatory (no `NOPASSWD`, no timer, no unattended poweroff). Normative standard: `docs/conventions/host-shutdown-standard.md`; operator playbook: `docs/guides/safe-poweroff-human-guide.md`. Bare poweroff has caused Longhorn/CSI volume corruption on this host (19 unsafe events / 448 cycles).

## Tooling

Rust CLI replacements for Unix 70s tools (search/edit/replace): `rg` (grep), `fd` (find), `sd` (sed). Pinned via `mise.toml`; prefer `Edit` over `sed`/`sd`, reserve `sd` for scripts. See `docs/conventions/tooling-mise.md`.

Human interactive shell is **zsh**: any command handed to the user must be zsh-safe. A bash-ism such as `read -p`/`read -rsp` fails with `-p: no coprocess` and leaves the variable EMPTY, so the real error surfaces two commands later (empty credential, nonexistent alias) and points at the wrong thing. Use `read -s "VAR?prompt: "` or command substitution; scripts declare their own shebang. And zsh does **not** word-split an unquoted `$VAR` (bash does): `for f in $LIST`, or `rg ... $FILES`, passes ONE argument — and with stderr suppressed the empty result reads as "no findings". Split explicitly (`$=VAR`, `xargs`, or `"$@"`), and never call a search clean without proving the searcher actually matches. Exit status after a pipe belongs to the **last** command: `cmd | tail` returns `tail`'s status, so a failing check reads green — use `PIPESTATUS` (or `set -o pipefail` in a script) or redirect to a file and read the status. This bit twice in one session. **A bounded search is not a completed search.** `rg -c` and `rg -l | wc -l` keep the completeness signal; `| head -N` destroys it. `rg 'db-engine' apps/ infrastructure/ | head -12` reported "clean" for `forgejo` because the CNP file alone emitted eight matches and the line that mattered was cut off (2026-11-25) — the transcript then looks exactly like a real clean result, which is why the defect has a name: `false clean` (`docs/conventions/ubiquitous-language.md`). Any negative finding cites its coverage — the command, the count, and the paths searched — and when asserting "X lacks Y" the search targets X's exact path, no globs and no `head`. Related flag trap: `-r` in `rg` is `--replace`, not recursive; `rg -rn 'x'` silently rewrites every match to `n` while recursion is already the default. Full case: `docs/til/2026-11-25-false-clean-search.md`.

Handing multi-line shell to the human: heredoc/`<<EOF` blocks are banned (zsh paste hangs at the PS2 secondary prompt waiting for the terminator) — default to heredoc-free `printf '%s\n'` one-liners; see `.agents/skills/shell-paste-harness/SKILL.md` (handoff SSOT, referenced not copied).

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
- **Secrets:** SOPS + Teller. Never print values. Never read MATERIAL: SOPS-encrypted manifests, `.sops.yaml`, `.teller.yaml`, or live `Secret` `.data` (name it, never print/derive its value — `custom-columns='X:.data'` and `-o jsonpath='{.data}'` DO print it; key names need `-o go-template`). FORMA is readable: `contracts/contract.yaml`, `contracts/contract-allowlist.yaml`, and `ExternalSecret` manifests for names/refs only. Home: `docs/conventions/external-secrets-contract.md`. See `docs/guides/homelab-secret-management.md` §6.
- **Vault-touching tasks load the vault skills first.** Any task that touches OpenBao (`BAO_TOKEN`, `bao` CLI, `gt:agent`/`gh:agent`, `bao:converge`, `ExternalSecret` sync triage) loads `.agents/skills/vault-batch/SKILL.md` (one pop-up per task, never pipe the unlock eval) and `.agents/skills/bao-operator/SKILL.md` (operator HOW) before running anything — a stall from an unloaded skill is a routing defect, not a vault defect.
- **OpenBao root token:** Never fetch one without explicit authorisation for that specific operation. Never leave one on disk (`~/.vault-token`) and never print one. An empty or refused read is not a measurement: a `403` on `sys/internal/ui/mounts` means the path lacks its `secret/` mount, and the `sha256` of an empty read is `e3b0c44298fc1c14`. See `.agents/skills/bao-operator/SKILL.md`.
- **Host credentials: one pop-up, and it is always the root token.** The only KeePassXC prompt an agent flow may produce is `openbao root token`, authorized by the human per operation. **The pop-up IS the authorization**: run `eval "$(mise run bao:auth)"` directly and let the human allow or deny it in KeePassXC — a prose "can I fetch the token?" question before it is redundant friction, and a dismissed dialog is the denial. Every other token (`gh`, `gt`, `podman`) is read from OpenBao into one process's environment: `mise run gh:agent`, `mise run gt:agent`, `mise run podman:login`. Agents never read the OS keyring, never run `gh auth token` / `gt auth token`, and never use `secret-tool` outside `bao:auth`. Home: `docs/conventions/host-credential-standard.md`.
- **Host credentials are provisioned, not typed.** Under that same authorized unlock an agent may seed a host-plane OpenBao record (`mise run host:seed`: create is plumbing, overwrite needs `--rotate` + ack) and mint a scoped Forgejo token (`mise run host:mint`, delete with `host:revoke`). Minting is bounded by the per-account ceiling in `scripts/host-mint.manifest`, the `BAO_TOKEN` gate and an audit line carrying the token id — never by the ack, which is a decision recorded in the plan's Log, not a control. Never print, log or persist a token value; the mint lands in one process. Home: ADR-111 + `docs/conventions/host-credential-standard.md` §6.
- **Privileged ceremonies: agent executes, human gates.** No human-relay loops: the agent runs the whole chain in as few shells as possible (one auth per shell), pre-briefs pop-ups, prints shapes never values, and verifies before shredding. Home: `docs/conventions/agent-privileged-ceremonies.md`.
- **Labels:** Kustomization is SSOT. Never duplicate label declarations in resources (ADR-045).
- **Activation:** a merged app under `apps/` is **inert** until its line lands in `apps/kustomization.yaml` (layer-05 topology is declared there, never inferred from directory existence). A PR that adds `apps/<name>/` without that line passes every gate and deploys nothing — the `ente` namespace only appeared after the activation line landed in a second PR. The same PR must also add the workload's route hosts to `docs/conventions/identity-plane-coverage.md` and, for a `bypass` row, the matching rule in `apps/authelia/base/helm-release.yaml`, because those two mismatches fail **only in CI**, never locally.
- **Signed commits:** every commit GPG-signed + `Signed-off-by` (`git commit -S -s`). Author = human operator; no AI `Co-Authored-By` trailers. Crypto enforced by Forgejo branch protection, never by a CI job.
- **Cilium:** Namespace-prefixed matchLabels mandatory (ADR-040).
- **Buckets:** 4-bucket taxonomy (`athanor-backups`, `athanor-vault`, `athanor-media`, `athanor-public`) (ADR-047).
- **Paths:** Follow ADR-007 pathing convention for all IaC resources.
- **Chart vehicle:** vendor chart if one exists, else bjw-s app-template (ADR-113); raw manifests only for the CronJob/static-route class with a recorded reason.
- **Overlays:** `base/` is env-agnostic shape, `production/`/`staging/` hold env-only instantiating values. See `docs/conventions/kustomize-overlays.md` — read it before touching overlays.
- **Vocabulary:** Canonical homelab terms live in `docs/conventions/ubiquitous-language.md` (procedure: `.agents/skills/homelab-vocabulary/SKILL.md`) — use the canonical term, never a forbidden alias.
- **Functionality audits:** capability / feature-gap / service-ROI analysis before authoring a workload runs through `.agents/skills/functionality-audit/SKILL.md` (read-only, conditional triggers, no invented needs).
- **Internal exposure:** private workload routes and identity-plane filters follow `.agents/skills/internal-app-exposure/SKILL.md` (loaded from `.agents/`, not `.opencode/`).
- **Namespace labels:** workload namespace labels and peer intent follow `.agents/skills/namespace-contract/SKILL.md` (loaded from `.agents/`, not `.opencode/`).
- **Post-merge Vaultwarden verification:** read-only verdicts for the merged workload follow `.agents/skills/vaultwarden-live-verification/SKILL.md` (probe orchestration only; datapath diagnosis stays in `cilium-datapath-debug`).
- **Rabby/Ravi interactions:** load `.agents/skills/rabby/SKILL.md` for phone-custody, receiver/QR and OWS-boundary guidance; seeds never enter chat or git.
- **Contaduría routing:** load `.agents/skills/contaduria-router/SKILL.md` (ADR-143/144) for fiscal-lane ownership: routine Factura E drafts are self-service `CANDIDATE_ONLY`, the human emits and captures CAE, licensed acts/triggers escalate to the contador, and the agent never signs or submits.


## Operating Boundaries

- **Inspect before mutating.** Read the relevant manifests, explain the change, then edit.
- **Post-fix docs.** After a fix lands, route its raw material through the fix-docs house skill (`.agents/skills/fix-docs/SKILL.md` — keywords `documenta`, `documentation`, `docs`): audit first, then TIL/research/postmortem/Engram per its triage — never ad-hoc docs.
- **OCR reviews are SIGNAL, never a gate.** If you authored a PR, check for the ocr-bot review (marker `<!-- open-code-review -->`) before declaring it done: read inline + summary, fix what is clearly yours to fix, and leave actionability verdicts to the human. Absence of a review on a yellow/red PR is a pipeline bug, not a pass — say so. Explaining ocr to the human starts at `docs/guides/ocr-human-guide.md`.
- **Work outside this repo is authorized, not blocked.** When the work needs another directory or repo, don't stop with "do it yourself": state the absolute target path, the exact changes (files + commands), what is preserved, and the rollback — then ask once for that scoped step and execute inside the grant. Read-only recon of non-sensitive material needs no per-path question. Targets holding secrets (SOPS-encrypted manifests, keyfiles, live `Secret` `.data`, passwords, keyfile bytes) still need per-step authorization naming the path; name them, never print them, and never let a value transit a transcript. A grant is per-target, per-step, never blanket — but it covers the whole scoped step, never one confirmation per command.
- **Ask before destructive operations.** Any command that deletes, prunes, or overwrites requires explicit user confirmation. **Narrow carve-out:** `k3d cluster delete` for a cluster **this session created**, once its result is captured in the feature doc — the k3d lane's teardown is agent-owned (`.agents/skills/k3d-local-dev/SKILL.md`, Execution Steps §6). Pruning (`podman system prune`, `k3d image prune`) and any cluster this session did not create still ask.
- **Disposable validation loop:** Kubernetes pre-merge validation runs through the `k3d-local-dev` house skill (`.agents/skills/k3d-local-dev/SKILL.md`): create K3D cluster → bootstrap Flux from a test branch → apply → validate Cilium CNPs (`cilium-dbg preflight validate-cnp`, `cilium connectivity test`) → SOPS decrypt (`sops-age`) → destroy. Never run cluster lifecycles outside this loop without human authorization.
- **Cilium datapath debug:** read-only live-node diagnosis of Gateway/Envoy datapath failures via `.agents/skills/cilium-datapath-debug/SKILL.md` (symptom fingerprints + 8-rung evidence ladder; an empty `monitor --type drop` is not health). Diagnosis only — CNP authoring stays in `design-cilium-policy`, pre-merge validation in `k3d-local-dev`.
- **Chaptarr pilot API/attestation:** post-merge Chaptarr API and kubectl probes are driven by `.agents/skills/chaptarr/SKILL.md` (key-safe in-pod curl, W3/W7/W8/W9 evidence; human owns live mutations and semantic verdicts).
- **Incident closeout docs:** after a fix chain lands, `.agents/skills/fix-docs/SKILL.md` routes raw evidence to TIL/research/postmortem plus a fixes catalogue and Engram; postmortems must name the observability gap and declared unknowns.
- **Closeout audit:** when the operator asks whether a finished walk tree is complete/documented/curated, `.agents/skills/closeout-audit/SKILL.md` runs a read-only worker audit of promises, docs and harness deltas, then proposes changes with a human gate.
- **Cilium identity and restore-drill proof:** `.agents/skills/design-cilium-policy/SKILL.md` requires identity-visible selectors and consumer-path Hubble proof; `.agents/skills/storage/SKILL.md` carries the Longhorn restore-drill gate (`storageScheduled`, `WaitForFirstConsumer`, orphan-PV proof).
- **Live cluster is post-merge single-writer only.** One writer at a time by convention (no lockfile until an incident proves need); pre-merge live access from a second worktree is a misroute — reroute to a lane (`k3d-local-dev` lane routing; taxonomy and gates per lane: `docs/conventions/implementation-lanes.md`). Privileged host commands (`rc-service`/`systemctl start`) stay human-executed. Exception mold (precedent 2026-11-06 sysctl A/B): narrow `doas` lines naming command + exact args, only for the named experiment, revoked when it closes — never a blanket `permit`.
- **A Secret-reference change needs a pod born after it, and the proof is the API.** Apps read startup env once, so after changing an env that references a Secret, `pod Running` plus a correct `printenv` prove nothing about effectiveness — a pod that started before the change keeps rejecting the value (symptom: the correct key returns 401). Verify by effect: 200 with the injected key, 401 without it. Mold: `docs/til/2026-11-15-env-applies-at-container-start.md`. Settings that live in an app's own database (quality profiles, root folders, indexers) follow `docs/conventions/runtime-settings-as-code.md` — declared as data in the repo and applied by an idempotent script, never clicked in and never retyped into prose.
- **Worktrees: the human's are human-only; throwaway ones are not.** Never check out a different branch inside the worktree you were given, and never
  work in the principal checkout. `wt merge`/`wt remove`/marker clear/branch delete and `gt pr merge` are agent steps once the human gave the voice/chat token (`mergeá`/`apruebo` for merge, `limpia` for retire) — the UI is never the path (see `docs/conventions/worktree-workflow.md` steps 8-9-11). Two narrow exceptions, and only these: (a) a **detached
  throwaway worktree under `mktemp -d`** for a read-only dry-run — it creates no branch and touches
  no provided worktree, and it must be removed afterwards; (b) the agent **may** create the feature
  worktree with `wt switch -c <branch> --base <ref>` once the human has authorized the session —
  the agent proposes the convention-checked name (`branch-worktree-naming.md`); the human names
  branch+base only as an override. Creating the lane is **plumbing the agent
  executes** — the human authorizes the session, never each command — and so are
  the push, `pr create`, `pr merge`, `wt remove`, marker clear and branch delete that follow once the human gave the token (remotes bullet below). Cleanup is part
  of it: a dry-run left with an unmerged index makes `git worktree remove`
  refuse, so clear the index with `git read-tree --reset -u HEAD` (plumbing, not
  `git reset --hard`) and never reach for `--force`. Follow-on slices stack parent-first (`wt switch --create <type>/<slug> --base=@` + `git rebase --onto main <old-parent> <child>`; parent merges to `main` before the child) — never nest a worktree inside another (hard rule, `branch-worktree-naming.md`).
- **Markers:** if you set a branch marker/vars, clear it when the work finishes (`wt config state marker clear --branch <branch>`); never leave markers on branches you no longer own. Retire-time clears are agent steps under the `limpia` token (`worktree-workflow.md` step 11).
- **Prove a slice before you cut it.** Dry-run the slice's cherry-picks against the **tip of
  `forgejo/main`** first. That is how a wrong slice order surfaces — a commit that edits a file only
  a later slice adds — for seconds instead of a failed cut, and it is the cheapest place to notice
  that the plan's dependency column is incomplete. Do it in a throwaway worktree: cherry-pick
  rewrites SHAs, and the real cut has to start from a clean tip.
- **Branches are born in worktrees, never in the principal checkout.** The principal worktree
  (`~/workspaces/homelab`) stays on `main` and is never a branch workspace. Never run
  `git switch -c`, `git checkout -b`, `git branch <new>`, or `git switch <branch>` from it. Feature
  worktrees are created with `wt` — by the human by default; the agent creates it under the authorized
  S3 flow (feature decided → validate slug against `branch-worktree-naming.md` →
  `wt switch --create <type>/<slug> --base forgejo/main` → plan as commit #1) once the human named
  branch+base or authorized the session. Agents otherwise work only inside the worktree they
  were placed in. `--base forgejo/main` is mandatory (local `main` may carry unreviewed commits).
- **Base integrity is machine-verified, not assumed (ADR-087).** Before pushing, run
  `scripts/check-base-integrity.sh --base forgejo/main --all`: the branch must descend from
  `forgejo/main` (ancestry) and must not drop files the base has that the branch never deleted
  itself (tree drift). If `docs/adr/` changed, also `scripts/check-adr.sh --base forgejo/main`.
  The PR gate blocks on both; a red `base-integrity` job means the base moved, not that CI is
  noisy. An orphan history is rebuilt on the base, never merged.
- **Local `main` is a read-only mirror of `forgejo/main` (ADR-087).** It is never a commit
  destination: divergence is repaired by aligning to the remote
  (`git fetch forgejo && git reset --hard forgejo/main`), never by committing onto `main` or
  merging a branch into it locally. Work reaches `main` only through a merged PR.
- **ODD delegation is size-routed, not default.** Direct mode (no scouts): task touches ≤2 areas, or is recall/status/orientation, or the task file is <~20 lines. Full coordinator + parallel scouts only when: 3+ areas involved, unknown codebase region, or the task file explicitly mandates it. Orientation/recall questions NEVER spawn subagents — answer with `git log`, `git status`, and `git worktree list` (`git orient` alias).
- **ODD tasks ship with delegation + committed base.** Every `odd/tasks/*.md` that mandates full delegation carries an explicit sub-agent delegation mandate (coordinator synthesizes, scouts explore). Hard gate: coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only, coordinator synthesizes. The task doc is the feature branch's first commit and reaches `main` with its PR; nothing is committed to `main` directly (see the mirror rule above). An uncommitted task still breaks Step 0.
- **Skill/CLI currency in stale worktrees.** A worktree behind `forgejo/main` keeps retired skills, wrappers, and doctrine on disk with nothing warning you (precedent 2026-11-01: the `tea`→`gt` migration lived in main while a stale worktree still taught `tea`, and the session followed it). When `check-base-integrity.sh --all` reports the branch behind, verify tooling currency against main before executing repo tooling: `git ls-tree forgejo/main .agents/skills/` plus the S11 section of `git show forgejo/main:AGENTS.md`. Stale doctrine is not evidence. (Rebase note: main owns the `tea`→`gt` renames — keep main's hunks and this bullet.)
- **Worktree closure: fresh session, PR before merge.** When a worktree reports ready, open a NEW session (never reuse the ODD execution session) for the review: PR readiness, gaps, plan compliance. Testing runs before that review: the fresh session cites the lane's testing verdicts (`mise run testing:contract` + `testing:workload` pair); `INCOMPLETE` on either side is a gap, never an approval. Merge from a `gt` PR, not with local `wt merge`.
- **A claim of "merged" is not evidence of a merge.** Post-merge work starts by proving the merge exists: `git branch -r --contains <sha>`, the PR state, and the live object — never from a caller's claim that it merged. Twice in one session the claim preceded the merge.
- **Git integration gate:** no-upstream/private → rebase allowed; pushed/shared/`main` → merge only, never rewrite. See `docs/conventions/update-strategy.md` rule 4.
- Before ANY branch rebase, merge, or force-push, declare "private" or "shared", show `git rev-parse @{u}` output as evidence, and cite the rule. No evidence → no operation.
- **Remotes: forgejo is canonical.** Push branches and open `gt` PRs against `forgejo` only. `github`, `github-backup`, and `origin` (codeberg) are mirrors/backups — never push feature work to them, never open PRs against them. Destination ambiguity is resolved by this line: do not ask which remote, ask only for push authorization. That authorization covers the whole step: `git push forgejo <branch>` and `mise run gt:agent -- pr create -R forgejo_admin/athanor` are plumbing the agent executes under the authorized session once the human gave the voice/chat token (`mergeá`/`apruebo` for merge, `limpia` for retire); the human never clicks UI. Merging stays ordered after a fresh-session review. PR titles carry the visible branch suffix `[<type>/<slug>]` (Forgejo list hides source branch, #5009/#6522); norm in `docs/conventions/pr-standard.md`.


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
- **Ente Photos (self-hosted):** `apps/ente/` is Museum (Go API) + web SPA + a CNPG plane, reachable only as `ente-api.athanor.local` (API) and `photos.athanor.local` (desktop SPA). Read `.agents/skills/ente-operator/SKILL.md` before touching it: the `ENTE_*` env contract (a `museum.yaml` mount is an unverified WORKDIR assumption), `/ping` as the only health route, the two S3 lanes, onboarding order and the restore-drill gate. WHAT lives in `docs/guides/ente-mobile-integration.md`, `ente-backup-strategy.md` and `ente-multi-user-setup.md`; the vehicle decision is ADR-149.
- **Choosing a torrent provider (trackers):** `docs/guides/torrent-provider-criteria.md` is the decision filter every provider must pass (five hard gates, then scoring); the only sanctioned source of domains is the Prowlarr indexer definition. Read it before proposing, agreeing to, or wiring any tracker — and never tick a row for the operator. Terms: `torrent-provider`, `tracker`, `indexer`, `coverage-gap`, `domain-surface`, `seed-obligation` in `docs/conventions/ubiquitous-language.md`.
- **TILs:** `docs/til/` — non-obvious learnings and gotchas.
- **Host-plane state the cluster has to see:** publish it as a series from the
  writer that already produces it (node-exporter textfile collector over the
  existing host-root mount, no new volume or credential) — contract and blast
  radius in `docs/conventions/scrape-contract.md` §6, class in ADR-110. A cron
  that writes state nobody reads is an invisible dependency: the pre-mangle
  guard repaired 236 times in nine days before anything watched it.
- **A pod that dials an internal public name** is a bug unless it is an OIDC
  issuer: use a ClusterIP (or the in-cluster TLS endpoint pinned to one) and
  `hostAliases` — `docs/conventions/in-cluster-client-endpoints.md`.
- **Deployment Intent:** `docs/conventions/deployment-intent.md` — paste at session start when onboarding a workload; `workload-decision-review` Q-1 skips rediscovery when present.
- **Host-level agent / LLM config — the SSOT lives OUTSIDE this repo.** Read these before touching any model, provider, price, or agent-config decision. **Reference the paths; never copy their content here** — a duplicate in this repo rots (`docs/conventions/llm-usage-tracking.md` is the cautionary example: it under-reported spend 3x and named the wrong default model).
  - `~/sysadmin/docs/guides/openrouter-provider-economics.md` — how to evaluate an OpenRouter provider without fooling yourself: the seven traps, the cache-hit crossover, the candidate-test protocol.
  - `~/sysadmin/docs/guides/pi-openrouter-pin.md` — the pinned provider, its routing, and how to verify it by effect.
  - `~/sysadmin/odd/tasks/openrouter-harness.md` — the harness spec: the paid-model allowlist, the output-price ceiling, the fail-closed subagent rule, and the watchers. (Pointers only: the ceiling value itself lives in that document — do not restate a number here, it rotates.)
  - `~/sysadmin/configs/` — the Pi/gentle-shell config SSOT (`models.json`, `settings.json`, `profiles.json`), applied to the live homes with `mise run pi-config:apply` (inspect with `mise run pi-config:check`).
  - The inference API key has **exactly one** home — Pi's `auth.json`, resolved by `!command` (sysadmin ADR-009). Never export it, never copy it, never seed it into OpenBao: ADR-009 chose a single home so a leak has one remediation and no second copy to purge.
- **Secret payloads:** `docs/conventions/external-secrets-contract.md` (ADR-088) — the normative shape for every OpenBao payload ESO projects; change `contracts/contract.yaml`, run `mise run bao:converge`, then land the manifest and let `mise run bao:audit` check it.

### Validation
Pre-reconcile layers L1→L6 (gate/signal/planned) plus post-reconcile smoke tests: [testing-and-validation](docs/guides/testing-and-validation.md). Run L1→L4 locally before declaring infrastructure changes done; L6 needs kubeconfig and never runs blind in CI.

**A change that adds a CI gate proves it on the slice, in the mode CI runs it, before wiring it.** A gate that
is red at cut time does not block its own slice — it blocks every PR in the repo. Four signatures, all measured
while wiring the observability contracts:

- **A job that fails in ~1s never ran a check.** Jobs that check something take 8–20s here, so read the duration
  and look at checkout and setup, not at content. An unvendored `uses: actions/checkout@<sha>` dies at step 1;
  every action in this repo's workflows must be the vendored `forgejo_admin/athanor/.forgejo/actions/checkout@main`.
- **Read the run's job list and durations, never a glyph tally.** A watcher counting `✗` reports "green" while
  `tea` prints `❌`; and one counting both still counts the `❌` **in the PR description** that documents the bug —
  which is exactly what happened while this rule was being written. Extract status from lines that name a
  `.../jobs/<n>` result, never from the whole output, and prefer the per-job durations: `N × Successful in Xs` with
  no `Failing` is the only reading that cannot be fooled by prose.
- **A GATE job with no `continue-on-error` that passes is evidence its checker exits 0 inside CI** — which no
  local run can establish, because it depends on the vendored checkout resolving and on the setup step
  installing every tool the checker needs (`python3` included). That green is load-bearing, not cosmetic.
- **Run the gate scoped, and check it can be scoped.** The doctrine is zero NEW failures vs a recorded baseline,
  never absolute green on a known-red base; a checker with **no baseline mechanism** cannot be wired as a GATE at
  all — demote it to a SIGNAL (`continue-on-error: true`) with the promotion condition written next to it. A
  baseline that records findings also fails on a **stale** entry, so a base that moves under a slice turns the
  gate red with `0 NEW, N stale`, and the stale entries are the slice's to remove.

## Gt-forgejo access (S11)
- Comando canónico de agente: `mise run gt:agent -- <gt args>`. Materializa `GITEA_TOKEN` desde OpenBao (`secret/data/host/agent/gt`), sin keyring y sin pop-up, y adentro corre `scripts/gt-forgejo.sh`, que inyecta `--host/--user` y `-R` donde el subcomando lo declara.
- Nunca anides el wrapper como argumentos de gt (`mise run gt:agent -- scripts/gt-forgejo.sh ...`): no inyecta nada. El wrapper suelto (`scripts/gt-forgejo.sh` o `gt-forgejo`) es el camino de shell humana, con credencial del keyring.
- Pasá siempre `-R` explícito (`-R forgejo_admin/athanor`): sin repo resuelto, `pr create`/`pr edit` falla con `read:organization`, y el remedio es `-R`, nunca más scopes.
- `gt auth status` sin `--verify` no es un health check — usá `scripts/gt-forgejo.sh doctor`.
- Nunca ejecutes `gt auth token` (imprime el token). `tea` está retirado, el CLI vigente es `gt`; ver `odd/tasks/gt-migration.md`.
- La cuenta es `--user forgejo_admin` sobre `--host https://forgejo.athanor.local`.

## Gh CLI access (S12)
- Comando canónico de agente: `mise run gh:agent -- <gh args>`. Materializa `GH_TOKEN` desde OpenBao (`secret/data/host/agent/gh`, propiedad `github_issue_filer_token` C1a por defecto) con el perfil agente forzado, sin keyring y sin pop-up mientras el hijo de sesión 6h (`mise run cluster:bao-session`) esté vivo.
- Nunca `gh` bare ni `--profile human` desde un agente: ambos leen el keyring y cuestan un Allow de KeePassXC por comando. `--profile human` es solo humano interactivo.
- Nunca `gh auth token` (imprime el valor) ni `gh auth status` desde un agente (lee el keyring); el health check agente es `mise run gh:whoami`.
- Nunca `secret-tool lookup` inline por comando; un unlock por shell (`eval "$(mise run bao:auth)"`) y el harness adopta el hijo 6h.
