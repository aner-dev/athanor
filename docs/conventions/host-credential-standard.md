# Host Credential Standard (one pop-up: the OpenBao root token)

Normative for every host-side CLI credential an agent process uses in this
repo: `gh`, `gt`, `podman`, and whatever consumer comes next. It answers one
question — *where does this process get its credential?* — and it answers it
the same way every time: **from OpenBao, into the environment of one process,
for the lifetime of that process.**

This file owns the *why* and the boundaries. It owns no command reference:
`gh` lives in `docs/conventions/github-cli-standard.md`, `gt` in
`docs/guides/gt-agent-skills.md`, OpenBao itself in
`.agents/skills/bao-operator/SKILL.md`. Those documents link here; none of them
restates this rule.

Scope claims in this file carry their measured date (a 403 from a listed
route re-measures them on the spot — never defend a documented scope
against a live denial). Volatile numbers owned elsewhere (capacities,
counts, digests) are referenced, never restated: one SSOT, links outward.

## 1. The rule

> el unico keepassxc pop-up DEBE ser siempre el 'openbao root token'. Si
> PERMITO y ACEPTO, yo como dev manualmente, ese pop-up, el agente debe hacer
> el lookup del token, sea cual sea (gt, gh, tea, etc), desde 'bao'/openbao
> directamente.
>
> — aner, 2026-11-05 (`odd/tasks/host-credential-standard.md`, S1)

**One KeePassXC prompt per session, at most, and it is always the OpenBao root
token** — unlocked by the human, per operation. Every other credential
(GitHub PAT, Forgejo PAT, registry token, the next CLI's token) is looked up
from OpenBao by the agent after that one authorization, and lives only in the
environment of the process that uses it.

Two consequences, both mandatory:

1. **No second pop-up.** A CLI that resolves its credential from the OS
   keyring does it once per invocation, so the observable defect is one
   KeePassXC prompt per command. That prompt count is the test (§7).
2. **The keyring is the human's, not the agent's.** An agent process never
   reads it, and never degrades to it when the OpenBao lookup fails. A missing
   OpenBao record is a refusal with a names-only message, never a fallback.

## 2. Why the keyring cannot be the agent's transport

- `gh` and `gt` both keep tokens in the Secret Service (KeePassXC) and both
  read it on **every invocation**: each command is a new D-Bus client, and
  KeePassXC 2.7 authorizes per connection (`keepassxreboot/keepassxc#7464`), so
  "Allow always" lasts exactly one process. Detail:
  `.agents/skills/gh-core/SKILL.md` (§Profiles),
  `.agents/skills/gt-core/SKILL.md` (Hard Rules).
- **An empty profile is not isolation.** With `GH_HOST` set, `gh` falls back to
  the OS keyring credential and acts as the human account while
  `gh auth status` reports "not logged in" (gh 2.102.0; measured in
  `docs/conventions/github-cli-standard.md` §1).
- A keyring credential cannot be scoped per operation, audited, or revoked per
  session. One read from OpenBao can be all three.

## 3. Routes (the only supported paths)

| Consumer | Credential | Entry point | Never |
|---|---|---|---|
| human `gh`, interactive | keyring **or** `GH_TOKEN` from OpenBao — the human's choice | `gh`, `mise run gh:agent` | — |
| agent `gh` | OpenBao `secret/data/host/agent/gh` → `GH_TOKEN`, agent profile forced | `mise run gh:agent -- <gh args>` (`scripts/gh-harness.sh --credential c1a\|c3 run`) | keyring, empty-profile fallback |
| agent `gt` | OpenBao `secret/data/host/agent/gt` → `GITEA_TOKEN` + `GITEA_CLI_HOST` + `GITEA_CLI_USER`, env-only | `mise run gt:agent -- <gt args>` (`scripts/gt-harness.sh run`) | keyring, `gt auth token`, `gt auth login` |
| `podman login` | OpenBao `secret/data/host/agent/gt`, property `forgejo_registry_token` → stdin | `mise run podman:login` | `secret-tool` |
| agent ntfy read (`ntfy:agent`) | OpenBao `secret/data/host/agent/ntfy-reader`, property `token` → one `curl` header, process-scoped | `mise run cluster:bao-session`, then `eval "$(mise run bao:auth)"`, then `mise run ntfy:agent -- poll <topic> [since]` | `ntfy token list`, a token pasted from chat or stored in an rc file |
| `bao` root | KeePassXC entry `openbao root token`, per operation | `eval "$(mise run bao:auth -- --root)"` | a persisted token, an rc-file export |
| agent lookups (`gh`, `gt`, `podman`, `host:mint`, `ntfy:agent`) | OpenBao **session child** — policy `agent-session-reader`, TTL 6h — cached at `$XDG_RUNTIME_DIR/bao-session-token` (0600) | `mise run cluster:bao-session`, then the materializers | a token file anywhere else, an rc-file export |
| host-plane record (write) | OpenBao `secret/data/host/agent/*`, properties written in place | `mise run host:seed` (create is plumbing; overwrite needs `--rotate` + ack) | a blind `bao kv put`, a value in argv |
| Forgejo scoped token (create/delete) | minted through the v17 admin API, bounded by `scripts/host-mint.manifest` | `mise run host:mint`, `mise run host:revoke` | a UI PAT, a scope above the ceiling, a token with no recorded DELETE |

The two materializers (`gh-harness.sh`, `gt-harness.sh`) are the *only* places
a credential is read from OpenBao for a CLI. They print names, never values,
and they exec the child CLI with the credential in its environment.

## 4. Authorization boundaries

- **The root token is the human's act, per operation, and the pop-up is the ask.** The
  agent runs `eval "$(mise run bao:auth)"` directly and the human allows or denies it in
  KeePassXC; a prose permission question beforehand is redundant, and a dismissed dialog
  is the denial. The authorization never carries over to the next operation.
- **`BAO_TOKEN` is transport, not state.** `eval "$(mise run bao:auth)"` in
  the shell that runs the operation, or an inline substitution for a single
  command. The export dies with the process that owns it; it is never written
  to a file, never added to a shell rc, never passed through argv, and
  `~/.vault-token` stays forbidden.
- **Never pipe the unlock eval.** `eval "$(mise run bao:auth)" | tail` runs
  the eval in a pipeline subshell and the export dies with it — the next
  command sees `BAO_TOKEN` unset and the failure looks like a harness or
  D-Bus defect (measured 2026-11-28: two identical failures, fixed by running
  the eval bare). Verify presence with `[ -n "${BAO_TOKEN:-}" ]`, never by
  printing a value or its length.
- **The cache is uid-scoped, not process-scoped.** `$XDG_RUNTIME_DIR` belongs
  to uid 1000, so a human `mise run cluster:bao-session` in their own
  terminal mints the 6h child into the same file every agent process reads.
  When the agent shell cannot surface the KeePassXC prompt, that one human
  mint replaces every agent retry. Diagnose first with
  `scripts/bao-session.sh status` (shapes only: absent/expired/expiring/
  untrusted) instead of re-running the unlock.
- **`bao:auth` is on-demand only.** It is never sourced ambiently (`_.source`,
  shell rc, direnv): the root token must not be present in every shell.
- **The session cache is the one bounded carry-over, and it is read-only.**
  `mise run cluster:bao-session` mints a **child** of the authorized unlock
  (`policy agent-session-reader`, TTL 6h) and caches it at
  `$XDG_RUNTIME_DIR/bao-session-token` (mode 0600; `TMPDIR` fallback at the same
  mode). Within its window that child satisfies the lookup gates — `gh`, `gt`,
  `podman`, `host:mint`, `ntfy:agent` — with no KeePassXC dialog, which is what
  "one unlock per day" means mechanically. `ntfy:agent` is on that list because
  the `agent-session-reader` policy grants `read` on `secret/data/host/agent/*`:
  any host-plane **read** record under that prefix is inside the child's window,
  while a `host:seed` write still needs the root pop-up. It carries **no**
  `sudo`, nothing outside `secret/data/host/agent/*`, and it never replaces the
  root token for a write:
  `host:seed`, `contract:ceremony`, `bao:converge` and every provisioning step
  still require the pop-up. `bao:auth` serves the child while it is live and
  `bao:auth -- --root` bypasses it. The root-token transport rules above are
  unchanged — the child is a separate, narrower credential, not a second root.
- **Exactly one credential in play.** A materializer refuses to run when a
  token is already set in the environment (`GH_TOKEN`, `GITHUB_TOKEN`,
  `GITEA_TOKEN`) instead of silently overriding it.
- **Ceremony is human where only a human can do it; plumbing is the agent's.**
  Creating a Forgejo account, a provider-UI PAT, or anything gated by someone
  else's 2FA stays human. Seeding a host-plane record and minting a scoped
  Forgejo token from an existing admin credential are plumbing and may be done
  by the agent under the same single unlock — bounded by ADR-111 (see §6), not
  by an honour system. The human act that remains is the authorization: the
  unlock, plus an acknowledgement per minted credential.
  See `docs/guides/human-vs-agentic-responsibility-matrix.md` and
  `.agents/skills/forgejo-token-ceremony/SKILL.md`. The execution model for
  privileged ceremonies (relay-vs-execution default, pre-brief, batching,
  shape-only outputs) lives in
  `docs/conventions/agent-privileged-ceremonies.md`.

## 5. Forbidden

- `secret-tool` for anything except the `openbao root token` lookup inside
  `mise run bao:auth`. A second KeePassXC entry consulted by an agent flow is
  the defect, not the workaround.
- Any agent command whose credential resolution ends in the OS keyring.
- `gh auth token` and `gt auth token` — both print the secret. Agents
  diagnose `gh` with `mise run gh:whoami` (names only) and `gt` with
  `mise run gt:doctor`. `gh auth status` stays documented as a **human-only**
  diagnostic on the human profile: it reads the OS keyring and costs one
  KeePassXC Allow per command, so an agent shell never runs it.
- **`gt auth status` from an agent flow.** It prints no value, but it resolves
  every stored credential to report validity, so it reads the Secret Service
  once per account (measured 2026-11-05: with an unreachable D-Bus session bus
  it reports each keyring account as `credential unavailable`, and it does so
  even when `GITEA_TOKEN` covers the target instance). That makes it a human
  command — `scripts/gt-forgejo.sh doctor` — not an agent diagnostic.
- Tokens in argv, stdout, stderr, logs, PR bodies, commit messages, TILs,
  Engram, or chat. Placeholders (`<token>`) in every example.
- Reading a secret value to "verify" it. Verify by effect (§7).
- An empty-profile fallback: "no record found" must exit non-zero and name the
  path and the property, never resolve a different credential.
- A session token written anywhere other than
  `$XDG_RUNTIME_DIR/bao-session-token` (0600, `TMPDIR` fallback at the same mode),
  or exported into a shell rc. The session file is a cache of the unlock that
  authorized it, never a credential the human keeps.

## 6. Seeding and minting the host plane (agent plumbing, ADR-111)

The host plane lives **outside** the cluster payload contract: `secrets/
contract.yaml` describes `k8s/...` records that External Secrets Operator
projects into namespaces, and host-plane records are never ESO-projected
(ADR-111 D6). They are written by whoever holds `BAO_TOKEN` — which, after the
one authorized unlock, is the agent.

Two wrappers, one rule each:

- **`mise run host:seed`** writes properties. An absent record or an absent
  property is **plumbing** and needs no acknowledgement. A **present** property
  is a rotation: `--rotate` plus an ack, because a blind overwrite silently
  invalidates whatever consumer already holds that value (ADR-111 D5, the same
  guard `bao:converge` carries per ADR-088 §9). Values arrive on stdin as
  `NAME=value` lines and reach `bao` as `name=-`, so no value is ever in argv.
- **`mise run host:mint`** creates a Forgejo token through the admin API and
  `mise run host:revoke` deletes it by id. The bounds are the per-account
  ceiling in `scripts/host-mint.manifest`, the `BAO_TOKEN` gate and an audit
  line carrying the token id; the minted value goes to stdout exactly once for
  the calling process. `mise run host:mint -- status` prints ceilings and
  vault-gate state and asserts granted ⊆ ceiling, so the bound and the
  measurement cannot drift.
- **`mise run cluster:bao-session`** mints the session child described in §4:
  `scripts/bao-session.sh` calls `bao token create -policy=agent-session-reader
  -ttl=6h`, verifies the child answers its own `token lookup -self` **before**
  caching it (a child that fails the check is revoked, so a broken mint never
  becomes a six-hour stale cache), and writes one 0600 record atomically. It
  reuses a live child whose remaining TTL is above a 30-minute floor, and it is
  the **only** reader of that file — the gates call it, they do not re-derive
  the path, the mode or the TTL. The policy lives in
  `tofu/openbao/base/policies.tf` and is applied by the provisioning lane, never
  minted by the script. Recovery when a child was revoked server-side before its
  TTL ran out: `mise run cluster:bao-session -- mint --force` (still needs the
  root token: a replacement child is a mint, not a read).

**An acknowledgement is a decision, not a control** (ADR-111 D2). It records
that a human saw the exact request — account, scopes, purpose, delete plan — in
the driving plan's Log. What actually bounds the operation is the ceiling, the
vault gate and the audit line. Never describe the ack as enforcement in code,
docs or a review: a human who wants a hard stop removes the capability.

| Record (API path) | Properties | Consumer |
|---|---|---|
| `secret/data/host/agent/gh` | `github_human_token`, `github_issue_filer_token`, `github_notifications_token`, `github_app_private_key`, `github_app_id`, `github_app_installation_id` | `scripts/gh-harness.sh` (runbook: `docs/guides/github-credentials-runbook.md`) |
| `secret/data/host/agent/gt` | `forgejo_admin_token` (the `gt` CLI credential for account `forgejo_admin`; UI-issued token `gt-agents` (Forgejo UI, all-repos access, scopes `all` — human-issued exception, never minteable; rotated 2026-11-10 over `agent-gt-seed` via `host:seed --rotate`)), `forgejo_agent_seed_token` (UI-issued token carrying `write:admin` for the `/admin` runner routes; selected via `GT_AGENT_TOKEN_PROPERTY=forgejo_agent_seed_token`), `forgejo_registry_token` (the registry PAT `podman login` uses) | `scripts/gt-harness.sh`, `mise run podman:login` |
| `secret/data/host/agent/desec` | `desec_management_token` (human-minted once with `perm_manage_tokens`; agents look it up for token ceremony, never for DNS writes — workload tokens stay in `k8s/*`) | `curl` against `https://desec.io/api/v1` per `.agents/skills/desec-io/SKILL.md` |
| `secret/data/host/agent/ntfy-reader` | `token` (the `agent-reader` ntfy access token, `ro` on the four alert topics; CLI-issued in the ntfy pod, never in git) | `mise run ntfy:agent` (attended, report-only reads of the four alert topics; runbook: `docs/guides/agent-ntfy-reader.md`) |
| `secret/data/host/agent/komga` | `email` (admin identity for the first-run claim), `password` (randomly generated, seeded once via `host:seed`) | `scripts/komga-bootstrap.sh` via `mise run komga:bootstrap` — claim + library declaration over the internal API, read with the 6h session child, no ESO projection (ADR-111 D6) |

The `write:admin` on the stored credential is a human-issued exception, not a ceiling line: it is never minteable (the wrapper refuses the admin group structurally for every `--scope`), and it is strictly more powerful than anything the wrapper can create — the safe direction. Rationale and API evidence: lifecycle doc admin-route section, ADR-111 D3.

The canonical read, verified live 2026-11-06 against CLI 2.7.1 / server 2.6.2
(`bao kv get` preflights `sys/internal/ui/mounts` even with `-mount=` and
even as root, so it never reads; `bao read` is a direct GET):

```sh
bao read -format=json secret/data/host/agent/gt \
  | jq -r '.data.data | keys[]'          # property NAMES only, never values
```

That read is a diagnostic. Filling the record is `mise run host:seed`, and the
names above are exactly what `--property` accepts; a `k8s/*` path is refused by
the wrapper, because those are converged from the contract (D6).

## 7. Verification (by effect, never by value)

```sh
mise run cluster:bao-session           # mint/reuse the 6h read-only child (names only)
mise run gh:whoami                       # profile, host, account — no values
mise run gt:doctor                       # :443 health + gt auth status — no values
mise run creds:doctor                    # name stale lanes / skills that still teach the keyring path
mise run gt:agent -- issue list --limit 1
mise run podman:login                    # succeeds without a secret-tool read
mise run host:mint -- status             # ceilings, vault gate, granted ⊆ ceiling
```

A successful API call **is** the proof the credential worked. Two measured
traps: an empty read is not a measurement (`sha256` of empty input is
`e3b0c44298fc1c14`), and a `403` on `sys/internal/ui/mounts` from `bao kv`
commands is the CLI's mounts preflight (CLI ≥2.7.1 sends it even with `-mount=`
and even as root — use `bao read` for a direct GET), not proof of a missing
credential.

**Pop-up accounting is the acceptance test.** One prompt at most per 6h
session window for `bao:auth` (zero while `mise run cluster:bao-session`'s child
is live), zero for every command that runs after it, and zero for the
materializers themselves (they read OpenBao, not the keyring). A prompt on every
command is the defect, and `mise run cluster:bao-session status` is how the
cache is measured: policy, accessor, remaining TTL and path — names and shapes,
never a value.

## References

- `docs/conventions/github-cli-standard.md` — `gh` profiles, credential
  classes, redaction, preflight refusals.
- `docs/guides/gt-agent-skills.md` — `gt` rules, wrapper, runbook.
- `docs/conventions/forgejo-token-lifecycle.md` — env-only operation,
  mint-use-DELETE, the pre-approved scope matrix, the admin mint route.
- `docs/adr/111-host-credential-provisioning-under-one-unlock.md` — D1-D8: what
  the one unlock authorizes, and which parts are controls versus records.
- `.agents/skills/bao-operator/SKILL.md` — authenticating without leaking a
  token, KV v2 reads, rotation and rollback.
- `.agents/skills/forgejo-token-ceremony/SKILL.md` — human mints, agent
  plumbs.
- `docs/guides/human-vs-agentic-responsibility-matrix.md` — ceremony vs
  plumbing, per-operation authorization.
- `scripts/gh-harness.sh`, `scripts/gt-harness.sh` — the materializers.
- `scripts/bao-session.sh` — mints/reuses/reads the session child; the only
  reader of `$XDG_RUNTIME_DIR/bao-session-token`. Offline proof:
  `bash tests/scripts/test-bao-session.sh`.
- `tofu/openbao/base/policies.tf` — `agent-session-reader`, the one policy a
  session child may carry (read-only, `host/agent` subtree only).
- `odd/tasks/host-credential-standard.md` — the change that produced this
  standard (specs, decisions, log).
