---
name: gh-core
description: >
  GitHub CLI operator for the homelab — auth, profile isolation, `gh api`,
  redaction, and the mirror-only remote policy. Use when an agent must call
  GitHub through `gh` (issues, repo metadata, releases, search, API calls),
  debugs `gh auth` from an agent shell, picks between the human and agent
  profile, or needs to know that GitHub is a mirror here and Forgejo is
  canonical. Covers the credential classes C1/C2/C3, the forbidden token
  commands, and the `gh-harness` wrapper.
license: Apache-2.0
---

# GitHub Core (auth, profiles, `gh api`, redaction)

You operate GitHub through the `gh` CLI. Doctrine (rules, credential classes,
remote policy) lives in `docs/conventions/github-cli-standard.md`; THIS skill
is the executable layer: commands, flags, failure modes. When doctrine and
this skill disagree, doctrine wins and this skill gets fixed.

GitHub is **not** an origin in this repo. `forgejo` is canonical; `github`,
`github-backup` and `origin` are mirrors. This skill covers the `gh` boundary
only — feature work, PRs and reviews live on Forgejo (`tea-core`,
`tea-pr-workflow`).

## The one command to start with

```sh
mise run gh:whoami
```

It materialises the agent credential from OpenBao and prints the profile dir,
the target host, the `gh` version, the **credential origin** (the OpenBao
record path and property, never a value) and the account **name**. If it dies
naming `secret/data/host/agent/gh`, the credential could not be read: check
`BAO_TOKEN` and reachability (declarative route first, forward as
break-glass) — the profile dir is not the problem, and there is no keyring
failsafe behind it.

Direct invocation works too and takes the same arguments as `gh`:

```sh
scripts/gh-harness.sh whoami                          # agent-first default: C1a
scripts/gh-harness.sh --credential human whoami       # the explicit keyring path
```

## Profiles (the footgun)

`gh` reads its config from `$GH_CONFIG_DIR` (default `$XDG_CONFIG_HOME/gh`).
Agent runtimes isolate `XDG_CONFIG_HOME`, so a bare `gh` in a sandbox sees
**zero logins** even though they exist on the workstation.

| Profile | `GH_CONFIG_DIR` | Holds |
|---|---|---|
| Human | `/home/aner/.config/gh` | the OAuth login from `gh auth login` |
| Agent | `/home/aner/.config/gh-agent` | agent logins only |

```sh
export GH_CONFIG_DIR="$HOME/.config/gh-agent"   # agent default
export GH_CONFIG_DIR="$HOME/.config/gh"          # human, explicit and intentional
```

Rules: never copy `hosts.yml` between profiles (copies drift on rotation and
outlive the original's rotation); never hand-edit `hosts.yml`; never run
`gh auth login --with-token` against the human store.

**An empty profile dir is NOT isolation.** With `GH_HOST` set, `gh` resolves
the credential for that host from the **OS keyring** when the active profile
has no `hosts.yml` entry for it — so an unprovisioned agent profile acts as
the human account, while `gh auth status` still says "not logged in" (that
command only enumerates `hosts.yml`). Verified with gh 2.102.0:

```sh
GH_CONFIG_DIR=<empty-dir> GH_HOST=github.com gh api user   # authenticates
GH_CONFIG_DIR=<empty-dir>               gh api user        # exit 4, no login
```

That block is a **measurement of the forbidden path**, not an example to
copy: it is a bare `gh` with an unprovisioned profile crossing into the
keyring credential. The harness guard refuses that case (exit 2, naming the
profile dir and the host) so the crossing cannot happen by accident; the
supported way to run `gh` is the harness prefix (`mise run gh:agent -- …` or
`scripts/gh-harness.sh --credential …`), never the bare binary.

So: the active profile MUST own a `hosts.yml` entry for the target host, and
the acting account MUST be resolved before any write. The harness enforces
both — it refuses to run when the profile has no entry for the host, and
`issue-new` names the acting account before publishing.

**No harness-mediated `gh` invocation reads the OS keyring.** The invariant
holds in exactly one case: the credential was materialised. A bare `gh` reads
the keyring on every invocation, and every `gh` process is a new Secret
Service client:
KeePassXC 2.7 authorises per D-Bus connection
(keepassxreboot/keepassxc#7464), so a keyring-backed credential asks for
access **on every command** — "Allow always" only lasted for that one
process. The keyring is also **fragile**: with the vault closed the Secret
Service exposes nothing and `gh` fails with
`{"message": "Requires authentication"}` (observed 2026-10-19). The harness
therefore materialises the credential from OpenBao and hands it to the child
process as `GH_TOKEN`, with the profile forced:

```sh
mise run gh:agent -- api user                  # C1a, from OpenBao, no keyring read
mise run gh:agent -- --credential c1 api user  # C1, the human's credential
mise run gh:notify:poll -- --credential c3
```

The `gh-harness` wrapper refuses one combination on purpose: an env token
(`GH_TOKEN` / `GITHUB_TOKEN`) together with the **human** profile. That is how
a machine credential ends up acting as the human account with no visible
boundary. Use the agent profile, or unset the token. It also refuses to
materialise a class when an env token is already set, so exactly one
credential is ever in play.

The default class is **agent-first**: an invocation with no explicit
`--credential` materialises the agent credential from OpenBao, or **dies**
naming the OpenBao path and property it could not read — it never falls back
to the keyring. The keyring is reached only by asking for it
(`--credential human` / `--profile human`), which is the human's interactive
choice, not an agent's.

## Choosing a credential class

```sh
scripts/gh-harness.sh issue-new --profile human ...        # human-only: the C1 keyring path, never an agent invocation
scripts/gh-harness.sh issue-new --credential c1a ...        # the agent's C1a
mise run gh:agent -- api user                              # any gh command, agent credential
```

`--profile` chooses the credential *store*; `--credential` chooses the
*class* to materialise. The choice is explicit because the credential decides
what is possible: the human's C1 (OAuth, keyring) can write to third-party
repos with full `repo`; the agent's C1a can write upstream issues with a
narrow scope; a GitHub App cannot act outside the repos it is installed on;
a fine-grained PAT is bound to repos you own.

## Credential classes

| Class | Credential | Use it for | Where it lives |
|---|---|---|---|
| **C1** | OAuth (`gh auth login`, browser flow); a classic PAT with `repo` is the accepted fallback when no browser is reachable | the **human's** daily interactive use | keyring (the `gh auth login` copy) **or** OpenBao → env for the tooling |
| **C1a** | classic PAT, the narrowest scope that opens issues on **third-party** repos | the **agent** publishing upstream issues | OpenBao → env, agent profile, 90d |
| **C2** | GitHub App installation token | automation on our own repos: labels, releases, PR automation, mirror metadata | OpenBao → env, ~1h, auto-rotated |
| **C3** | classic PAT, `notifications` scope **only** | the Notifications API (fine-grained gets a documented 403) | OpenBao → env, 90d + expiry-header check |

C1 and C3 survive because a GitHub App cannot open issues on third-party
repos and cannot read a user's notifications. C1a exists because the keyring
holds one credential per (host, account): "the agent uses C1" would be "the
agent uses the human's token". The broad classic PAT is retired to the C3
scope only and MUST NOT be a daily driver.

`GH_TOKEN` takes precedence over `GITHUB_TOKEN`; set exactly one.

**Material lives where its consumer can reach it** — by failure domain, not
by product. A pod in the cluster reads OpenBao (same failure domain). A
process on the host reads OpenBao at runtime too, because the token is
machine material and the doctrine keeps material in OpenBao only. The
human's C1 stays in the keyring (an OAuth token needs a refreshable local
store), and OpenBao's own root of trust stays in the keyring too — the store
of the store cannot live in the store.

**The keyring holds ONE credential per (host, account).** `gh` writes it as
`keyring.Set("gh:<host>", username, token)`, so a second login for the same
account on the same host OVERWRITES the first: the human profile would start
acting with the agent's narrow token. The agent credential therefore does
NOT go in the keyring — it goes to OpenBao and reaches the process as an
env var, or into the agent profile with `--insecure-storage`. `gh auth switch`
handles multiple *accounts* per host; it does not give one account two live
tokens.

**Which credential is in hand?** Never `gh auth status` from an agent
shell — it reads the OS keyring and costs a KeePassXC Allow per process.
It is a human-only diagnostic on the human profile. Agents run
`mise run gh:whoami`, which names the OpenBao record path + property and
the acting account with no keyring read. `gh auth status` prints a `Token scopes:`
line for classic tokens and nothing for fine-grained ones. Scope names are
not secrets and are the cheapest way to tell C1 from C3 at a glance. An
env-var credential shows up as `credential: env (GH_TOKEN)` in
`mise run gh:whoami`, with the acting account resolved separately.

## `gh api` — the universal escape hatch

The harness does not wrap every command — it wraps the **credential**, and
`gh api` is just the command you hand it. `mise run gh:agent --` appends the
harness `run` pass-through, so everything after `--` is exactly `gh`'s
argument list:

```sh
mise run gh:agent -- api repos/{owner}/{repo}                     # GET
mise run gh:agent -- api --method POST repos/{owner}/{repo}/issues -f title="..." -f body="..."
mise run gh:agent -- api graphql -f query='...'                   # Discussions and friends
mise run gh:agent -- api notifications                            # no native subcommand exists
```

For an explicit class, call the wrapper directly and name `run` yourself —
the form stays unambiguous because `run` is the pass-through subcommand:

```sh
scripts/gh-harness.sh --credential c3 run api notifications          # C3, notifications scope
scripts/gh-harness.sh --credential c1a run api repos/{owner}/{repo}  # C1a, agent issue-filer
```

There is no bare `gh api` example in this skill on purpose: a bare `gh` is
the keyring path. `gh api` obeys the same profile, credential-class and
remote rules as the native subcommands: it is not a bypass.

## Capability map (short form)

| Domain | Command |
|---|---|
| Issues | `gh issue create/list/comment/edit/close` |
| Notifications | `gh api notifications` |
| Repo/metadata | `gh repo view/edit`, `gh api` |
| Releases / Gists | `gh release`, `gh gist` |
| Search | `gh search issues/repos/code/prs` |
| Actions | `gh run/workflow/cache/attestation` (only if mirror CI is ever enabled) |
| Security | `gh api dependabot\|code-scanning\|secret-scanning` |
| Discussions | `gh api graphql` |
| Agent tasks | `gh agent-task create` (preview) |

Every row names a `gh` subcommand; the invocation is always prefixed —
`mise run gh:agent -- issue list --repo OWNER/NAME`,
`mise run gh:agent -- api notifications`. The prefix carries the credential;
the subcommand carries the intent.

## Redaction — the forbidden list

- `gh auth token` — prints the token value. Never run it.
- `gh auth login --with-token` over the human store.
- Hand-editing `hosts.yml`.
- A token in argv, stdout, stderr, a transcript, a log, an issue/PR body, or
  Engram.
- `grep`ping or `cat`ting a credential store to extract a token.
- `gh auth status` prints a **masked** token line (`Token: github_pat_****`).
  Strip it before the output reaches a log or a transcript —
  `scripts/gh-harness.sh whoami` does that for you.

Env-var tokens are visible in `/proc/<pid>/environ` and to child processes:
weaker than the credential store, which is why C2/C3 are short-lived.

Verify by **effect** (HTTP status, a returned URL, a log line naming the
actor), never by printing the value.

## Remotes (mirror-only)

| Remote | Role | Push policy |
|---|---|---|
| `forgejo` | canonical (SSH) | feature branches and PRs go here |
| `github` (`aner/homelab`) | portfolio mirror | `main` only, SSH keys |
| `github-backup` (`aner-dev/homelab`) | backup mirror | `main` only, SSH keys |
| `origin` (`codeberg.org/aner/homelab`) | mirror | `main` only, SSH keys |

Never push a feature branch, open a PR, or request a review against a
mirror. Mirror pushes use SSH keys, **not** `gh` auth — do not conflate the
two: the credential classes govern API operations only.

There is no `.github/workflows` in this repo; CI lives in
`.forgejo/workflows/`. Dependabot is optional for the GitHub mirror only.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `gh` sees no logins | `GH_CONFIG_DIR` unset or wrong — pin it (§Profiles) |
| the agent profile behaves like the human account | the profile has no `hosts.yml` entry for the host and `gh` fell back to the OS keyring — provision the profile (§Profiles) |
| `gh auth status` shows the wrong account | wrong profile dir is active |
| `gh api notifications` → 403 | fine-grained token (`github_pat_` prefix); the API needs a classic PAT with `notifications` scope (C3) |
| `gh api` → 401 right after OpenBao injection | wrong env var name, or `GITHUB_TOKEN` shadowed `GH_TOKEN`; set exactly one |
| every `gh` command pops a KeePassXC access dialog | the credential comes from the keyring: `gh` reads it per process, and KeePassXC 2.7 authorises per D-Bus connection. Run the command through the harness instead of the bare binary (`mise run gh:agent -- <cmd>`, `scripts/gh-harness.sh --credential c1a|c3 run <cmd>`) (§Profiles) |
| a bare `gh <cmd>` pops a KeePassXC dialog | the invocation bypassed the harness, so the credential came from the keyring. Never run the bare form: prefix it (`mise run gh:agent -- <cmd>`), and if a skill or script shows the bare form, fix that skill |
| `gh` fails with `{"message": "Requires authentication"}` | the credential is in the keyring and the vault is closed: the Secret Service exposes nothing. Use the OpenBao path |
| `cannot read the agent credential from OpenBao` | Check reachability before the token: `export BAO_ADDR=https://bao.athanor.local` and retry — that is the declarative route, no port-forward needed. Only if the route itself is down, fall back to the loopback default (`http://127.0.0.1:8200`) plus `kubectl port-forward -n openbao svc/openbao-openbao 8200:8200` as break-glass. Token last: `eval "$(mise run bao:auth)"` |
| Mirror push asks for credentials | SSH keys are not loaded; `gh` auth is not the mirror mechanism |
| `gh agent-task create` unknown subcommand | preview feature; use `gh api` |

## References

- `docs/conventions/github-cli-standard.md` — the normative standard.
- `scripts/gh-harness.sh` — the wrapper (`whoami`, `issue-new`, `notify-poll`, `notify-push`, `token`, `run`).
- `.agents/skills/gh-issues/SKILL.md` — the issue flow.
- `.agents/skills/gh-notifications/SKILL.md` — the notifications poller.
- `docs/guides/gt-agent-skills.md` — the Forgejo-side twin.
- `docs/guides/ci/renovate-bot-rationale.md` — why GitHub is a portfolio mirror.

## Token Broker CLI (T3)

The GitHub App broker mints short-lived installation tokens on demand.

```sh
mise run gh:token -- --purpose repo-metadata
mise run gh:token -- --purpose labels --ttl 15
mise run gh:token -- --purpose release-publish
mise run gh:token -- --purpose mirror-sync
```

Or directly (same shell, one unlock only). The harness adopts the 6h
session child on its own, so never put a `secret-tool lookup` inline
per command — every inline lookup is a new D-Bus connection and a new
KeePassXC Allow:

```sh
eval "$(mise run bao:auth)"   # one pop-up: session cache first, root only if no live 6h child
scripts/gh-harness.sh --credential broker token --purpose labels --ttl 10
```

A human at a terminal runs the same `eval` line first.

### Purpose table (deny-by-default)

| Purpose | Permissions | Max TTL | Use case |
|---|---|---|---|
| `repo-metadata` | `metadata:read` | 15 min | Read repo info, topics, README |
| `labels` | `issues:write` | 15 min | Create/edit/delete labels |
| `release-publish` | `contents:write` | 30 min | Create releases, upload assets |
| `mirror-sync` | `contents:read` | 30 min | Read contents for mirror sync |

### Invariant guarantees

- **I1** Root private key never leaves OpenBao
- **I2** Issued token never written to disk / log / argv
- **I3** One audit record per issuance (no token value)
- **I4** TTL > max rejected; TTL ≤ 0 rejected
- **I5** Unknown purpose rejected
- **I6** OpenBao unreachable → loud failure, no fallback

### Audit

Every issuance emits one line to stderr (captured by task runner):

```
gh-harness: broker issuance — purpose=labels ttl=15min app_id=5448502 installation_id=174645083 token_sha256=a1b2c3d4e5f67890
```

Token value is never logged. SHA-256 prefix only for traceability.

### Runbooks

- `docs/guides/github-broker-audit.md` — audit & revocation
- `docs/guides/github-consumer-inventory.md` — consumer inventory

