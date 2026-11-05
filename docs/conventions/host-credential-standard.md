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
| `bao` root | KeePassXC entry `openbao root token`, per operation | `eval "$(mise run bao:auth)"` | a persisted token, an rc-file export |

The two materializers (`gh-harness.sh`, `gt-harness.sh`) are the *only* places
a credential is read from OpenBao for a CLI. They print names, never values,
and they exec the child CLI with the credential in its environment.

## 4. Authorization boundaries

- **The root token is the human's act, per operation.** The agent asks; it
  never assumes an authorization carries over to the next operation.
- **`BAO_TOKEN` is transport, not state.** `eval "$(mise run bao:auth)"` in
  the shell that runs the operation, or an inline substitution for a single
  command. The export dies with the process that owns it; it is never written
  to a file, never added to a shell rc, never passed through argv, and
  `~/.vault-token` stays forbidden.
- **`bao:auth` is on-demand only.** It is never sourced ambiently (`_.source`,
  shell rc, direnv): the root token must not be present in every shell.
- **Exactly one credential in play.** A materializer refuses to run when a
  token is already set in the environment (`GH_TOKEN`, `GITHUB_TOKEN`,
  `GITEA_TOKEN`) instead of silently overriding it.
- **Ceremony is human, plumbing is the agent's.** The human mints, rotates and
  authorizes; the agent reads, injects into one process, and never prints.
  See `docs/guides/human-vs-agentic-responsibility-matrix.md` and
  `.agents/skills/forgejo-token-ceremony/SKILL.md`.

## 5. Forbidden

- `secret-tool` for anything except the `openbao root token` lookup inside
  `mise run bao:auth`. A second KeePassXC entry consulted by an agent flow is
  the defect, not the workaround.
- Any agent command whose credential resolution ends in the OS keyring.
- `gh auth token` and `gt auth token` — both print the secret. Diagnose auth
  with `gh auth status` (names only) or `mise run gt:doctor`.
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

## 6. Seeding the host plane (human ceremony)

The host plane lives **outside** the cluster payload contract: `secrets/
contract.yaml` describes `k8s/...` records that External Secrets Operator
projects into namespaces, and host-plane records are never ESO-projected. They
are written once by the human with `bao kv put` (values never echoed, never
pasted) and rotated by the human.

| Record (API path) | Properties | Consumer |
|---|---|---|
| `secret/data/host/agent/gh` | `github_human_token`, `github_issue_filer_token`, `github_notifications_token`, `github_app_private_key`, `github_app_id`, `github_app_installation_id` | `scripts/gh-harness.sh` (runbook: `docs/guides/github-credentials-runbook.md`) |
| `secret/data/host/agent/gt` | `forgejo_admin_token` (the `gt` CLI credential for account `forgejo_admin`), `forgejo_registry_token` (the registry PAT `podman login` uses) | `scripts/gt-harness.sh`, `mise run podman:login` |

The canonical read, verified by request-path probe (OpenBao 2.7.1: `-mount`
selects the mounts lookup only, the key is used verbatim as the API path, so
the `data/` segment is explicit):

```sh
bao kv get -format=json -mount=secret secret/data/host/agent/gt \
  | jq -r '.data.data | keys[]'          # property NAMES only, never values
```

## 7. Verification (by effect, never by value)

```sh
mise run gh:whoami                       # profile, host, account — no values
mise run gt:doctor                       # :443 health + gt auth status — no values
mise run gt:agent -- issue list --limit 1
mise run podman:login                    # succeeds without a secret-tool read
```

A successful API call **is** the proof the credential worked. Two measured
traps: an empty read is not a measurement (`sha256` of empty input is
`e3b0c44298fc1c14`), and a `403` on `sys/internal/ui/mounts` means the path
lacks its `secret/` mount rather than "no credential".

**Pop-up accounting is the acceptance test.** One prompt at most for
`bao:auth`, zero for every command that runs while that export lives, and zero
for the materializers themselves (they read OpenBao, not the keyring).

## References

- `docs/conventions/github-cli-standard.md` — `gh` profiles, credential
  classes, redaction, preflight refusals.
- `docs/guides/gt-agent-skills.md` — `gt` rules, wrapper, runbook.
- `docs/conventions/forgejo-token-lifecycle.md` — env-only operation,
  mint-use-DELETE, the pre-approved scope matrix.
- `.agents/skills/bao-operator/SKILL.md` — authenticating without leaking a
  token, KV v2 reads, rotation and rollback.
- `.agents/skills/forgejo-token-ceremony/SKILL.md` — human mints, agent
  plumbs.
- `docs/guides/human-vs-agentic-responsibility-matrix.md` — ceremony vs
  plumbing, per-operation authorization.
- `scripts/gh-harness.sh`, `scripts/gt-harness.sh` — the materializers.
- `odd/tasks/host-credential-standard.md` — the change that produced this
  standard (specs, decisions, log).
