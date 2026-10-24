# Forgejo Token Lifecycle (ephemeral credentials for agents)

How agents obtain a Forgejo credential with exactly the scope a track needs,
use it, and let it die — without UI clicks, without a permanent god-mode
token, and without the agent ever granting itself scopes.

Normative. The fail-fast gate is `mise run tea:check-scopes`.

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

Probed read-only 2026-10-24 via `scripts/tea-forgejo.sh api <GET> --login <name>`
(`M` = measured; `?` = unprobed — probing a write mutates, so writes stay `?`
until proven by a real operation and recorded with date).

| login | user | repo | issue op | read:user | read:repository | read:issue | write:* |
|---|---|---|---|---|---|---|---|
| `athanor` (`:9443`, `forgejo_admin`) | admin svc | all | CI/agent default | M granted | M granted | M granted | ? unprobed |
| `local` (`localhost:3000` via wrapper, `forgejo_admin`) | admin svc | all | wrapper default | M granted (added at 2026-10-24 rotation; `tea` requires it to validate a login) | M granted | M granted (read side) | `write:issue` M granted (2026-10-24 rotation, token `local-2026-10-24-e`); other writes ? unprobed |

The machine-readable copy of this table is
`scripts/tea-check-scopes.manifest` (granted = listed; missing = fail closed).
Update both in the same commit when a scope is proven.

## Ephemeral lifecycle (mint-use-DELETE)

No token TTL was found in the Forgejo docs read for this standard (assumed
absent; verify against the instance swagger before v1 of this doc). Therefore
"short-lived" is implemented as an explicit lifecycle, not an expiry:

1. **Mint** through one of the two paths below, with the narrowest scopes that
   cover the track (never `all`, never a permanent agent token).
2. **Export only as a session env var**, never persisted to disk
   (`~/.vault-token` and equivalents are forbidden), never pasted in chat.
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
session env var, or the human exports it directly.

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
| read repo/PR/labels state | `read:repository`, `read:issue` | covered by existing logins, no mint |
| set labels, comment, milestones | `write:issue` | (b) until sunset, then re-evaluate |
| push branches, open/edit PRs | `write:repository` | (a) — never pre-approved for (b): push power + admin user is too wide for unattended mint |
| anything else (`write:package`, `read:organization`, admin, `all`) | — | (a) only, per case |

Rationale for the split: `write:issue` cannot push code or change repo
settings; `write:repository` on the admin identity can. Unattended mint is
proportional to blast radius.

## Sunset clause (server-side path is temporary)

Path (b) exists because scope needs are front-loaded: discovery now, ~zero
later. It retires by measurement, not by inertia: when
`mise run tea:check-scopes` passes **10 consecutive agent sessions** with no
new scope required, the next session re-evaluates — keep (b) with evidence,
or retire it to path (a) only. The count lives in the broker plan's Log.

## Prohibited

- A permanent god-mode token for agents.
- Credentials in chat, in commits, in Engram, or on disk.
- The agent minting itself scopes under any path (both paths need a prior
  human act: the password run, or the pre-approved matrix + audit).
- `git push --force-with-lease` anywhere near this flow (harness policy:
  the string "force" is blocked). Plain push on shared ahead-only branches.
- Reading secret values to "verify": verify by effect (an API call works),
  never by dereferencing a value. Names, never values.
