# GitHub CLI Standard (Profiles, Credentials, Redaction, Issues)

Normative core for agents and humans driving GitHub through the `gh` CLI in
this repo. GitHub is **not** an origin here: `forgejo` is canonical, and
`github` / `github-backup` / `origin` are mirrors. This file owns the rules
every session must follow; the executable layer (skills and the
`scripts/gh-harness.sh` wrapper) is shipped by the `gh-cli-harness` tracker
and MUST follow this document — when doctrine and the skills disagree, doctrine
wins and the skills get fixed.

## 1. Profile isolation

`gh` reads its configuration from `$GH_CONFIG_DIR` (default
`$XDG_CONFIG_HOME/gh`). Agent runtimes isolate `XDG_CONFIG_HOME`, so a bare
`gh` invocation in a sandbox can see **zero logins** even though they exist on
the workstation. Every invocation MUST pin the config dir explicitly.

| Profile | `GH_CONFIG_DIR` | Holds | Used by |
|---|---|---|---|
| Human | `/home/aner/.config/gh` | the OAuth login from `gh auth login` | interactive daily use |
| Agent | `/home/aner/.config/gh-agent` | agent-scoped logins only | unattended agent sessions |

Rules:

- Agents MUST run `gh` with `GH_CONFIG_DIR` pointing at the **agent** profile
  dir, never the human one, unless the task explicitly needs the human OAuth
  login (for example opening an issue on an external repository).
- The two profiles MUST NOT share a `hosts.yml`. Copying it is forbidden:
  duplicated credential stores drift on rotation, and the copy outlives the
  rotation of the original.
- `hosts.yml` MUST NOT be hand-edited. It is written by `gh` itself.
- `GH_HOST` MUST be set explicitly when the target is not the default
  `github.com`; the allowlist for this repo is `github.com` only.
- **Every agent-side `gh` invocation MUST be harness-prefixed** —
  `mise run gh:agent -- <args>`, `mise run gh:issue:new -- <args>`,
  `mise run gh:notify:poll -- --credential c3`, or
  `scripts/gh-harness.sh --credential c1a|c3 run <args>`. No skill, script or
  document in this repo teaches a bare `gh` form for agent use: a bare `gh`
  is the keyring path (§2), and the harness prefix is what replaces it with a
  credential materialised from OpenBao.

**A profile must own an entry for the host.** With `GH_HOST` set, `gh`
resolves the credential for that host from the **OS keyring** when the active
profile has no `hosts.yml` entry for it. An agent profile that was never
provisioned therefore acts as the human account — while `gh auth status`
still reports "not logged in", because that command only enumerates
`hosts.yml`. Verified with gh 2.102.0:

```sh
GH_CONFIG_DIR=<empty-dir> GH_HOST=github.com gh api user   # authenticates
GH_CONFIG_DIR=<empty-dir>               gh api user        # exit 4, no login
```

Consequence: an empty profile dir is NOT isolation. The active profile MUST
have its own `hosts.yml` entry for the target host, and the acting account
MUST be resolved and shown before any write. `scripts/gh-harness.sh` enforces
both: it refuses to run when the profile has no entry for the host, and
`issue-new` names the acting account before publishing.

The block above is the **forbidden path, measured once**: a bare `gh` with an
unprovisioned profile crosses into the keyring credential. The harness guard
is what stops it — `die 2 "profile '<name>' (<dir>) has no hosts.yml entry for
<host>"` — so the supported shape is the harness prefix, and the measurement
stays here as evidence rather than as an example to copy.

The **agent** path adds one more rule: it MUST NOT read the keyring. A bare
`gh` resolves its token from the OS keyring on every invocation, and each
`gh` process is a new Secret Service client, so a keyring-backed credential
asks for access on every single command (KeePassXC 2.7 authorises per D-Bus
connection — keepassxreboot/keepassxc#7464). The rule therefore holds in one
case only: **the credential was materialised** — the harness reads it from
OpenBao and hands it to the child process as `GH_TOKEN` with the agent
profile forced, and that child never consults the Secret Service. A bare
`gh …` is the keyring path by definition; no prefix, no invariant.

The default class is **agent-first**: an invocation with no explicit
`--credential` materialises the agent credential from OpenBao, or dies naming
the OpenBao path (`secret/data/host/agent/gh`) and the property it could not
read. It never falls back to the keyring. The keyring is reached only by
asking for it — `--credential human` / `--profile human` — which is the
human's interactive choice, not an agent's. The keyring slot stays with the
human login. The general rule, its per-CLI routes and the forbidden list live
in `docs/conventions/host-credential-standard.md`; this document only applies
it to `gh`.

```sh
# agent profile (default for agents)
export GH_CONFIG_DIR="$HOME/.config/gh-agent"

# human profile (explicit, intentional)
export GH_CONFIG_DIR="$HOME/.config/gh"

# agent credential materialised from OpenBao (never the keyring)
mise run gh:agent -- api user
```

## 2. Credential classes

Token topology is split by **blast radius**, not by convenience. One broad
classic PAT is the root debt this standard retires.

| Class | Credential | Role | Storage | TTL |
| :--- | :--- | :--- | :--- | :--- |
| **C1 human** | OAuth (`gh auth login`, browser flow) — a classic PAT with `repo` is the accepted fallback when no browser is reachable | **the human's** daily interactive use | credential store (keyring) **or** OpenBao → env, so the human's `gh` never reads the keyring | native rotation (OAuth) / 90d (PAT) |
| **C1a agent-issue-filer** | classic PAT, the narrowest scope that can open issues on **third-party** repos | the **agent** publishing upstream issues | OpenBao → env, agent profile | 90d + expiry check |
| **C2 machine** | **GitHub App** installation token | automation on own repos: labels, releases, PR automation, mirror metadata | OpenBao → env | ~1h, auto-rotated |
| **C3 exception** | classic PAT, `notifications` scope **only** | Notifications API (fine-grained returns a documented 403; diagnosed by the `github_pat_` vs `ghp_` prefix) | OpenBao → env | 90d + expiry-header check |

Why C1 and C3 survive C2: a GitHub App **cannot** open issues on third-party
repos and **cannot** read a user's notifications. Those two capabilities have
no App-shaped substitute, so they keep a human OAuth login and a narrow
classic PAT respectively.

Why C1a exists: the keyring holds one credential per (host, account), so
"the agent uses C1" is literally "the agent uses the human's token". C1a is
the agent's own, narrow credential, in the repo's machine-material home.

The broad classic PAT that was previously exported as `GH_TOKEN` is **retired
to the C3 scope only**. Using a broad classic PAT as a daily driver is
forbidden.

### Where the material lives: by failure domain, not by product

A credential lives where its **consumer** can always reach it. That is the
rule; "human data vs machine data" is not.

| Consumer | Classes | Home | Why |
| :--- | :--- | :--- | :--- |
| a pod in the cluster | C2, C3 (workload copy) | **OpenBao** → ESO → Secret | same failure domain: if the consumer runs, the store runs |
| a process on the host (agent, scripts) | C1, C1a, C3 (host copy) | **OpenBao**, read at runtime → env | the token is machine material, and the doctrine says material lives in OpenBao only (ADR-088) |
| the human, interactively | C1 | **OpenBao** → env, or the keyring for genuinely interactive use | the keyring asks for access on every command and dies when the vault is closed (§1) |
| OpenBao's own root of trust | root token, unseal key | **keyring** | cannot be circular: the store of the store cannot live in the store |

Consequence: a host tool that must work while the cluster is down cannot
read its credential from OpenBao. That is acceptable here because the
consumers of the cluster-plane forges (Forgejo) are the cluster itself, and
the external forges (GitHub, Codeberg) stay reachable without the cluster —
so the agent's dependency on the cluster is a cost we accept knowingly, and
the human keeps C1 in the keyring as the always-available path.

### The keyring holds ONE credential per (host, account)

`gh` stores a keyring token under `(service "gh:<host>", account)` — upstream
`keyring.Set(keyringServiceName(hostname), username, token)`. A second
`gh auth login` for the **same account on the same host** therefore
**overwrites** the first credential in the keyring, and the human profile
would silently start acting with the agent's narrow token.

Consequences for this repo:

- The agent credential MUST NOT live in the keyring. It goes to OpenBao and
  reaches the process as an env var (the canonical path), or into the agent
  profile with `gh auth login --with-token --insecure-storage` (token in
  `~/.config/gh-agent/hosts.yml`, mode 0600) when a file-backed credential is
  needed.
- **No `gh` command reads the OS keyring.** `gh` reads the keyring on every
  invocation, and every `gh` process is a new Secret Service client:
  KeePassXC 2.7 authorises per D-Bus connection (keepassxreboot/keepassxc#7464;
  the fix PR #13610 is still open), so a keyring-backed token asks for access
  **on every command**. "Allow always" only ever lasted for that one process.
- **The keyring is fragile, not merely noisy.** With the vault closed the
  Secret Service exposes nothing and `gh` fails with
  `{"message": "Requires authentication"}` (observed 2026-10-19). A credential
  that daily tooling depends on MUST NOT live behind a GUI unlock.
- So every credential reaches `gh` **materialised from OpenBao** and handed
  to the child process as `GH_TOKEN`, with the profile chosen explicitly
  (see "Token precedence and host" below). The keyring then holds only what
  is genuinely human-interactive, and the vault's access-confirmation policy
  stops being a tax on the tooling.
- C1, C1a and C3 MUST NOT share one account in one store. `gh auth switch`
  and the `users:` map in `hosts.yml` handle multiple *accounts* per host;
  they do NOT give one account two live tokens.
- Upstream sharp edges to remember: a keychain lookup can ignore the account
  field (cli/cli#12885) and `gh auth token --secure-storage` can return the
  globally active keyring token (cli/cli#14370). Neither is a reason to use
  `gh auth token` — that command is forbidden here anyway.
- `gh auth status` prints a `Token scopes:` line. Scope names are not
  secrets and are the cheapest way to verify WHICH class a credential is:
  a classic PAT lists them, a fine-grained token lists nothing.

### What C1 may carry, and nothing more

`gh auth login --with-token` advertises `repo`, `read:org` and `workflow` as
the minimum, and **accepted a token without `workflow`** (verified live,
gh 2.102.0, 2026-10-19). Take that: `workflow` grants write access to
`.github/workflows/**`, and this repo keeps its CI in `.forgejo/workflows/`
by policy — a credential that can rewrite CI files is blast radius this
standard does not buy.

A token without `repo` (and `read:org`) is rejected outright by the flow.

That minimum is the whole budget for C1. A classic PAT is minted with the
scopes you tick, and every extra scope is permanent blast radius for a
credential that lives in a human store:

| Scope | Verdict |
| :--- | :--- |
| `repo`, `read:org` | required by the login flow — this is C1 |
| `workflow` | advertised by `gh`, not required in practice (verified). Refuse it deliberately: it writes CI files |
| `admin:public_key` | only if the flow uploads a key; skip the upload instead |
| `audit_log` | org-admin level read of who-did-what. No use case here. Forbidden in C1 |
| `notifications` | belongs to C3 (the Notifications API credential), not to C1 |
| `public_repo` | redundant: `repo` already covers public repositories |
| `write:discussion` | write access to discussions. Not a core capability here; add it later, deliberately |
| `read:enterprise`, `read:packages`, `read:project`, `repo:status`, `repo_deployment` | no use case in this repo |
| `user:email`, `user:follow` | account-scoped write on the human's own profile. No use case |
| `read:user` | read of own profile. Harmless, and some endpoints ask for it; keep it only if the flow needs it |

Rule: **one class, one scope set.** If a capability needs a scope outside
C1's budget, it gets its own credential (C2, C3) instead of widening C1.

### Use case → class

| Use case | Class | Who | Why |
|---|---|---|---|
| Upstream issue / comment on an **external** repo — the human, interactively | C1 | human | an App cannot act outside the repos it is installed on, and the human's OAuth token is the identity a maintainer expects to answer |
| Upstream issue on an **external** repo — an agent, unattended | **C1a** | agent | the agent gets its own narrow credential in OpenBao; it never borrows the human's C1 and never touches the keyring |
| Upstream issue on our **own** repo | C2 | automation | automation may write where an App is installed |
| Own-repo labels, releases, PR automation, mirror metadata | C2 | automation | short-lived, auto-rotated, no standing secret |
| Notifications polling (ntfy pipeline, in-cluster) | C3 | workload | the Notifications API rejects fine-grained tokens; classic `notifications` scope is the narrowest working credential |
| Notifications polling (host cron lane) | C3 (host copy) | host process | same credential, read from OpenBao at runtime |
| Mirror push / fetch | none (SSH keys) | — | mirrors are pushed over SSH; `gh` auth governs API operations only |

### Token precedence and host

- `GH_TOKEN` takes precedence over `GITHUB_TOKEN`. This repo MUST set
  exactly one of them, and MUST NOT rely on the other being unset.
- `GH_HOST` MUST be one of the allowlist (`github.com`). A request aimed at
  another host is a configuration error, not something to route around.
- C1a, C2 and C3 tokens MUST come from OpenBao at runtime, never from a file
  in the repo, never from a checked-in dotfile, and never from a literal in a
  script.
- The harness materialises the agent credential and hands it to the child
  process; it never prints it, and it refuses to run when an env token is
  already set, so exactly one credential is ever in play:

  ```sh
  mise run gh:agent -- api user                       # C1a (harness default)
  scripts/gh-harness.sh --credential c3 run api notifications   # C3, explicit
  mise run gh:issue:new -- --credential c1a --repo OWNER/NAME --title "..." --body-file /tmp/issue.md
  ```

  The agent record lives in OpenBao at `secret/data/host/agent/gh`, one
  property per class (`github_issue_filer_token`,
  `github_notifications_token`).

## 3. Redaction and forbidden list

Env-var tokens are visible in `/proc/<pid>/environ` and to every child
process. They are weaker than the credential store, which is why C2/C3 are
short-lived and why the human profile keeps its login in the credential
store.

Forbidden, without exception:

- `gh auth token` — it prints the token value.
- `gh auth login --with-token` over the human store — it overwrites the daily
  login.
- Hand-editing `hosts.yml`.
- A token in argv, stdout, stderr, a transcript, a log, a PR/issue body, or
  Engram.
- `grep`ping, `cat`ting or otherwise reading a credential store to extract a
  token.
- Pushing feature branches, opening PRs, or requesting reviews against
  `github`, `github-backup`, or `origin`.

Verify by **effect** (HTTP status, a returned URL, a log line naming the
actor), never by printing the value. Print login and account **names** only.

`gh auth status` prints account names, the host and the granted scopes — and
also a **masked** token line (`Token: github_pat_****`). Even masked, a token
prefix in a transcript is a credential artefact, and this repo's rule is names
only: strip that line before the output reaches a log, a transcript or Engram.
`scripts/gh-harness.sh whoami` does exactly that.

## 4. Remotes

| Remote | Role | Push policy |
| :--- | :--- | :--- |
| `forgejo` | canonical (SSH) | feature branches and PRs go here |
| `github` (`aner/homelab`) | portfolio mirror | `main` only, via SSH keys |
| `github-backup` (`aner-dev/homelab`) | backup mirror | `main` only, via SSH keys |
| `origin` (`codeberg.org/aner/homelab`) | mirror | `main` only, via SSH keys |

Mirrors consume `main` and are never a PR base: never open a PR against a
mirror, never push a feature branch to a mirror for review. Mirror pushes use
SSH keys, **not** `gh` auth — do not conflate the two; the credential classes
in §2 govern API operations only.

## 5. Core capability map

The harness does **not** wrap every command. It gives the pattern, the
guardrails, and `gh api` as the universal fallback.

| Domain | Command | Use here |
| :--- | :--- | :--- |
| Issues | `gh issue create/list/comment/edit/close` | upstream tracker |
| Notifications | `gh api notifications` (no native subcommand) | ntfy pipeline |
| Repo/metadata | `gh repo view/edit`, `gh api` | portfolio description/topics |
| Releases / Gists | `gh release`, `gh gist` | portfolio, snippets |
| Search | `gh search issues/repos/code/prs` | upstream triage |
| Actions | `gh run/workflow/cache/attestation` | only if mirror CI is ever enabled |
| Security | `gh api dependabot\|code-scanning\|secret-scanning` | mirror hygiene |
| Discussions | `gh api graphql` | community support |
| Agent tasks | `gh agent-task create` (preview) | delegation |
| **`gh api`** | universal escape hatch | everything not covered above |

When a capability is missing from the table, reach for `gh api` rather than
inventing a wrapper. Every `gh api` call still obeys §1 (profile), §2
(credential class) and §4 (remote policy).

Every row names a `gh` subcommand; the invocation is the harness prefix plus
that subcommand — `mise run gh:agent -- issue list --repo OWNER/NAME`,
`mise run gh:agent -- api notifications`. The prefix carries the credential
(materialised from OpenBao, or a loud die naming path + property); the
subcommand carries the intent. A bare `gh …` is not an alternative form here,
it is the keyring path §1 excludes.

## 6. Issue standard

This is the issue standard that the tracker also refers to as
`github-issue-standard`. It lives here because this file is the single
normative GitHub document in the repo.

### Body format

Every issue body uses these sections, in this order, with the section name
kept verbatim:

```markdown
## Summary
<one paragraph: what is wrong and what the reporter wants>

## Environment
<version, platform, configuration that matters>

## Reproduction
<numbered steps that reproduce the issue>

## Expected
<what should happen>

## Actual
<what happens instead, including exact error text>

## Additional Context
<logs, links, prior attempts — optional>
```

A section that does not apply is kept and says `N/A`; it is never deleted, so
the shape stays comparable across issues.

### Gating

1. **Draft.** Compose repo, title and body. Do not publish.
2. **Confirm.** The human confirms repo + title + body explicitly. Silence is
   not confirmation.
3. **Publish.** Only then create the issue, then run the post-publish
   readback below.

### Pre-draft duplicate search

Before composing the body, search for possible duplicates and paste the top-5
hits into the draft so the human sees them before confirming:

```sh
mise run gh:agent -- search issues --repo OWNER/NAME <keywords>
```

Show the top 5 (number + title + URL). A likely duplicate is flagged in the
draft for the human to decide — never silently retitle to dodge it.

### Pre-body YAML form awareness

Before composing the body, check whether the target repo uses a YAML issue
form:

```sh
mise run gh:agent -- api repos/OWNER/NAME/contents/.github/ISSUE_TEMPLATE
```

- When the listing shows a YAML form (`.yml`/`.yaml` with `template_choices`
  or form frontmatter), honor its `template_choices` / required fields.
- Fall back to the 6-section body otherwise (including on a 404 with no
  `ISSUE_TEMPLATE` directory).
- Never invent required answers: a required form field with no known value
  stays explicit (`N/A` / `unknown`) and is flagged for the human.

Auto-publishing is forbidden, including for "obvious" upstream reports and
for issues a human already described in words. When the user asks an agent to
file an issue, that request authorises the draft and the publish only after
the confirmation step above.

The publish step MUST name the **acting account** before the issue is
created: an upstream issue is written under a human identity, and the human
who confirms must know which one. The account is the login NAME; a token
value is never shown. If the account cannot be resolved, the publish is
refused.

Upstream issues on **external** repositories need a credential that can write
outside our own repositories, and a GitHub App cannot do that. Which
credential depends on who is acting:

- **The human, interactively**: C1 (OAuth) in the human profile. The
  maintainer on the other side answers the identity they recognise.
- **An agent, unattended**: **C1a** — the agent's own narrow credential,
  materialised from OpenBao, agent profile, and the acting account is named
  before the publish so the human knows which identity filed the issue.

The agent profile is for C1a/C2/C3 work; C1 belongs to the human.

### Identity verification

Renames redirect silently: `sst/opencode` lands on `anomalyco/opencode`
(issue #56102). After publishing, compare the **owner in the returned URL**
with the requested `--repo`. When they differ, the issue was filed against a
different repository than intended — record the real home in the tracker and
report it to the human instead of retrying blindly.

### Post-publish readback

After every publish, run this as verifiable proof, in addition to the
owner-URL check above:

```sh
mise run gh:agent -- issue view <n> --repo OWNER/NAME --json number,state,author,title,url
```

Keep the readback output (`number`, `state`, `author`, `title`, `url`) with
the draft record. The `gh-harness` `issue-new --publish` path runs it
automatically; a readback failure never masks a successful create (the
returned URL stays the record).

### Templates by type

| Type | Title shape | Required body sections | Extra rule |
|---|---|---|---|
| Bug | `bug: <short symptom>` | Summary, Environment, Reproduction, Expected, Actual | include exact error text |
| Feature | `feat: <short capability>` | Summary, Environment (or "N/A"), Expected, Additional Context | state the use case, not the solution |
| Upstream request | `upstream: <short ask>` | Summary, Environment, Additional Context | name the repo explicitly, link the local context |

### Language

External repositories get **English**. Use the language of the target context
when the target context is not English (a Spanish thread, a Spanish issue
tracker, a Spanish user request). Repo artifacts in this repo stay English
unless the user asks otherwise.

## Operational runbook

Re-run this sequence after any `gh` bump, login change, or when an agent
reports `gh` misbehaving. All commands assume the profile prefix from §1.

### Re-verify the install

```sh
gh --version                    # expect 2.102.0
mise which gh                   # must resolve inside this repo
mise run gh:whoami              # names, hosts and the credential origin — never a token
```

`gh auth status` does not print the token value, but it does print a masked
token line; the harness wrapper strips it (§3). If a command ever prints
something that looks like an unmasked token, stop and treat the output as
compromised.

`gh` is currently provided by the `aqua-cli` install (`2.102.0`) and is not
yet declared in `mise.toml` `[tools]`. Pinning it there is a follow-up of the
`gh-cli-harness` tracker; until then, treat the resolved `mise which gh` path
as the source of truth for which binary ran.

### Re-verify command coverage

Every `gh` command cited in the skills MUST keep resolving. These are **help
probes**: `-h` never authenticates and reads no credential, so they run the
binary directly. That, and `gh --version` above, are the only harness-free
`gh` shapes in this document besides the measured forbidden-path block in §1:

```sh
ghbin="$(command -v gh)"   # help probes only — no credential, no keyring read
"$ghbin" issue create -h && "$ghbin" issue list -h && "$ghbin" issue comment -h \
  && "$ghbin" api --help && "$ghbin" repo view -h && "$ghbin" search issues -h \
  && "$ghbin" release list -h
```

### Re-verify the host

```sh
echo "${GH_HOST:-github.com}"     # must be in the allowlist (github.com)
```

### Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `gh` reports no logins | `GH_CONFIG_DIR` wrong or unset — re-export per §1; a bare `gh` in a sandbox sees zero logins |
| `gh api notifications` returns 403 | the token is fine-grained (`github_pat_` prefix). The Notifications API needs a classic PAT with `notifications` scope (C3) |
| `gh api` returns 401 right after OpenBao injection | the env var name is wrong, or `GITHUB_TOKEN` shadowed `GH_TOKEN` — set exactly one (§2) |
| `gh issue create` lands on an unexpected repo | rename redirect — verify the owner in the returned URL (§6) |
| `gh auth status` shows the wrong account | the wrong profile dir is active — check `GH_CONFIG_DIR` (§1) |
| Mirror push asks for credentials | SSH keys are not loaded; `gh` auth is not the mechanism for mirrors (§4) |
| `gh agent-task create` unknown subcommand | preview feature; use `gh api` as the fallback (§5) |

## References

- `odd/tasks/gh-cli-harness.md` — the tracker that owns this standard.
- `docs/conventions/host-credential-standard.md` — the one-pop-up rule that
  governs every host CLI credential (`gh`, `gt`, `podman`): the keyring ban for
  agents, env-only transport, and the verify-by-effect rules this document
  assumes in §1-§2.
- `docs/guides/gt-agent-skills.md` — the Forgejo-side twin of this document.
- `docs/guides/ci/renovate-bot-rationale.md` — why GitHub is a portfolio
  mirror and carries no CI.
- `docs/conventions/pr-standard.md` — the mirror/PR policy this document
  extends.
- the superseded `gh-ops` skill — retired and deleted as a separate entry; its
  constraints are folded into `.agents/skills/gh-core/SKILL.md` and §1-§6 above.
- `scripts/gt-forgejo.sh` — the Forgejo access wrapper, the pattern the
  `gh` wrapper mirrors.

## 8. Why not GitHub Actions?

This repo explicitly rejects GitHub Actions (`.github/workflows/`) as a CI/CD
platform. The canonical CI is Forgejo Runner on Kubernetes (`.forgejo/workflows/`).

### Rationale

| Concern | GitHub Actions | Forgejo Runner (current) |
|---------|----------------|--------------------------|
| **GitOps single source** | Second source of truth (drift risk) | Flux watches Forgejo only |
| **Secrets** | GitHub Secrets + OpenBao + K8s Secret (triple surface) | OpenBao → K8s Secret (single surface) |
| **Renovate/Dependabot** | Duplicate or conflicting | Single Renovate on Forgejo |
| **Status checks** | Conflicting checks on PRs | Single check source |
| **Supply chain** | Marketplace actions (third-party, `uses:`) | Curated images in RustFS registry |
| **Audit trail** | Split logs | Single log in Forgejo |
| **Architecture support** | linux/amd64, windows, macOS | Only what your node supports |
| **Cache/artifacts** | GitHub storage (limited) | RustFS S3 (your bucket, unlimited) |

### Free tier is not a justification

GitHub Actions free tier = 2,000 min/month (private) ≈ 33 hours.
Your cluster node runs 24/7 = 720 hours/month. The bottleneck is **configuration**, not CPU.

### Fallback strategy

If the Forgejo Runner node is down → **add capacity to your cluster** (horizontal scaling, more RAM, more pods). GitHub Actions does not solve infra failures; it moves the failure to a system you don't control.

### What GitHub IS used for

| Role | Tool |
|------|------|
| Portfolio showcase | Repo metadata, releases, Pages |
| Upstream issue tracker | `gh:issue:new` (C1a) |
| Notification source | `gh:notify:poll/push` (C3) |
| Package mirror | KEDA HTTP mirror → RustFS |

**GitHub Actions, Dependabot, Code Scanning, Secret Scanning, Deployments, Environments — not used.**

