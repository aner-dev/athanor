# ODD Task: GitHub CLI harness — 100% CLI, agent-first, credential classes

**Feature:** `gh-cli-harness`
**Branch:** `feat/gh-cli-harness` — the human creates the worktree (`wt switch --create feat/gh-cli-harness`) from `main` at or after this file's commit; execution happens in a fresh session inside it.
**Status:** Executed — T1, T2, T3, T8, T9 done; T4-T5 delivered as documents, T6a shipped, T6b planned and blocked (see L11)
**Author:** aner

## Objective

Make every GitHub interaction reachable through `gh` by CLI and by agents: open
upstream issues to a standard, read notifications into the cluster ntfy
pipeline, manage the portfolio mirror, and cover the remaining core GitHub
surface — with a credential topology split by blast radius, no web-UI step, and
one normative document plus executable skills.

## Specs (verbatim, user)

- **S1:** "el manejo de tokens y PATs en github se me hace muy cumbersome. Al
  igual que con forgejo selfhosted, preferiría hacer todo mediante cli, tener
  estandares y manuales/guides para que los agentes abran issues y demas
  interacciones necesarias."
- **S2:** "el objetivo es arquitectonico y ambiguo. Me da igual la 'topologia'
  de tokens. Esas 'mecanicas' las tenes que decidir vos. El 'core intent' es
  poder manejar TODO mediante la CLI y por agentes. Abrir issues en repos
  externos siguiendo estandares y mejores practices, leer notifiaciones e
  integrarlas con mi ntfy alerts pipeline del cluster, y demas funcionalidades
  'core' de github que no estoy teniendo en cuenta. Forgejo selfhosted es mi
  'main' origin, github es un mirror para conseguir trabajo solamente."
- **S3:** "Quiero diseñar el mejor setup posible y long-term focused, no un
  'pequeño fix o workaround'."
- **S4:** "Unificar en .agents/skills/."

## Framing (load-bearing)

GitHub is **not** an origin in this repo. Verified in-repo:

- `git remote -v`: `forgejo` is canonical (SSH, `forgejo.athanor.local:2222`);
  `github` (`aner/homelab`), `github-backup` (`aner-dev/homelab`) and `origin`
  (Codeberg) are mirrors/backups.
- `docs/guides/ci/renovate-bot-rationale.md:7-27`: canonical remote is `forgejo`,
  CI lives in `.forgejo/workflows/`, no `.github/workflows`; Dependabot is
  "optional for github mirror only".

Therefore the three roles GitHub serves here are: **portfolio showcase**,
**upstream issue tracker**, **notification source**. The harness is scoped to
those, and must never push feature work or open PRs against a mirror.

## Decision (credential mechanics — owned by the agent, per S2)

One broad classic PAT is the root debt. Split by blast radius:

| Class | Credential | Role | Storage | TTL |
| :--- | :--- | :--- | :--- | :--- |
| **C1 human** | OAuth (`gh auth login`) | daily interactive use; issues on **external** repos (a GitHub App is not installed there) | credential store (keyring) | native rotation |
| **C2 machine** | **GitHub App** installation token | automation on own repos: labels, releases, PR automation, mirror metadata | OpenBao → env | ~1h, auto-rotated |
| **C3 exception** | classic PAT, `notifications` scope **only** | Notifications API (fine-grained returns a documented 403; diagnosed by `github_pat_` vs `ghp_` prefix) | OpenBao → env | 90d + expiry-header check |

Why C1 and C3 survive C2: a GitHub App **cannot** open issues on third-party
repos and **cannot** read a user's notifications. The current broad `GH_TOKEN`
classic PAT is retired to the C3 scope only.

Official backing (researched 2026, sources in Log L4): `GH_TOKEN` >
`GITHUB_TOKEN` precedence; `GH_CONFIG_DIR` isolates profiles; GitHub recommends
fine-grained PATs over classic, classic only where fine-grained lacks the API;
GitHub App for long-lived org automation; env-var tokens are visible in
`/proc/<pid>/environ` and to child processes, weaker than the credential store;
`gh auth token` prints the value and is forbidden.

## Design

### B. Profile isolation (the current footgun)

- Canonical `GH_CONFIG_DIR=/home/aner/.config/gh` (Engram #530: the sandbox
  overrides `XDG_CONFIG_HOME`, so bare `gh` sees zero logins).
- A separate agent profile dir (`~/.config/gh-agent/`) with its own
  `hosts.yml` so an agent token never sees the human login and vice versa.
- Hard rules: never `gh auth token`; never `gh auth login --with-token` over the
  human store; never hand-edit `hosts.yml`; never a token in argv/stdout/
  transcripts/Engram.
- `scripts/gh-harness.sh` mirrors the `scripts/tea-forgejo.sh` SSOT+PATH-shim
  pattern, but with **no port-forward**: it fixes `GH_CONFIG_DIR`, validates
  `GH_HOST`, redacts errors, and exposes high-level subcommands.

### C. Core capability map (inventory for the standard)

| Domain | Command | Use here |
| :--- | :--- | :--- |
| Issues | `gh issue create/list/comment/edit/close` | upstream tracker |
| Notifications | `gh api notifications` (no native subcommand) | ntfy pipeline |
| Repo/metadata | `gh repo view/edit`, `gh api` | portfolio description/topics |
| Releases / Gists | `gh release`, `gh gist` | portfolio, snippets |
| Search | `gh search issues/repos/code/prs` | upstream triage |
| Actions | `gh run/workflow/cache/attestation` | only if mirror CI is ever enabled |
| Security | `gh api dependabot|code-scanning|secret-scanning` | mirror hygiene |
| Discussions | `gh api graphql` | community support |
| Agent tasks | `gh agent-task create` (preview) | delegation |
| **`gh api`** | universal escape hatch | everything not covered above |

The harness does **not** wrap every command; it gives the pattern, guardrails,
and `gh api` as the universal fallback.

### D. Notifications → ntfy

Already designed in the ntfy tracker (Engram #640/#646). Treat it as a
**consumer** of the harness, not part of it: CronJob → `gh api notifications`
with C3 → ntfy topic. To formalize: dedupe by `thread id` + `updated_at`, plus
the token expiry-header check.

### E. Issue standard (the explicit ask)

`docs/conventions/github-issue-standard.md` must define:

- Body format: Summary, Environment, Reproduction, Expected, Actual, Additional
  Context (already the `gh-ops` format).
- **Gating**: draft → explicit confirmation of repo + title + body → publish.
  Never auto-publish.
- Identity verification from the returned URL: renames redirect silently
  (`sst/opencode` lands on `anomalyco/opencode`, issue #56102). If the URL owner
  differs from `--repo`, record the real home.
- Templates per type (bug / feature / upstream-request).
- Language: English for external repos; Spanish when the target context is.

### F. Skill layout (unified root, per S4)

```
.agents/skills/
  gh-core/SKILL.md           # auth, GH_CONFIG_DIR, profiles, gh api, redaction
  gh-issues/SKILL.md         # issue flow + standard + gating
  gh-notifications/SKILL.md  # poller + ntfy integration
  (gh-ops is folded into gh-core; no separate root entry remains)
```

## Tasks

| ID | Task | Specs | Route | Commit |
| :--- | :--- | :--- | :--- | :--- |
| **T1** | `docs/conventions/github-cli-standard.md` (normative) | S1,S2,S3 | delegated writer -> inline fallback | `docs(gh): add GitHub CLI standard` (`7f95952`) |
| **T2** | `scripts/gh-harness.sh` + mise tasks `gh:whoami`, `gh:issue:new`, `gh:notify:poll` | S1,S2 | delegated writer -> inline fallback | `feat(gh): add gh-harness wrapper and mise tasks` (`0ccbb22`) |
| **T3** | Skills `gh-core`, `gh-issues`, `gh-notifications`; fold `gh-ops` | S1,S2,S4 | delegated writer -> inline fallback | `docs(gh): add gh-core, gh-issues, gh-notifications skills` (`4c50021`) |
| **T4** | Provision GitHub App + rotation runbook (fine-grained fallback documented) | S2,S3 | inline | `docs(gh): document credential provisioning and rotation` |
| **T5** | `odd/tasks/github-token-broker.md` — twin of `forgejo-token-broker` | S2,S3 | inline | `docs(odd): add github-token-broker task` |
| **T6a** | Host lane: `notify-push` in the harness + `gh:notify:push` mise task → ntfy | S2 | delegated writer -> inline fallback | `feat(gh): push polled notifications to the ntfy topic` (`7244b84`) |
| **T6b** | In-cluster CronJob: `src/gh-notify-poller/` (ADR-074 lane) + `apps/gh-notify-poller/` | S2 | delegated writer | `feat(gh): add notifications-to-ntfy poller` (planned, blocked — see L11) |
| **T7** | Migrate `tea-core`/`tea-pr-workflow` from `.opencode/skills/` to `.agents/skills/` | S4 | inline | `docs(skills): unify skill root under .agents/skills` |
| **T8** | ADR: "GitHub = mirror/portfolio, credential per blast radius" | S2,S3 | inline | `docs(adr): add GitHub credential-class ADR` (`796955d`) |
| **T9** | **C1a**: the agent's own issue-filer credential in OpenBao; agent path never reads the keyring | S1,S2 | delegated writer -> inline fallback | `feat(gh): materialize the agent credential from OpenBao` (`2ac1d2d6`), `docs(gh): add the C1a agent credential class and the failure-domain rule` (`b4aafb3e`), `docs(gh): document the C1a provisioning, verification and rotation` (`8fda3f75`), `docs(adr): amend ADR-100 for the C1a class and the failure-domain rule` (`d2a40e34`), `docs(gh): update the skills for the C1a agent path` (`e442c4b0`) |

### T1 detail — `docs/conventions/github-cli-standard.md`

Mirror the shape of `docs/guides/tea-agent-skills.md` (normative core, numbered
sections, re-verification runbook). Content:

1. Profile isolation: canonical `GH_CONFIG_DIR`, agent profile dir, the sandbox
   `XDG_CONFIG_HOME` footgun (Engram #530).
2. Credential classes C1/C2/C3 with the use-case matrix and `GH_TOKEN` >
   `GITHUB_TOKEN` precedence.
3. Redaction rules and the forbidden list (`gh auth token`, `--with-token` over
   the human store, hand-edited `hosts.yml`, tokens in argv/stdout/Engram).
4. Mirror-only remotes and the never-push rule for `github`/`github-backup`/
   `origin`.
5. Core capability map (§C) with `gh api` as the escape hatch.
6. Re-verification runbook: `gh --version`, `mise which gh`, `gh auth status`
   (names only), host check.

### T2 detail — `scripts/gh-harness.sh` + mise tasks

- Wrapper mirrors `scripts/tea-forgejo.sh` conventions: header comment as SSOT
  rationale, `set -euo pipefail`, no token echoed, errors name files/subcommands
  never contents.
- Defaults `GH_CONFIG_DIR="${GH_CONFIG_DIR:-$HOME/.config/gh}"`, refuses to run
  when `GH_TOKEN`/`GITHUB_TOKEN` is set AND the target profile is the human one
  (prevents accidental cross-profile use); `GH_HOST` validated against an
  allowlist (`github.com`).
- Subcommands: `whoami` (auth status, names only), `issue-new` (delegates to the
  gated flow), `notify-poll` (C3, dedupe).
- mise tasks follow the `file = "..."` pattern (`mise.toml:169`
  `podman:login` → `mise/tasks/cluster/podman-login-forgejo`); new task files
  under `mise/tasks/system/` or `mise/tasks/cluster/` per existing layout.
- Check: `shellcheck scripts/gh-harness.sh`, `mise run gh:whoami` resolves.

### T3 detail — skills

- Frontmatter mirrors `forgejo-registry/SKILL.md` (name + long `description: >`
  with trigger list + `license: Apache-2.0`).
- `gh-core`: auth, profile selection, `gh api`, redaction, forbidden list.
- `gh-issues`: the §E standard, gating, identity verification, templates.
- `gh-notifications`: C3 scope, poller shape, dedupe, ntfy topic contract.
- Fold `gh-ops` content into `gh-core`; delete `.agents/skills/gh-ops/`.

## Delegation mandate (repo hard gate)

This task mandates full delegation for T1–T3, T6. Coordinator synthesizes and
does not edit before the evidence below is confirmed by scouts. Evidence is
already gathered (see `## Evidence`); a fresh session re-confirms with one
`gentle-ai-explore` scout before the first write, then hands off to
`gentle-ai-worker` per task with narrow Allowed edit surfaces:

- T1: `docs/conventions/github-cli-standard.md`
- T2: `scripts/gh-harness.sh`, `mise.toml`, `mise/tasks/**`
- T3: `.agents/skills/gh-core/**`, `.agents/skills/gh-issues/**`,
  `.agents/skills/gh-notifications/**`, `.agents/skills/gh-ops/**`
- T6: `apps/gh-notify-poller/**` (or the ntfy tracker's declared path)

Never `.`, never the repo root, never absolute paths. T4, T5, T7, T8 are inline
(single-file docs).

## Acceptance criteria

- A new upstream issue and a notification poll each run with one mise task, no
  UI, no token in stdout/argv/git history/Engram.
- The standard names the credential class per use case and forbids the broad
  classic PAT as a daily driver.
- The skills document the flow well enough for an agent to run it unattended.
- After T3, `gh-ops` no longer exists as a separate root entry.
- Checks: `shellcheck scripts/gh-harness.sh` green; skill frontmatter parses;
  `mise run gh:whoami` resolves; `gh auth status` shows names only.

## Constraints

- Never print, paste or commit a token; verify by effect, not by reading.
- Remotes: never push feature work or open PRs against `github`,
  `github-backup`, `origin`.
- Repo artifacts in English; Spanish only when the target context is Spanish.
- Do not toggle RDD; follow the repo's existing delivery policy.

## Evidence (route declaration, read-only, before any edit)

- `git remote -v` — `forgejo` canonical; `github`, `github-backup`, `origin` mirrors.
- `.agents/skills/gh-ops/SKILL.md` — existing boundary (GH_CONFIG_DIR, mirror PAT, Notifications classic-only).
- `docs/guides/tea-agent-skills.md` — normative-doc pattern to mirror.
- `scripts/tea-forgejo.sh` — wrapper SSOT + PATH-shim pattern to mirror.
- `.opencode/skills/tea-core/SKILL.md`, `.opencode/skills/tea-pr-workflow/SKILL.md` — skill pattern.
- `.agents/skills/forgejo-registry/SKILL.md` — skill frontmatter pattern.
- `mise.toml:169` `podman:login` (`file = ...`) — mise task pattern.
- `docs/guides/ci/renovate-bot-rationale.md:7-27` — GitHub is portfolio mirror; no `.github/workflows`.
- Engram: #530 (GH_CONFIG_DIR), #647 (gh auth saga, gh-ops), #646/#640 (notifications classic-PAT poller), #840/#855 (Forgejo token broker twin), #458/ADR-075 (no GitHub MCP).

## Log

### L15 (Zero-pop-up doctrine: no `gh` command reads the keyring)
The human's instruction: the per-interaction access dialog must go, **no
matter what**. The question was whether switching to OpenBao achieves it.

**Answer: yes for `gh`, and the switch alone is not enough.** Two separate
readers pop, and both have to be closed:

| Reader | Pops because | Closed by |
| :--- | :--- | :--- |
| `gh` (C1, keyring) | `gh` reads the keyring per process; KeePassXC 2.7 authorises per D-Bus connection | materialise C1 from OpenBao (`--credential c1`) — implemented in `8f4f7356` |
| `secret-tool` (the OpenBao root token) | same mechanism, same cause | the vault-side change (exposure + confirmation), owned by the sysadmin repo |

**Two facts found while verifying, both by effect, not by inference:**

1. **The keyring path is fragile, not merely noisy.** With the vault closed,
   the Secret Service exposes nothing: `secret-tool search --all` returns
   empty, `secret-tool lookup service gh:github.com username aner-dev`
   returns 0 bytes, and `gh api user` fails with
   `{"message": "Requires authentication"}` (2026-10-19). A credential that
   daily tooling depends on must not live behind a GUI unlock.
2. **The pop-up-free direct-CLI path is not mounted yet.**
   `~/.config/keepassxc/cli.keyx` (ADR-006) **does not exist**, and the
   database still requires a password: `keepassxc-cli ls … --key-file …`
   prints "Enter password to unlock". So "read the vault without D-Bus"
   needs the key-file setup, not just a flag.

**What shipped in this branch**

| Change | Commit |
| :--- | :--- |
| harness: class **`c1`** — the human's credential is materialisable from OpenBao like the others, so the human's `gh` never reads the keyring | `8f4f7356` |
| standard §1: the rule is now **"no `gh` command reads the OS keyring"**, with the fragility evidence | `b4aafb3e` + this entry's commit |
| standard §2: C1's home is "keyring **or** OpenBao → env"; the failure-domain table says the same | idem |
| runbook: C1 has **two homes** (the `gh auth login` copy and the OpenBao copy), one mint / two writes | idem |
| skill `gh-core`: the rule, the `--credential c1` path, and the "Requires authentication" troubleshooting row | idem |

**What did NOT ship here, and why**

- **The vault configuration** (which group is exposed to the Secret Service,
  and whether access confirmation is off) is a `~/sysadmin` decision: the
  `keepassxc.ini` is **chezmoi-managed** there, and the exposure is a GUI +
  database action. The sysadmin session owns it.
- **The OpenBao host record** (`secret/data/host/agent/gh` with
  `github_human_token`, `github_issue_filer_token`,
  `github_notifications_token`) does not exist yet. Writing it needs the
  operator ceremony and the record shape, which lands with
  `feat/secrets-payload-contract`.
- **C1a's scope** is still unproven (see L14).

**The remaining pop-up source, stated plainly.** Until the vault side is
configured, the *root token* read (`mise run bao:auth` → `secret-tool
lookup Title 'openbao root token'`) still asks for access. So the chain
"OpenBao → gh" is only as quiet as the root-token read. Two ways to close
it, both in the sysadmin repo:

- narrow the Secret Service exposure to a machine-credentials group and turn
  access confirmation off → every `secret-tool` read of machine credentials
  is silent, and the personal vault is not reachable through D-Bus at all
  (the exposure shrinks, it does not grow);
- or mount ADR-006 (generate the key file, configure the database to accept
  it) so the root token is read directly with `keepassxc-cli`, with no D-Bus
  involved at all.

### L14 (T9 — C1a: the agent gets its own credential, and stops reading the keyring)
The human decided four things, and they are now implemented in this branch:
**(1)** the agent's issue-filer credential lives in OpenBao; **(2)** the
Forgejo PAT that `tea` uses moves to OpenBao too; **(3)** the vault's D-Bus
exposure and access-confirmation policy are NOT changed; **(4)** the minimal
scope for C1a is to be verified.

**The hole the decision exposed.** The standard said C1 was both "the
human's daily use" AND "issues on external repos", while the keyring holds
one credential per (host, account). "The agent uses C1" was therefore
literally "the agent uses the human's token" — which is exactly why the
agent ended up in the keyring, and why every `gh` command popped the
KeePassXC access dialog.

**What shipped**

| Change | Commit |
| :--- | :--- |
| harness: `--credential c1a\|c3` materialises the agent credential from OpenBao and hands it to the child process as `GH_TOKEN`, agent profile forced; new `run` subcommand; `gh:agent` mise task; `bao` pinned | `2ac1d2d6` |
| standard: class **C1a**, the "material lives by failure domain, not by product" rule, and the rule that the agent path never reads the keyring | `b4aafb3e` |
| runbook: C1a provisioning, where it lands, verification, rotation, and the **OPEN** scope-verification probe | `8fda3f75` |
| ADR-100 amended (C1a, failure domain, the accepted costs) + INDEX row | `d2a40e34` |
| skills `gh-core` / `gh-issues` / `gh-notifications` updated for the C1a path | `e442c4b0` |

**Verified** (with a stub `bao`, so no real credential was involved): the
credential materialises and the child process sees it; the value never
appears in stdout, stderr or argv; three failure paths exit 2 with an
actionable message (OpenBao unreachable, property absent, an env token
already set). `shellcheck` green; skill frontmatter parses; `check-adr.sh`
PASS 6/6.

**Bug found and fixed by the test**: the wrapper read the subcommand before
scanning global flags, so `--credential c1a whoami` was parsed as a
subcommand named `--credential`. Global flags now work before or after the
subcommand.

**Still open, and it is a human step**

1. **C1a's scope is unproven.** GitHub's scope table does not enumerate
   "issues" under any scope: `repo` is "full access to public and private
   repositories", `public_repo` is "limits access to public repositories",
   and a token with no scope gets "read-only access to public information".
   The REST docs only say "any user with pull access to a repository can
   create an issue". So `public_repo` is the **candidate** narrowest scope,
   not a fact. The probe (mint a throwaway `public_repo`-only PAT, create and
   close a test issue in `octocat/hello-world`, read
   `X-Accepted-Oauth-Scopes` on a 403) is written in the runbook. The
   architecture does not depend on the outcome: the scope is one property
   value, not a structural decision.
2. **The host record does not exist yet.** `secret/data/host/agent/gh` with
   `github_issue_filer_token` and `github_notifications_token` must be
   written in OpenBao. The host-plane record is deliberately NOT a
   `k8s/<ns>/<app>` payload: the secret payload contract governs projections
   into Kubernetes, and host-plane material is a different shape. It lands
   with `feat/secrets-payload-contract`, which does not exist on `main` yet —
   same dependency as T6b.
3. **The Forgejo PAT migration (decision 2) is not implemented here.** It
   belongs to the `tea` lane (`.opencode/skills/tea-core` → now
   `.agents/skills/tea-core`), and to the `forgejo` side of the payload
   contract. It is recorded here so it is not lost.

**The vault stays as it is (decision 3).** The pop-up disappears from the
agent path because the agent stops reading the keyring — not because the
vault was opened up. The human's own interactive `gh` still reads C1 from the
keyring, so **the human's `gh` still pops the dialog per command**; that is
the accepted cost of keeping the confirmation policy intact. A human-side
mitigation (materialise C1 once per operation through the same OpenBao path)
is available and cheap, but it was not authorised here.

### L13 (Pending cross-repo decision: the KeePassXC access-confirmation policy)
A host-level problem surfaced while exercising the harness: every `gh`
command pops KeePassXC asking to allow access, and "Allow always" does not
stick, so parallel agent sessions are interrupted constantly.

Root cause is upstream, not local: KeePassXC 2.7's Secret Service
authorization lives only for the lifetime of the D-Bus client connection
(keepassxreboot/keepassxc#7464; the fix PR #13610 is still open), and the
official docs state it verbatim — *"you will be prompted each time
credentials are requested. This is due to `secret-tool` obtaining a new
process id each time it is run."* `gh` reads the OS keyring on every
invocation, so every command is a new client and therefore a new prompt.
`secret-tool` itself pops too, which means the whole Secret Service read
plane on the host has this behaviour, not just `gh`.

The decision belongs to the host repo (`~/sysadmin`, Engram scope `sysadmin`),
which owns the vault doctrine (ADR-003 Secret Service read plane, ADR-006
key file, `skills/secret-service/SKILL.md`, `scripts/sec-run.sh`).

**Interference map with this feature** (so a future session can reconcile
without re-deriving it):

| Possible decision | Impact here |
| :--- | :--- |
| Turn off access confirmation + expose only a dedicated machine-token group | **none** — host config only (`~/.config/keepassxc/keepassxc.ini`, chezmoi-managed) |
| Move the agent plane's machine material to OpenBao (the repo's machine-material home, ADR-088) | `docs/conventions/github-cli-standard.md` §1/§2, `docs/guides/github-credentials-runbook.md` (C1 provision/rotate), `docs/adr/100` (C1 storage = keyring), and possibly `scripts/gh-harness.sh` (the `--profile human` path) plus the skills that reference them |
| Anything touching the ntfy poller | none of the above; T6b stays blocked on `feat/secrets-payload-contract` and the ntfy token plane, which are unrelated |

Nothing already delivered in T1-T8 depends on this decision: the issue flow,
the ntfy lane and the skill structure are storage-agnostic, and the standard
is the SSOT they point at. The reconciliation is a small follow-up work
unit in this branch AFTER the host decision lands — this tracker does not
need to block on it.

Rejected on the way (evidence in the session transcript): `pass` (plaintext
files in a git repo, and it contradicts ADR-086 "material in OpenBao only");
Vaultwarden for machine PATs (a human/browser plane; OpenBao is already the
machine-material home with a payload contract).

### L12 (End-to-end proof: a real upstream issue, published)
The external-issue path was exercised for real, with the human confirming
repo + title + body (the standard's gate).

- Target: `cli/cli` (a third-party repository).
- Title: `gh auth login --with-token accepts a token without the advertised
  workflow scope`.
- Body: the standard's six sections (Summary, Environment, Reproduction,
  Expected, Actual, Additional Context).
- Acting account: `aner-dev` (C1, human profile, keyring).
- Published: <https://github.com/cli/cli/issues/14754>.

Verified by effect, after publishing:

| Check | Result |
| :--- | :--- |
| draft step published nothing | PASS (the draft prints repo, title, body, profile, acting account and exits) |
| acting account resolved before publish | PASS (`publishing as aner-dev (profile human)`) |
| identity verification: owner in the returned URL == requested `--repo` | PASS (`cli` == `cli`; the wrapper would have exited 3 on a rename redirect) |
| the issue exists, open, authored by the acting account | PASS (`number=14754 state=open author=aner-dev`) |
| body carries the six standard sections | PASS |
| no token in stdout, argv, logs, commits or Engram | PASS (branch diff and commit messages grepped for token value patterns) |

What this proves: C1 (classic PAT, `repo` + `read:org`) writes to a
third-party repository, the harness publishes under a named identity, and
the rename-redirect guard is armed. What it does not prove: the fine-grained
path, which cannot write outside your own repositories by design.

### L11 (T6 split: host lane shipped, in-cluster lane blocked)
T6 became two units, because the two lanes have different dependencies.

**T6a — host lane, shipped** (`7244b84`): `notify-push` in the harness plus
the `gh:notify:push` mise task. Every new thread becomes one ntfy message on
the topic URL in `NTFY_URL`, using the house publish pattern of
`scripts/cron-notify.sh` (curl + `Title`/`Priority`/`Tags` headers + `-d`).
The topic URL IS the access control, so it is never printed, never logged
and never written to the dedupe state file; a missing `NTFY_URL` is a loud
exit 2. A failed POST marks the thread as seen (no retry loop) and reports
on stderr — the cron log is the alert.

**T6b — in-cluster CronJob, planned and blocked.** It cannot be honestly
shipped in this session; three dependencies are outside this repo's current
state, each verified:

1. **The image must come from the `src/` lane.** ADR-074 makes `src/<app>/`
   the sole home for first-party code, with a per-app Dockerfile and a
   digest-pinned image, and Flux must never see `src/`. So the poller
   cannot be a script inside `apps/` — it is an image, and the image build +
   registry push is a separate authorized action.
2. **The base image does not exist.** `ghcr.io/cli/cli:2.102.0` and
   `docker.io/cli/cli:latest` both fail with "manifest unknown" under
   `podman manifest inspect` (the registry is reachable: `busybox:1.36` and
   `amazon/aws-cli:2.27.33` resolve). The poller needs `gh` (for JSON
   filtering) or `curl`+`jq`; a Dockerfile that installs `gh` from the
   pinned release tarball is the shape to use.
3. **Both secret planes are unlanded.** The C3 token needs a Kubernetes
   Secret, which needs a `secrets/contract.yaml` entry — that file and the
   `bao:converge` / `bao:audit` tasks do not exist on `main` (they land with
   `feat/secrets-payload-contract`). The ntfy publish token needs the ntfy
   auth plane: the server runs `auth-default-access: deny-all` and
   `require-login: true` (`apps/observability/ntfy/base/server.yaml`), and
   the per-producer token/ACL model is owned by the alerts-pipeline tracker.

Plan for T6b when those land:

| File | Content |
| :--- | :--- |
| `src/gh-notify-poller/AGENTS.md` | the lane contract for this app (ADR-074) |
| `src/gh-notify-poller/Dockerfile` | pinned base + `gh` from the pinned release tarball |
| `src/gh-notify-poller/poller.py` (or `.sh`) | poll, dedupe by thread id + updated_at, expiry-header check, ntfy publish |
| `src/gh-notify-poller/tests/` | the dedupe and publish-shape tests, with the parity assertions against `scripts/gh-harness.sh` |
| `apps/gh-notify-poller/base/` | namespace, ServiceAccount, CronJob, ExternalSecret (contract target), PVC for the dedupe state, CNP (egress to `api.github.com` and to the ntfy Service), ConfigMap-free (the script ships in the image) |
| `apps/kustomization.yaml` | the app stays COMMENTED until its secrets exist — a CronJob pointing at a missing Secret reconciles into a broken pod |

Parity rule to enforce: the in-cluster poller and the host harness must
agree on the dedupe key (thread id + updated_at), the expiry-header check
and the ntfy publish shape. One assertion, one drift risk.

### L10 (C1 credential provisioned and verified)
The human completed `gh auth login` in the human profile. Verified state
(`gh auth status`, names and scopes only):

```
✓ Logged in to github.com account aner-dev (keyring)
- Token scopes: 'read:org', 'read:project', 'repo'
```

Classic PAT (`ghp_`), stored in the OS keyring under the human profile, acting
as `aner-dev`. Notes:

- `gh`'s paste flow advertises `repo`, `read:org`, `workflow` as the minimum
  and **accepted a token without `workflow`** (verified live, gh 2.102.0).
  That is the better outcome here: `workflow` grants write access to
  `.github/workflows/**`, and this repo keeps its CI in `.forgejo/workflows/`
  by policy. The standard now records the verified minimum instead of the
  advertised one.
- `read:project` came along in the minted token. Harmless (read-only on
  Projects) but outside the C1 budget; rotating to drop it is not worth a
  ceremony.
- `audit_log`, `notifications`, `write:discussion`, `public_repo` and the
  other over-scoped permissions were NOT taken. The scope budget table in
  the standard (§2) now states exactly why each one is refused.
- The keyring holds one credential per (host, account) — upstream
  `keyring.Set("gh:<host>", account, token)` — so the agent credential (C3)
  must NOT go in the keyring. It goes to OpenBao and reaches the process as
  an env var, or into the agent profile with `--insecure-storage`.
- Still missing for external issues: the acting account is `aner-dev`, not
  the portfolio account `aner`. Upstream issues are filed under whichever
  account is active; `gh auth switch` swaps it.

C1 is therefore **available**: an external issue can be drafted and, after
explicit human confirmation of repo + title + body, published.

### L9 (External-issue implementation + OpenBao vs the payload contract)
Two questions from the human, answered with evidence, and the first one
turned into a code change in this worktree.

**OpenBao vs `feat/secrets-payload-contract`: no conflict — OpenBao is
mandated.** ADR-086 (Accepted) §6 rejects a SOPS/git material store ("K2
material: OpenBao only"), and the contract governs EVERY OpenBao → Kubernetes
Secret projection. So a C3 PAT projected into the T6 CronJob MUST be
declared in `secrets/contract.yaml`, or the `bao:audit` gate (added on that
branch, running in CI daily) reports drift. Shape follows the existing
precedent for provider-issued tokens (`external:DESEC_API_TOKEN`,
rotationOwner `desec`; `external:FORGEJO_S3_ACCESS_KEY`, rotationOwner
`rustfs`):

```
namespace: <poller ns>
path: k8s/<ns>/<app>
responsibility: secrets
properties:
  - name: github_notifications_token
    generator: external:GH_NOTIFICATIONS_TOKEN
    rotationClass: external
    rotationOwner: github
```

Consequence (a dependency, not an opinion): `secrets/contract.yaml` does NOT
exist on `main`, and neither do `bao:audit` / `bao:converge` — they live only
on `feat/secrets-payload-contract`. T6 (in-cluster CronJob) therefore
depends on that branch landing first. Until then the poller is host-side,
which is outside the contract's scope (it governs projections into K8s).

**External issues: implementation completed in this worktree.** The missing
piece was not the code but two things: an explicit profile choice, and the
identity that acts. Implemented:

- `--profile human|agent` (also `GH_HARNESS_PROFILE`) on the wrapper:
  external repos run on the human profile (C1 lives there), our own repos on
  the agent profile. The choice is explicit because the credential decides
  what is possible.
- `issue-new` now resolves and prints the **acting account** (login name,
  never a token) in the draft, and refuses to publish when the account
  cannot be resolved ("never file an issue under an unknown identity").

**Finding that changed the wrapper (verified, not assumed).** With
`GH_HOST` set, `gh` resolves the credential for that host from the OS
keyring when the active profile has no `hosts.yml` entry for it — so an
unprovisioned agent profile acts as the human account, while `gh auth
status` still says "not logged in" (that command only enumerates
`hosts.yml`). Reproduced with gh 2.102.0:

```
GH_CONFIG_DIR=<empty-dir> GH_HOST=github.com gh api user   # authenticates
GH_CONFIG_DIR=<empty-dir>               gh api user        # exit 4, no login
```

Fix landed: the wrapper now refuses to run when the active profile has no
`hosts.yml` entry for the target host (exit 2, message names the profile and
the host), so the profile boundary cannot be crossed by an empty directory.
The standard (§1) and the `gh-core` skill now state the rule and the
evidence.

Still missing, and it is a human action: a C1 credential that can write to a
third-party repository. The human profile's current login is `aner-dev` with
a FINE-GRAINED token (`github_pat_` prefix, no `Token scopes` line, and
`gh api /notifications` returns 403) — fine-grained tokens are bound to
repositories you own, so external issues will not work with it. The account
also differs from the portfolio account (`aner`). Fix: `gh auth login`
(OAuth, browser) in the human profile, or a classic PAT with `repo` scope.

TDD: n/a (shell wrapper + docs). Checks run: `shellcheck
scripts/gh-harness.sh` exit 0; `mise run gh:issue:new -- --profile human
...` prints the draft with profile and account and publishes nothing;
`--profile agent` on the unprovisioned agent profile exits 2 with the
keyring-fallback message; `--profile root` exits 2; `GH_TOKEN` + agent
profile passes the preflight; human profile unchanged and passing. Commit
message: `feat(gh): add explicit profile selection and acting-account gate`.

### L8 (T1-T3 closed — acceptance evidence)
Acceptance criteria, each checked against the branch:

| Criterion | Result |
|---|---|
| `shellcheck scripts/gh-harness.sh` green | PASS (exit 0; the three task files also pass) |
| skill frontmatter parses | PASS (3/3: name + description + `license: Apache-2.0`) |
| `mise run gh:whoami` resolves | PASS (task listed by `mise tasks`; runs; prints profile, host, version, account name) |
| `gh auth status` shows names only | PASS **after the T2 correction**: gh prints a masked `Token: github_pat_****` line; the wrapper strips it, so the mise task output carries names, host and protocol only |
| no UI, one mise task per flow | PASS (`mise run gh:issue:new` drafts without publishing; `mise run gh:notify:poll` polls) |
| no token in stdout / argv / git history | PASS (branch diff and commit messages grepped for `ghp_`/`github_pat_`/`gho_` value patterns: no matches) |
| standard names the credential class per use case | PASS (§2 use-case matrix C1/C2/C3) |
| broad classic PAT forbidden as a daily driver | PASS (§2, explicit) |
| `gh-ops` no longer a separate root entry | PASS (directory deleted; content folded into `gh-core`) |

Open proof, not a defect: the notification poll cannot be exercised end to
end yet, because the C3 credential (classic PAT, `notifications` scope) is
not provisioned — that is T4. Today the poll fails exactly as the standard
predicts (the human login is fine-grained, so the API returns 403) and the
wrapper reports it as a clean exit 1 naming the C3 rule, with no credential
in the output. T4 provisions the credential; T6 ships the CronJob.

Delegation deviation (repeated in each task entry above): the delegated
routes were unavailable in this session — `gentle-ai-explore` and
`gentle-ai-worker` failed with a provider error on every attempt, including
a trivial probe. The evidence the mandate requires was re-confirmed inline
with `path:line` citations, and the three writes were done by the
coordinator. When the delegated mechanism is healthy, T4-T8 should follow
the documented routes (T4, T5, T7, T8 are inline single-file docs anyway).

### L7 (T3 executed — skills, gh-ops folded)
Added three skills under `.agents/skills/`, all with the
`forgejo-registry` frontmatter shape (name + long `description: >` + `license:
Apache-2.0`):

- `gh-core` — auth, profile isolation, credential classes, `gh api` escape
  hatch, redaction, forbidden list, mirror-only remote policy, troubleshooting.
  It absorbs the whole of the old `gh-ops` skill (remotes, auth model, scope
  recipes, issue-flow pointer, forbidden list).
- `gh-issues` — the issue standard: body format, the draft -> confirm ->
  publish gate, per-type templates, identity verification after a rename
  redirect, lifecycle commands, language rule.
- `gh-notifications` — C3 scope and why (fine-grained 403), poll shape,
  thread id + updated_at dedupe, token expiry-header check, the ntfy topic
  contract (host cron lane vs cluster lane), cron shape, troubleshooting.

`.agents/skills/gh-ops/` is deleted: no separate root entry remains.

Correction applied while writing: the skill initially linked
`docs/conventions/ntfy-topics-and-auth.md`, which does not exist in this
repo (it is in flight in the alerts-pipeline tracker). The reference now
names the tracker instead of a missing file.

TDD: n/a (documentation only). Checks run: YAML frontmatter parsed for all
three skills (name/description/license present, no parse error); the skill
root listing shows `gh-ops` gone; every repo path referenced by the three
skills was checked to exist, and the two references to non-existent files
were corrected. Commit message:
`docs(gh): add gh-core, gh-issues, gh-notifications skills`.

### L6 (T2 executed — gh-harness wrapper + mise tasks)
Delivered `scripts/gh-harness.sh` (SSOT wrapper, `set -euo pipefail`, no
port-forward, no token echoed) and three mise tasks wired with the
`file = "..."` pattern: `gh:whoami` -> `mise/tasks/system/gh-whoami`,
`gh:issue:new` -> `mise/tasks/system/gh-issue-new`, `gh:notify:poll` ->
`mise/tasks/system/gh-notify-poll`. Wrapper behaviour: pins `GH_CONFIG_DIR`,
validates `GH_HOST` against the `github.com` allowlist, refuses an env token
(`GH_TOKEN`/`GITHUB_TOKEN`) combined with the human profile, exposes
`whoami` / `issue-new` / `notify-poll`, and strips the masked token line
from `gh auth status`.

T1 correction folded into this commit: `gh auth status` DOES print a masked
token line (`Token: github_pat_****`). Verified live, not assumed. The
standard now states that and requires stripping it; the wrapper does it, so
`mise run gh:whoami` prints account names, host and protocol only.

Surface extension (beyond the mandate's T2 list): `mise.lock` was updated
because `mise.toml` `[settings] lockfile = true` and `shellcheck = "0.11.0"`
was added to `[tools]` — the acceptance criterion `shellcheck
scripts/gh-harness.sh` needs a pinned shellcheck, and the lockfile must match
the pin or `mise install --locked` fails.

TDD: n/a (shell wrapper). Checks run: `shellcheck scripts/gh-harness.sh`
(exit 0) and the three task files (exit 0); `mise tasks` lists all three
`gh:*` tasks; `mise run gh:whoami` resolves and prints names only; draft
path of `gh:issue:new` publishes nothing; `gh-harness issue-new` missing
args -> exit 2; `GH_HOST=gitlab.com` -> exit 2; env token + human profile ->
exit 2; unknown subcommand -> exit 2; `--help` -> exit 0; `notify-poll`
with the human fine-grained login -> clean exit 1 naming the C3 scope rule,
no credential in the output. Commit message:
`feat(gh): add gh-harness wrapper and mise tasks`.

### L5 (T1 executed — GitHub CLI standard)
Delivered `docs/conventions/github-cli-standard.md` (272 lines) with the
normative sections required by the T1 detail: 1 Profile isolation, 2
Credential classes (C1/C2/C3 table + use-case matrix + `GH_TOKEN` >
`GITHUB_TOKEN` precedence + `GH_HOST` allowlist), 3 Redaction and forbidden
list, 4 Remotes, 5 Core capability map, 6 Issue standard (body format,
gating, identity verification, templates, language), plus an Operational
runbook and References.

Deviation from the Delegation mandate: `gentle-ai-explore` and
`gentle-ai-worker` both failed with a provider error on every attempt
(including a trivial probe), so the delegated routes were unavailable. The
coordinator re-confirmed the mandate's evidence inline with `path:line` and
wrote T1 inline as the fallback. T2 and T3 follow the same fallback.

Decision: the issue standard (design section E) lives as section 6 of
`docs/conventions/github-cli-standard.md` instead of a separate
`docs/conventions/github-issue-standard.md`. The tracked file does not exist,
T1 is the only doc task in scope for T1-T3, and two competing GitHub
standards would be a defect, not a feature.

TDD: n/a (documentation only). Checks run: heading inventory, forbidden-list
grep for `gh auth token` (single occurrence, inside the forbidden list),
`ghp_`/`github_pat_`/`gho_` grep (diagnostic mentions only, no usable
credential), even fence count (10). Commit message:
`docs(gh): add GitHub CLI standard`.

### L1 (Original Request)
> "el manejo de tokens y PATs en github se me hace muy cumbersome. Al igual que con forgejo selfhosted, preferiría hacer todo mediante cli, tener estandares y manuales/guides para que los agentes abran issues y demas interacciones necesarias. Ya exporte un GH_TOKEN env var con un PAT classic con muchos permissions. Asi que, podrias hacer un read-only explore aca y en internet best practices para crear un 'harness improvement gh cli' setup? busca en engram para ver si ya he pensado y planificado sobre esto"

### L2 (Decision Answers)
> "el objetivo es arquitectonico y ambiguo. Me da igual la 'topologia' de tokens. Esas 'mecanicas' las tenes que decidir vos. El 'core intent' es poder manejar TODO mediante la CLI y por agentes. Abrir issues en repos externos siguiendo estandares y mejores practices, leer notifiaciones e integrarlas con mi ntfy alerts pipeline del cluster, y demas funcionalidades 'core' de github que no estoy teniendo en cuenta. Forgejo selfhosted es mi 'main' origin, github es un mirror para conseguir trabajo solamente."
> Scope: "Quiero diseñar el mejor setup posible y long-term focused, no un 'pequeño fix o workaround'."
> Skills root: "Unificar en .agents/skills/."

### L3 (Authorization and correction)
> Selected "Autorizo: ODD task + T1–T3", then corrected: "me equivoqué, vos crea
> el ODD plan y commitealo aca en main, que yo creo el worktree y ejecuto el
> plan en sesion fresca". So this session produces the plan and commits it to
> `main`; execution happens in the fresh worktree session.

### L4 (Research Summary)
Official GitHub/CLI sources: `GH_TOKEN` > `GITHUB_TOKEN` precedence and
`GH_CONFIG_DIR` isolation (cli.github.com/manual/gh_help_environment,
docs/multiple-accounts.md); fine-grained PATs recommended over classic, classic
only where fine-grained lacks the API (docs.github.com credential-types;
github.blog fine-grained-PAT GA 2025-03-18); GitHub App for long-lived org
automation (docs.github.com best-practices-for-creating-a-github-app); built-in
`GITHUB_TOKEN` in Actions; env-var token exposure in `/proc/<pid>/environ` and
child processes; `gh auth token` prints the value (cli/cli#6874).
