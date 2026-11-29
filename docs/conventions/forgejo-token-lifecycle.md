# Forgejo Token Lifecycle (ephemeral credentials for agents)

How agents obtain a Forgejo credential with exactly the scope a track needs,
use it, and let it die — without UI clicks, without a permanent god-mode
token, and without the agent ever granting itself scopes.

Normative. The fail-fast gate is `mise run gt:check-scopes`.

The other half of this document's subject — **obtaining** a token instead of
spending one — is governed by ADR-111
(`docs/adr/111-host-credential-provisioning-under-one-unlock.md`). The commands
are `mise run host:mint` (request/mint/status) and `mise run host:revoke`; the
top of `scripts/host-mint.sh` is the flag SSOT. This file states the scope
model and the lifecycle, never the flag reference.

## Why this exists

Fresh cases 2026-10-24 (PRs #133/#134): the agent ran
`tea pulls edit 134 --add-labels "type:refactor"` mid-flight and got
`token does not have at least one of required scope(s): [write:issue]`.
Labels live under the `issue` scope group (`issues/*`, `labels/*`,
`milestones/*`; see `https://forgejo.org/docs/latest/user/authentication/token-scope/`).
The human went to the UI. Principle: the human authorizes operation + scope
once; the agent gets an ephemeral credential with that scope, uses it, and it
expires.

## Scope model (what the agent must know)

- Scopes are per route group, `read:X` (GET) / `write:X` (POST/PUT/PATCH/DELETE
  + GET). A scope is required even for public repos.
- Labels, milestones and issue comments are **one group**: `read:issue` /
  `write:issue`. There is no label-only scope.
- Repository files, PRs and releases are `read:repository` / `write:repository`
  (except `/repos/issues/*`, which belongs to `issue`).

## Measured login x scope matrix

Probed read-only 2026-10-30 via `scripts/gt-forgejo.sh api <GET>`
(`M` = measured; `?` = unprobed — probing a write mutates, so writes stay `?`
until proven by a real operation and recorded with date).

| account | user | repo | issue op | read:user | read:repository | read:issue | write:* |
|---|---|---|---|---|---|---|---|
| `forgejo_admin` (`:443`, keyring) | admin svc | all | CI/agent default + wrapper default | M granted | M granted | M granted | `write:repository` M granted (2026-10-29, Forgejo PR #200); `read:package` M granted (2026-10-30, registry listing); other writes ? unprobed |

The machine-readable copy of this table is
`scripts/gt-check-scopes.manifest` (granted = listed; missing = fail
closed). Update both in the same commit when a scope is proven.

That file records what an account **holds**. What an agent may **mint** is a
different question, answered by `scripts/host-mint.manifest` (the ceiling,
ADR-111 D3). `scripts/host-mint.sh status` asserts granted ⊆ ceiling, so the
two files cannot drift silently.

Historical (`tea`, retired 2026-10-30): `athanor` carried
`read:user read:repository read:issue write:repository`; `local`
(read-scoped, retired 2026-10-29) carried `read:user read:repository
read:issue write:issue`. See the pre-migration revision of this file.

## Ephemeral lifecycle (mint-use-DELETE)

No token TTL exists — `CreateAccessTokenOption` carries only `name`,
`scopes` (plus an optional `repositories` restriction; verified against the
struct source and schema 2026-10-25, no expiry field in any version read).
Therefore "short-lived" is implemented as an explicit lifecycle, not an
expiry:

1. **Mint** through one of the two paths below, with the narrowest scopes that
   cover the track (never `all`, never a permanent agent token). Prefer the
   `repositories` restriction to `forgejo_admin/athanor` where the needed
   scopes allow it (`read`/`write:repository`, `read`/`write:issue` — verify
   against v15.0.5 before relying on it).
2. **Session env var is transport — and `gt` CAN run diskless** (verified
   2026-10-30, gt 0.2.0: `GITEA_TOKEN` + `GITEA_CLI_HOST` replace the stored
   credential with no persisted login — resolves `gitea/tea#1149`). So the
   ephemeral strategy is env-only operation: the minted value travels as a
   session env var, is never written to disk, and DELETE still closes the
   lifecycle (a token without a recorded delete is an incident, not tech
   debt). (`~/.vault-token` and equivalents stay forbidden; chat pasting stays
   forbidden. `gt auth token` PRINTS the token — never run it to "verify".)
3. **DELETE after use.** The mint is not done until the delete is confirmed.
   A token without a recorded delete is an incident, not tech debt.

## Mint paths (two, and only one of them is unattended)

### (a) Agent mint through the admin token API (default)

Forgejo **17.0.1** — the version this cluster runs — exposes the admin token
routes:

```
POST   /api/v1/admin/users/{username}/tokens      create, returns the value once
GET    /api/v1/admin/users/{username}/tokens      list, metadata only
DELETE /api/v1/admin/users/{username}/tokens/{id} revoke by id
```

Admin-token-authenticated and explicitly **not** requiring Basic auth
(`upstream:routers/api/v1/admin/user_token.go` and its route registration in
`upstream:routers/api/v1/api.go`, verified at tag `v17.0.1`). No password, no UI, no
cluster write. The whole `/admin` group additionally requires the **Admin
scope category** on the calling token (`tokenRequiresScopes(Admin)` in the
same file) at Write level for POST/DELETE (`requiredScopeLevel`).
Consequence, measured live 2026-11-06: the stored bootstrap credential must
carry `write:admin` — a site-admin account alone answers 403. That scope is
human-issued only (UI, once): it is never minteable — the structural refusal
of the admin group covers every `--scope` the wrapper accepts — and the
seven-scope bootstrap set is `read:user read:repository read:issue
read:package write:repository write:issue write:admin` (§6 of the host
credential standard). The older claim in this file — "with a token alone, the agent
**cannot** mint" — was true of `POST /users/:name/tokens` (which does require
the user's password, `codeberg.org/forgejo/forgejo/pulls/9070`) and false of
the admin route; it is corrected here because a stale prohibition sends agents
to path (b)-style workarounds.

The wrapper is `scripts/host-mint.sh` (`mise run host:mint`):

```sh
mise run host:mint -- request --account forgejo_admin \
  --scope write:issue --purpose "odd/foo T3"        # prints the request + nonce
mise run host:mint -- mint --account forgejo_admin \
  --scope write:issue --purpose "odd/foo T3" --ack <nonce>
```

What is enforced, in order, before any network call: the ceiling manifest present
(`scripts/host-mint.manifest`); the scope syntax (`all`, the `admin` group and
wildcards refused structurally); the target account present in the manifest and
every requested scope inside that account's ceiling; `BAO_TOKEN` present (one
authorized unlock); the `--ack` nonce matching the request recomputed from these
arguments; the admin credential present in OpenBao (`secret/data/host/agent/gt`,
`forgejo_admin_token`). Steps 1-3 are argument validation over a public file and
leak nothing, so an impossible request is refused without costing a human pop-up;
the gate still precedes any network call and any vault read. Each refusal is
exit 2 with a names-only message.

**An ack is a decision, not a control** (ADR-111 D2). It records that a human
saw the exact request — account, scopes, purpose, delete plan — in the driving
plan's Log. It cannot stop a determined caller, and the script does not pretend
to: the *controls* are the manifest ceiling, the vault gate and the audit line.
A request whose arguments change does not inherit an earlier yes, because the
nonce is derived from the arguments; a request whose arguments do not change is
the same request, and re-acking it is the point.

Audit line per mint, on stderr, metadata only — account, scopes, purpose, token
id, fingerprint of the value, never the value:

```
host-mint: audit account=<account> scopes=<a,b> purpose=<text> token_id=<id> fingerprint=<12 hex>
```

The token id in that line is what `mise run host:revoke -- <id>` deletes. The
minted value itself goes to stdout exactly once, for the calling process to
capture; it is never written to a file, a log, or a plan.

### (b) Human password via API (the exception)

`POST /users/:name/tokens` requires Basic auth **with the user's password** —
a token (or OAuth2 token) as the password is rejected by design
(`codeberg.org/forgejo/forgejo/pulls/9070`; privilege-escalation block). Use
this path when the need is outside every ceiling in
`scripts/host-mint.manifest`, or for an account the agent's admin credential
does not cover. The human runs:

```sh
curl -s -u <user> -H "Content-Type: application/json" \
  -d '{"name":"<session-purpose-YYYY-MM-DD>","scopes":["write:issue"]}' \
  https://forgejo.athanor.local:9443/api/v1/users/<user>/tokens
```

The agent never sees the password; it receives only the minted value as a
session env var, or the human exports it directly. Register it env-only
(no persisted login needed):
`GITEA_TOKEN=<value> GITEA_CLI_HOST=https://forgejo.athanor.local gt issue list`
— or persist it to the keyring (refreshing an existing login requires `--yes`):
`gt auth login --host <instance> --with-token < token.txt`.

### Retired 2026-11-05: in-pod `kubectl exec` mint

`kubectl exec -n forgejo deploy/forgejo-forgejo -- forgejo admin user
generate-access-token -u <user> -t <name> --scopes "<scopes>" --raw` is **no
longer a sanctioned path**. ADR-111 replaced it with the admin API route above:
the same capability without a cluster write, without a pinned pod, and with a
token id that a `DELETE` can use. Its bounds were prose; the replacement makes
them a manifest the script parses. Nothing in this repo should call it again —
if a session needs a scope the admin route cannot give, the answer is path (b)
with a human at the password prompt, not a shell in the Forgejo pod.

### Pre-approved scope matrix (seed, 2026-10-24)

The ceilings in `scripts/host-mint.manifest` are what the agent may mint; this
table maps a *track need* onto a scope so the request is written correctly the
first time. Anything outside both needs a new explicit human order (path (b)).

| track needs | scopes | path |
|---|---|---|
| read repo/PR/labels state | `read:repository`, `read:issue` | covered by existing account, no mint |
| list registry packages | `read:package` | covered (fail-fast explicit, S5) |
| set labels, comment, milestones | `write:issue` | (a) — inside every ceiling |
| push branches, open/edit PRs | `write:repository` | (a) — only where the account's ceiling line lists it (today `forgejo_admin`); never widen a ceiling without a human order |
| anything else (`write:package`, `read:organization`, admin, `all`) | — | refused by `host-mint.sh` structurally; (b) per case |

Rationale for the split: `write:issue` cannot push code or change repo
settings; `write:repository` on the admin identity can. Mint power is
proportional to blast radius, and the ceiling file is where that proportionality
is written down.

## Sunset (the in-pod path retired 2026-11-05)

The old sunset clause priced the in-pod mint with a measurement: when
`mise run gt:check-scopes` passed **10 consecutive agent sessions** with no new
scope required, re-evaluate. The measurement is still the answer to "is this
rare?" — it is what makes an ack per mint affordable (ADR-111 Context table) —
but the path it guarded is gone: the admin API route replaced it outright, so
there is nothing left to sunset. New scopes now change one line in
`scripts/host-mint.manifest`, with the human order recorded in the driving
plan's Log.

## Persistent exception: renovate-bot (ODD renovate-bot-integration T1)

Long-lived service credential for self-hosted Renovate (CronJob `renovate`,
`platform=forgejo`). This is the only persistent exception to mint-use-DELETE:
a service acts hourly, so per-session DELETE does not apply. Everything else
in this document still holds (narrowest scopes, names-only,
verify-by-effect, `gt auth token` forbidden).

- Account: `renovate-bot` (non-admin, human-created). No admin identity.
- Minimum scopes: `read:repository`, `write:repository`, `read:issue`,
  `write:issue` (+ `read:package` only if changelog/registry
  reads require it; prove before adding). 2026-11-01 measured: with a
  `repositories` restriction the Forgejo UI accepts ONLY these 4 scopes —
  `read:user`, `read:package` and `organization:read` are rejected
  (`"Access tokens with specified repositories can only be used with the
  read:issue, write:issue, read:repository, and write:repository
  scopes"`). `organization:read` is unneeded here anyway (repo owned by a
  user, no org labels/teams). Token minted with these 4, restricted to
  `forgejo_admin/athanor`; `bao:converge` done (human-reported), ESO sync
  pending adoption (ns `renovate` not deployed, by design).
- Restriction: `repositories: [forgejo_admin/athanor]` where the needed scopes
  allow it. Status 2026-11-01: declared, NOT yet verified — and 2026-11-29
  measured why it stays that way: the restriction is UI-only, the admin API
  (`POST /api/v1/admin/users/{username}/tokens`, the only agent path, no
  password) does not expose it (`repositories: null` on every minted
  token), and the UI accepts it only with the 4 legacy scopes — which break
  the bot's auth (read:organization + read:user proven required 2026-11-29).
  DECISION (accepted delta, compensado): the live token carries no repo
  restriction; compensating controls are the `repositories` allowlist in
  `renovate.json` (the bot never leaves it), the egress-only CNP + gost
  sidecar lane, ESO Owner/Delete, and 90d rotation. Revisit only if Forgejo
  exposes per-token repo scoping in the admin API. Server is now 17.0.1+gitea-1.22.0 (ODD `forgejo-server-17` closed
  T0-T3, `48d1a5b3`, merged to main as `f15b9d77`; matrix re-measured reads
  OK, writes unprobed) — so the pending verification runs directly against
  17. Gate 2026-11-01: `mise run gt:check-scopes -- --user renovate-bot`
  exits 1 (account not registered in the manifest) → human creates the
  account (a provider-UI act, unchanged), then the mint is path (a) with an
  acked `mise run host:mint` against the `renovate-bot` ceiling line, and the
  agent plumbs the converge. Then record date+server here plus a row in the
  measured matrix above.
- Verified by effect 2026-11-29 vs server 17.x (R-H6 CLOSED): hourly run
authenticated, enumerated and cloned the repo, opened PRs #1138/#1139 and
managed issue #1116 — first bot PRs ever. Final scopes (admin API,
no repo restriction available there — UI-only): read:user,
read:organization, write:repository, write:issue (write:* implies read:*
for repo+issue, measured). Token id 64 live; ids 62/63 and the original
v6 (id 48) revoked post-verify. Row added to gt-check-scopes.manifest same date.
- Rotation: 90d human-triggered (the human says when; the mint itself is path
  (a) with an ack), `mise run bao:audit --live` green.
  Payload lives at OpenBao `secret/k8s/renovate/renovate` via contract + ESO
  (`refreshInterval: 1h`); see the `renovate/renovate` contract proposal
  (human-applied, `mise run bao:converge`).

## Prohibited

- A permanent god-mode token for agents.
- Credentials in chat, in commits, in Engram, or on disk.
- The agent minting a scope outside `scripts/host-mint.manifest`, or minting
  with no ack recorded in the plan. The ceiling is the control; the ack is the
  decision trail (ADR-111 D2). Both are required, neither is optional.
- A widening of a ceiling line inside the same commit that needs it: a new
  scope is a human order recorded in the plan's Log first, the manifest second.
- `git push --force-with-lease` anywhere near this flow (harness policy:
  the string "force" is blocked). Plain push on shared ahead-only branches.
- Reading secret values to "verify": verify by effect (an API call works),
  never by dereferencing a value. Names, never values.
