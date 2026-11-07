# ODD: host-credential-standard — one KeePassXC pop-up, everything else from OpenBao

**Feature:** `host-credential-standard`. **Author:** aner. Branch `fix/keepassxc-bao-secrets-cli` — T0 was authored in a separate session; T1–T6 execute in a fresh session inside this worktree.
Status: Active. Date: 2026-11-05 (Draft → Active when the execution session started T1).
Lane: none (docs + host-side scripts; no cluster manifest, no live cluster touched).
Delivery: single-pr. Forecast ~450 authored lines (standard ~150,
gt-harness.sh ~150, mise tasks ~60, gt-core expansion ~80, podman migration
~20, AGENTS.md + cross-links ~10). Running count: T0 docs-only.

## Objective

Declare and enforce the end state for host CLI credentials: the ONLY
KeePassXC pop-up an agent flow may ever produce is the `openbao root token`
(manually allowed by the human, per operation). Every other token — `gh`,
`gt`, `podman`, whatever comes next — is looked up from OpenBao by the agent
after that one authorization, never from the keyring, never via a second
`secret-tool` pop-up. Reflected in one normative `.md` standard, one
`AGENTS.md` bullet, and a mandatory skill analysis (expand vs create).

## Specs (verbatim, user)

- **S0:** "'gh' usage by an agent me pide pop-up en keepassxc en cada comando.
  Lo mismo con 'gt' usage, el token de keepassxc. ya tuvimos varios worktrees
  y semanas lidiando y fixeando esto, hagamos este worktree el final para
  terminar de declarar el estandard."
- **S1:** "La idea y goal principal: el unico keepassxc pop-up DEBE ser
  siempre el 'openbao root token'. Si PERMITO y ACEPTO, yo como dev
  manualmente, ese pop-up, el agente debe hacer el lookup del token, sea cual
  sea (gt, gh, tea, etc), desde 'bao'/openbao directamente."
- **S2:** "Esto tiene que ir reflejado en un .md standard, y en el AGENTS.md."
- **S3:** "el analisis de una posible creacion de agentic skill y/o expansion
  de una currently present es una tarea obligatoria."
- **S4:** "Empeza este explore y deep-analysis."
- **S5:** "si, si ya tenes todo racionalizado y la ifnormacion necesaria para
  crear el ODD, hacelo. Y commitealo, que yo lo ejecuto en sesion fresca de
  este mismo worktree, NO en esta"

## Framing (load-bearing)

- `gh` reads the keyring on EVERY invocation; each `gh` process is a new
  Secret Service client and KeePassXC 2.7 authorises per D-Bus connection
  (keepassxreboot/keepassxc#7464) — "Allow always" lasts one process. Every
  keyring-backed `gh` command = one pop-up. (`gh-core` SKILL, §Profiles.)
- `gt` is identical: accounts in `hosts.yml`, tokens in the system keyring
  (`gt auth status` shows `forgejo_admin ... keyring`). Every keyring-backed
  `gt` command = one pop-up. (`gt-core` SKILL, Hard Rules.)
- An empty agent profile + `GH_HOST` set is NOT isolation: `gh` falls back to
  the OS keyring and acts as the human account while `gh auth status` reports
  "not logged in" (gh 2.102.0, standard §1).
- The `gh` OpenBao path ALREADY exists (`gh-harness.sh --credential
  c1/c1a/c3` → `GH_TOKEN` env + agent profile forced; `mise run gh:agent`).
  Gap is enforcement, not tooling.
- The `gt` OpenBao path does NOT exist: `scripts/gt-forgejo.sh` injects only
  names (`--host/--user/-R`), never materializes a secret. Env-only
  `GITEA_TOKEN + GITEA_CLI_HOST` is verified (gt 0.2.0, resolves
  `gitea/tea#1149`) but no wrapper reads it from OpenBao. This is the main
  pain (S0).
- `mise/tasks/cluster/podman-login-forgejo` violates the goal directly:
  `secret-tool lookup Title "forgejo podman PAT"` = a second illegitimate
  pop-up (S1).
- `mise/tasks/cluster/bao-auth` (`secret-tool lookup Title 'openbao root
  token'`) is the SOLE legitimate pop-up.

## Decision

No new heavy skill. One normative standard + `gt` parity with `gh`:

1. New SSOT `docs/conventions/host-credential-standard.md` (S2); `gh`/`gt`/
   `podman` docs reference it, never duplicate it.
2. `scripts/gt-harness.sh` + `mise run gt:agent` mirroring `gh-harness.sh`
   (S1): `bao kv get → GITEA_TOKEN + GITEA_CLI_HOST`, env-only, exactly one
   credential in play, `gt auth token` forbidden.
3. Expand `gt-core` + `gt-agent-skills.md` with the materialized path (S3);
   if a skill is wanted at all, a thin `host-credential-broker` router only.

## Design (per-CLI routes, for T1–T5)

| Consumer | After this feature | Via |
| :--- | :--- | :--- |
| human `gh` interactive | keyring OR OpenBao → env (human choice) | `gh` + human profile |
| agent `gh` | OpenBao → `GH_TOKEN`, agent profile forced, never keyring | `mise run gh:agent` / `gh-harness.sh --credential` |
| agent `gt` | OpenBao → `GITEA_TOKEN` + `GITEA_CLI_HOST`, env-only, never keyring | NEW `mise run gt:agent` / `gt-harness.sh` |
| `podman login` | OpenBao → stdin, no `secret-tool` | migrated `podman-login-forgejo` |
| `bao` root | sole `secret-tool` pop-up, per-op human auth, never `export`-persisted | `mise run bao:auth` / inline substitution |

## Tasks

- T0 — this ODD document + Engram mirror + commit (S4, S5) · Route: inline · Status: done · Commit: `2cd80f10`
- T1 — `docs/conventions/host-credential-standard.md`: the normative rule, per-CLI routes, authorization boundaries, forbidden list, host-plane seeding, verify-by-effect (S1, S2) · Route: inline · Status: done · Commit: `78bd1625`
- T2 — `scripts/gt-harness.sh` + `mise run gt:agent` / `gt:doctor` (parity with `gh-harness.sh`: OpenBao → env, preflight refusals, names-only output) (S1) · Route: inline · Status: done · Commit: (this commit)
- T3 — expand `gt-core` SKILL + `docs/guides/gt-agent-skills.md` with the materialized path; reference the standard, duplicate nothing (S1, S3) · Route: inline · Status: done · Commit: (this commit)
- T4 — migrate `podman-login-forgejo` from `secret-tool` to OpenBao (S1) · Route: inline · Status: done · Commit: (this commit)
- T5 — `AGENTS.md` one-popup bullet + cross-links from the `gh`/`gt`/registry docs to the standard (S2) · Route: inline · Status: done · Commit: (this commit)
- T6 — verification: `shellcheck` both harnesses, `gh:whoami` + `gt:doctor`, harness refusal paths, `check-base-integrity.sh --all` green, human-gated live pop-up count test (exactly one, then zero) (S1) · Route: inline · Status: blocked on the human (live pop-up count test needs one authorized `bao:auth` plus the OpenBao port-forward; every automated check below is green)

### T1 detail

Sections: the rule (S1 verbatim) → per-CLI route table (§Design) →
authorization boundaries (per-op root-token auth; `BAO_TOKEN="$(...)"` inline
per command; `eval`/`export` never survives; `~/.vault-token` forbidden) →
forbidden list (`secret-tool` for anything but the root token; keyring reads
by agents; `gh auth token`; `gt auth token`; tokens in argv/stdout/logs/PRs/
Engram) → verify-by-effect. Reference, don't copy, from: `github-cli-standard
§1–§2`, `forgejo-token-lifecycle` (env-only, mint-use-DELETE),
`human-vs-agentic-responsibility-matrix` (ceremony vs plumbing).

### T2 detail

Mirror `scripts/gh-harness.sh` conventions: header SSOT comment,
`set -euo pipefail`, names-only errors. Preflights: refuse env token +
human-profile mix; refuse run when the profile owns no entry (no silent
keyring fallback); refuse double materialization (exactly one credential).
Subcommands minimum: `doctor`/`status` (names only) + `run` (exec `gt` with
the injected env). Never print, persist, or wrap `gt auth token`.

### T6 detail (human-gated)

The fresh session may NOT mint tokens or touch the vault to "verify". Live
proof needs the human: (1) human authorizes `bao:auth` once (one pop-up);
(2) agent runs `gh:agent -- api user` + `gt:agent issue list --limit 1`;
(3) human confirms pop-up count (exactly one total, then zero). Record the
confirmation + date in this file's Log before closing T6.

## Delegation mandate (size-routed, repo gate)

Each task touches ≤2 areas and is one behavior unit → **direct inline** in
the fresh session. No mapping trigger (evidence below already gathered by the
authoring session; fresh session does at most one spot check, no scout).
Writer trigger never fires (no task spans 2+ non-trivial source files; T2's
task shim is mechanical). If the fresh session finds a task is actually
multi-file non-trivial, it re-routes that task to one bounded writer with
narrow Allowed edit surfaces and records it here — executing past a fired
trigger inline is a routing defect even if the work succeeds.

## Acceptance criteria

- Agent `gh`/`gt` calls never touch the keyring: harness + OpenBao env only.
- At most one KeePassXC pop-up per session (root token, explicitly
  authorized); zero pop-ups after `BAO_TOKEN` is set.
- `podman:login` reads from OpenBao; no `secret-tool` outside `bao:auth`.
- `gt:agent` exists with `gh:agent` parity; `gt-core` documents it; the
  standard references both; no duplicated doctrine.
- `AGENTS.md` carries the one-popup rule.
- Checks: `shellcheck` green on both harnesses; `mise run gh:whoami` +
  `gt doctor` green; `check-base-integrity.sh --base forgejo/main --all`
  green before push; T6 human confirmation recorded.

## Constraints

- Secrets: SOPS + Teller; never print MATERIAL; FORMA readable
  (`secrets/contract.yaml`, `ExternalSecret` refs); live `Secret` `.data`
  never dereferenced; root token per explicit operation only, never on disk.
- Signed commits: `git commit -S -s`; no AI `Co-Authored-By` trailers.
- `forgejo` canonical; feature work + PRs via `gt` PR only (`wt merge`
  forbidden); mirrors never receive feature branches.
- Stay in this worktree; principal checkout untouched; human owns
  `wt remove`; clear any branch marker when done.
- `scripts/check-base-integrity.sh --base forgejo/main --all` before push
  (+ `check-adr.sh` if `docs/adr/` changed).
- This doc + mirror update after every task transition; hashes recorded as
  evidence; no TDD inventing — TDD is OFF (see below).

## Evidence (route declaration, read-only, gathered by authoring session)

- `.agents/skills/gh-core/SKILL.md` — per-process keyring reads; per-D-Bus
  auth; empty-profile fallback; OpenBao agent path.
- `docs/conventions/github-cli-standard.md` §1–§2 — profiles, classes,
  failure-domain rule, preflight refusals.
- `scripts/gh-harness.sh` — `materialize_agent_credential`, preflight, `run`.
- `mise/tasks/system/gh-agent` — agent shim (default `c1a`).
- `.agents/skills/gt-core/SKILL.md` — keyring model; env-only
  `GITEA_TOKEN + GITEA_CLI_HOST`; `gt auth token` forbidden.
- `scripts/gt-forgejo.sh` — names-only injection; never mints/prints/reads.
- `docs/conventions/forgejo-token-lifecycle.md` — env-only verified
  2026-10-30; mint-use-DELETE; pre-approved matrix.
- `docs/guides/gt-agent-skills.md` — normative `gt` rules + runbook.
- `mise/tasks/cluster/bao-auth` — sole legitimate `secret-tool` lookup.
- `mise/tasks/cluster/podman-login-forgejo` — direct `secret-tool` violation.
- `.agents/skills/bao-operator/SKILL.md` — per-command inline substitution;
  `~/.vault-token` forbidden; mount-flag reads.
- `docs/guides/human-vs-agentic-responsibility-matrix.md` — ceremony vs
  plumbing; per-op authorization.
- `.agents/skills/forgejo-token-ceremony/SKILL.md` — human mints, agent
  plumbs; gates.

## TDD

OFF. Source: no TDD config or unit runner for shell/docs in this repo
(`tests/` holds smoke/validation manifests, not script unit tests). Mode and
runner problem: none to resolve — ordinary functional checks apply, and the
fresh session must NOT invent a test harness. Verification per task: focused
`shellcheck` + harness `whoami`/`doctor` runs; T6 runs the full local
pre-merge loop documentation (`check-base-integrity.sh --all`) once. Forward
unchanged to any delegate: TDD off, shellcheck + harness runs.

## Log

- L1 (verbatim, user, 2026-11-05): "'gh' usage by an agent me pide
  pop-up en keepassxc en cada comando. Lo mismo con 'gt' usage, el token de
  keepassxc. ya tuvimos varios worktrees y semanas lidiando y fixeando esto,
  hagamos este worktree el final para terminar de declarar el estandard. La
  idea y goal principal: el unico keepassxc pop-up DEBE ser siempre el
  'openbao root token'. Si PERMITO y ACEPTO, yo como dev manualmente, ese
  pop-up, el agente debe hacer el lookup del token, sea cual sea (gt, gh,
  tea, etc), desde 'bao'/openbao directamente. Esto tiene que ir reflejado
  en un .md standard, y en el AGENTS.md. el analisis de una posible creacion
  de agentic skill y/o expansion de una currently present es una tarea
  obligatoria. Empeza este explore y deep-analysis."
- L2 (verbatim, user, 2026-11-05): "si, si ya tenes todo racionalizado y
  la ifnormacion necesaria para crear el ODD, hacelo. Y commitealo, que yo lo
  ejecuto en sesion fresca de este mismo worktree, NO en esta"
- L3 (authoring session, 2026-11-05): explore + deep-analysis delivered in
  chat (mapping table per CLI, skill verdict: expand `gt-core`, no new heavy
  skill). T0: this document created and committed on this branch — which
  already holds prior keepassxc work (27 commits / ~1698 lines vs main at T0
  time, so this doc is NOT the branch's first commit); the fresh session
  reconciles what already exists before writing anything. Engram mirror
  under `odd/host-credential-standard/tasks` (holds the T0 commit hash).
  T1–T6 + T6 human-gated live test await the fresh session.
- L4 (execution session, 2026-11-05): reconciliation before writing. The branch
  holds only the T0 commit against `forgejo/main` (2 commits, 375 authored
  lines), so nothing from T1–T6 existed: the standard, `gt-harness.sh`,
  `gt:agent`/`gt:doctor` were all absent. T0's plan shape failed
  `scripts/check-odd-plan.sh` (no `Status:`/`Branch ` header line, `- **L1**`
  instead of `- L1`); fixed in the T1 commit — the plan now PASSes. Route
  stayed inline as declared (each task ≤2 areas, one behaviour unit); no
  handoff envelopes exist because no task was delegated.
- L5 (T1, 2026-11-05): `docs/conventions/host-credential-standard.md` written
  (S1, S2). Carries the S1 quote verbatim, the per-CLI route table, the
  authorization boundaries (per-operation root token, env-only transport,
  on-demand `bao:auth`, exactly one credential in play), the forbidden list,
  host-plane seeding outside the ESO contract, and pop-up accounting as the
  acceptance test. `check-vocabulary.sh` clean (0 NEW). Commit `78bd1625`.
- L6 (T2, 2026-11-05): `scripts/gt-harness.sh` + `mise/tasks/system/gt-agent`
  + `mise/tasks/system/gt-doctor` + `mise.toml` registrations. Design: the
  harness owns the credential plane and `exec`s `scripts/gt-forgejo.sh`, which
  keeps owning the context plane (`--host/--user/-R`); `GITEA_CLI_HOST`/
  `GITEA_CLI_USER` are exported so the two planes cannot disagree and
  gt-forgejo's injection stays suppressed (no duplicated flags).
  Verified without the vault, against a local mock OpenBao on `:8200`:
  the record is fetched at `/v1/secret/data/host/agent/gt` (the KV v2 API
  path, so `-mount=secret` + the explicit `data/` segment is correct — probe
  evidence below), `gt auth status` then reports the `environment` credential
  as active and the keyring account as inactive (proof by effect that the env
  token replaces the stored one), and the token value never appears in output
  (grep count 0). Refusal paths proven, each exit 2 with a names-only message:
  `run` with `BAO_TOKEN` unset, inherited `GITEA_TOKEN` under the default
  source, `--credential env` without a token, `run auth token`,
  `run auth login`, unknown `--credential` value. `shellcheck` clean.
- L7 (side finding, out of scope, 2026-11-05): OpenBao 2.7.1 `kv get` uses
  `-mount` only for the mounts lookup and takes the key verbatim as the API
  path (probed against a mock server: `-mount=secret k8s/atuin/atuin` requests
  `/v1/k8s/atuin/atuin`, while `-mount=secret secret/data/host/agent/gt`
  requests `/v1/secret/data/host/agent/gt`). `mise run bao:audit --live` builds
  `-mount=X <path>` with a mount-relative path, so it would report every
  record as `live-missing-record`. Pre-existing, unrelated to this feature —
  recorded here for a follow-up task, not fixed in this branch.
- L8 (T3, 2026-11-05): the skill analysis S3 asked for landed as an
  expansion, not a new skill. `.agents/skills/gt-core/SKILL.md` (0.1.0 →
  0.2.0) gains the "credential comes from OpenBao, never the keyring" Hard
  Rule, two Decision-Gate rows (`gt:agent`, `gt:doctor`), the two-layer form
  of Execution Step §10, and the standard + harness in References.
  `docs/guides/gt-agent-skills.md` gains the agent paragraph in §2, the
  credential-plane row in §5, `mise run gt:doctor` in the runbook, two
  troubleshooting rows, and the same references. No new skill: the router
  case (a `host-credential-broker` skill) would have had nothing to route to
  that the standard does not already own, and two CLIs do not justify a third
  layer. Nothing is duplicated from the standard — both files link it.
- L9 (T4, 2026-11-05): `mise/tasks/cluster/podman-login-forgejo` migrated off
  `secret-tool`: the registry PAT now comes from OpenBao
  `secret/data/host/agent/gt` property `forgejo_registry_token` and reaches
  `podman login --password-stdin` without touching the keyring. Proven against
  the mock OpenBao on `:8200`: read at `/v1/secret/data/host/agent/gt`, refusal
  with `BAO_TOKEN` unset (exit 2) and with a missing property (exit 2), and the
  happy path pipes the PAT into podman (which then fails only because the
  target registry `127.0.0.1:1` is unreachable — the auth attempt is the
  proof). `shellcheck` clean. `secret-tool` now survives in exactly one
  place, `mise run bao:auth`; the `forgejo-registry` skill's re-login bullet
  and the mise task description were corrected to match.
- L10 (T5, 2026-11-05): `AGENTS.md` (repo root) gains the "Host credentials:
  one pop-up, and it is always the root token" constraint — the three agent
  entry points, the keyring ban, the two `auth token` bans, the
  `secret-tool`-outside-`bao:auth` ban — plus one line in the Gt-forgejo
  access (S11) block pointing at `mise run gt:agent` and `gt:doctor`.
  `docs/conventions/github-cli-standard.md` links the standard from §1 (its
  own keyring rule is now explicitly an application of the general one) and
  from References; `docs/guides/gt-agent-skills.md` and the `gt-core` skill
  were linked in T3. No document restates the rule.
- L11 (T6, 2026-11-05): automated checks, all observed.
  `shellcheck scripts/gh-harness.sh scripts/gt-harness.sh
  mise/tasks/system/gh-agent mise/tasks/system/gt-agent
  mise/tasks/system/gt-doctor mise/tasks/cluster/podman-login-forgejo
  mise/tasks/cluster/bao-auth` → exit 0. `mise run gh:whoami` → exit 0,
  `aner-dev` on github.com, keyring, no value printed. `mise run gt:doctor` →
  credential plane green; `:443` health red (`code=000`, curl exit 28 — the
  front door is down in the ongoing gateway incident, not this change) and
  `gt doctor`'s own instance check red for the same reason; `gt doctor`
  reported `Config ok`, `Account skipped while the instance does not answer`.
  `scripts/check-base-integrity.sh --base forgejo/main --all` → PASS (ancestry
  and tree drift; head 7 commits ahead, 0 behind, no file overlap).
  `scripts/check-odd-plan.sh` → PASS. `scripts/check-vocabulary.sh` → 0 NEW.
  Refusal paths re-proven: `run` with `BAO_TOKEN` unset, inherited
  `GITEA_TOKEN`, `--credential env` without a token, `run auth token`,
  `run auth login` — all exit 2, names only. Materialized run re-proven
  against the mock OpenBao: `gt auth status` reports the `environment`
  credential active, keyring account inactive, token value absent from output.
- L12 (independent verification, 2026-11-05): `gentle-ai-verify` reviewed the
  diff read-only (Risk item 2 — credential handling). Verdict: S1, S2, S3 met;
  secret hygiene clean; OpenBao read form correct; route table matches the
  implementation; all commits signed. One should-fix, which I confirmed by
  measurement and fixed in `86634c9f`: `gt:doctor` promised "no pop-up" while
  delegating to `gt auth status`, which resolves every stored credential
  (measured with an unreachable D-Bus bus: every keyring account reports
  `credential unavailable`, even when `GITEA_TOKEN` covers the target
  instance). Doctor now owns its context plane (health probe + `gt doctor`,
  which resolves no credential) and says out loud that account enumeration is
  a human command; the standard, `gt-core` and `gt-agent-skills` were
  corrected to stop recommending `gt auth status` to agents. Two nits: the
  over-broad auth guard is fixed (`run auth --help` passes the guard and then
  still needs a credential, as `run` always does); the record path/property
  literals repeat in five files and stay as-is — the standard's §6 table is
  the single documented source and each other copy sits next to the code that
  must fail closed, so a rename is a five-file change by design, not rot.
- L13 (delivery, 2026-11-05): strategy `single-pr` as declared. Real slice
  against `forgejo/main`: 7 commits, 904 insertions / 21 deletions across 12
  files (T0 doc + T1-T6). The post-commit hook reports ~2400 lines over ~33
  commits because it measures against the **local** `main`, which is a stale
  mirror (it sits at PR #297 while `forgejo/main` has #301/#302 and later);
  the authoritative base is `forgejo/main`, and the branch is 0 behind it.
  Nothing is pushed and no PR is open: both are the human's decision.
- L14 (T6 open item, 2026-11-05): the live pop-up count test cannot run from
  this session and was not faked. Two preconditions are outside the agent's
  authority: (a) the human authorizes `bao:auth` once — that is the single
  legitimate pop-up — and (b) the OpenBao port-forward to `127.0.0.1:8200` is
  up (no listener at the time of writing). Then: `mise run gh:agent -- api
  user` and `mise run gt:agent -- issue list --limit 1`, and the human
  confirms the pop-up count (exactly one total, then zero). Also pending on
  the human, and the only operational risk this branch introduces: seeding
  `secret/data/host/agent/gt` with `forgejo_admin_token` and
  `forgejo_registry_token`. Until it exists, `mise run gt:agent` and
  `mise run podman:login` refuse (they no longer read the keyring), so the
  record is a prerequisite for using either task after merge.
- L15 (transport fix + CI incident, 2026-11-06): the stacked feat's live round found that OpenBao CLI 2.7.1 preflights `sys/internal/ui/mounts` on `bao kv get -mount=secret` even as root (403), so both `gt-harness.sh` call sites now use `bao read -format=json` (`baa8d1bb`, shellcheck clean; the `.data.data` jq shape is unchanged and was proven live). Live verification green from this worktree: `gt:doctor` → record reachable, `forgejo_admin_token` present, `:443` reachable, Gitea 17.0.1. Pushed (fast-forward `7bcfc394..baa8d1bb`) and PR `forgejo_admin/athanor#307` opened (`type:bug`, template body). CI run 564: ALL 13 jobs fail in 1-3s at the checkout step — the runner cannot `git clone https://forgejo.athanor.local/…` (`could not read Username`, exit 128). Same on the unrelated docs PR #303, so this is a runner-auth incident, not branch content (nothing here touches workflows or runner config). One `ci-rerun-failed --attempt 1 --live` re-triggered failed-only and died identically at the same step → attempt budget (2) exhausted, no 3rd attempt. BLOCKED on the human: repair the runner's checkout credential, then order a fresh re-run (new attempt 1). Parent merge and the whole feat FASE 3 (rebase, 5 slices, chain) wait behind this.
