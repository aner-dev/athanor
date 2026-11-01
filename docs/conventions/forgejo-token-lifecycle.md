# Forgejo Token Lifecycle (ephemeral credentials for agents)

How agents obtain a Forgejo credential with exactly the scope a track needs,
use it, and let it die — without UI clicks, without a permanent god-mode
token, and without the agent ever granting itself scopes.

Normative. The fail-fast gate is `mise run gt:check-scopes`.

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

Historical (`tea`, retired 2026-10-30): `athanor` carried
`read:user read:repository read:issue write:repository`; `local`
(read-scoped, retired 2026-10-29) carried `read:user read:repository
read:issue write:issue`. See the pre-migration revision of this file.

The machine-readable copy of this table is
`scripts/gt-check-scopes.manifest` (granted = listed; missing = fail closed).
Update both in the same commit when a scope is proven.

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

## Mint paths (exactly two)

### (a) Human password via API (default for new scopes)

`POST /users/:name/tokens` requires Basic auth **with the user's password** —
a token (or OAuth2 token) as the password is rejected by design
(`codeberg.org/forgejo/forgejo/pulls/9070`; privilege-escalation block).
Consequence: with a token alone, the agent **cannot** mint. The human runs:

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

### (b) Bounded server-side mint (discovery phase only)

`forgejo admin user generate-access-token` runs inside the Forgejo pod
(verified flags on 15.0.5: `-u`, `-t`, `--scopes`, `--raw`). No password
needed — which is exactly why it is bounded:

```sh
kubectl exec -n forgejo deploy/forgejo-forgejo -- \
  forgejo admin user generate-access-token \
  -u <user> -t <session-purpose-YYYY-MM-DD> \
  --scopes "<allowlisted-scopes>" --raw
```

Bounds (all mandatory, no exceptions without a new human order):

- Fixed pod (`deploy/forgejo-forgejo`, ns `forgejo`), fixed subcommand, fixed
  flags. No `--scopes "all"`, ever.
- Scopes restricted to the pre-approved matrix below.
- Token value goes to a session env var only; DELETE is part of the same
  procedure (mint without a recorded delete = incident).
- Audit line per mint (metadata only: date, user, token name, scopes,
  session, delete confirmation). Values never.

### Pre-approved scope matrix (seed, 2026-10-24)

The human authorizes this matrix once; the agent mints only inside it.
Anything outside needs a new explicit human order (path (a)).

| track needs | scopes | path |
|---|---|---|
| read repo/PR/labels state | `read:repository`, `read:issue` | covered by existing account, no mint |
| list registry packages | `read:package` | covered (fail-fast explicit, S5) |
| set labels, comment, milestones | `write:issue` | (b) until sunset, then re-evaluate |
| push branches, open/edit PRs | `write:repository` | (a) — never pre-approved for (b): push power + admin user is too wide for unattended mint |
| anything else (`write:package`, `read:organization`, admin, `all`) | — | (a) only, per case |

Rationale for the split: `write:issue` cannot push code or change repo
settings; `write:repository` on the admin identity can. Unattended mint is
proportional to blast radius.

## Sunset clause (server-side path is temporary)

Path (b) exists because scope needs are front-loaded: discovery now, ~zero
later. It retires by measurement, not by inertia: when
`mise run gt:check-scopes` passes **10 consecutive agent sessions** with no
new scope required, the next session re-evaluates — keep (b) with evidence,
or retire it to path (a) only. The count lives in the broker plan's Log.

## Persistent exception: renovate-bot (ODD renovate-bot-integration T1)

Long-lived service credential for self-hosted Renovate (CronJob `renovate`,
`platform=forgejo`). This is the only persistent exception to mint-use-DELETE:
a service acts hourly, so per-session DELETE does not apply. Everything else
in this document still holds (human ceremony, narrowest scopes, names-only,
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
  allow it. Status 2026-11-01: declared, NOT yet verified for a non-admin
  account with `write:repository`+`write:issue` — verify by effect
  (restricted token lists the repo OK, is rejected outside) before relying
  on it. Server is now 17.0.1+gitea-1.22.0 (ODD `forgejo-server-17` closed
  T0-T3, `48d1a5b3`, merged to main as `f15b9d77`; matrix re-measured reads
  OK, writes unprobed) — so the pending verification runs directly against
  17. Gate 2026-11-01: `mise run gt:check-scopes -- --user renovate-bot`
  exits 1 (account not registered in the manifest) → path (b) human
  ceremony per skill `forgejo-token-ceremony` (on main): human creates the
  account, mints, converges; agent plumbs, never mints. Then record
  date+server here plus a row in the measured matrix above.
- Rotation: 90d human ceremony (path (a)), `mise run bao:audit --live` green.
  Payload lives at OpenBao `secret/k8s/renovate/renovate` via contract + ESO
  (`refreshInterval: 1h`); see the `renovate/renovate` contract proposal
  (human-applied, `mise run bao:converge`).

## Prohibited

- A permanent god-mode token for agents.
- Credentials in chat, in commits, in Engram, or on disk.
- The agent minting itself scopes under any path (both paths need a prior
  human act: the password run, or the pre-approved matrix + audit).
- `git push --force-with-lease` anywhere near this flow (harness policy:
  the string "force" is blocked). Plain push on shared ahead-only branches.
- Reading secret values to "verify": verify by effect (an API call works),
  never by dereferencing a value. Names, never values.
