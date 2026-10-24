# ODD Task: GitHub Token Broker — short-lived tokens for every consumer

**Feature:** `github-token-broker`
**Branch:** `feat/gh-token-broker` — cut from `main` after this file's commit
**Status:** Planned — executable plan, not yet implemented
**Author:** aner

## Objective

Stop handing long-lived GitHub credentials to consumers. The broker keeps the
root credential (a GitHub App private key) and issues **short-lived,
purpose-scoped tokens** on demand, so a leaked token has a bounded blast
radius instead of a 90-day life. This is the GitHub twin of the Forgejo token
broker (Engram #840/#855), and it exists because of the same complaint:
token handling is cumbersome and every consumer that holds a credential
multiplies the blast radius.

Governing doctrine: `docs/conventions/github-cli-standard.md` (classes C1/C2/C3,
profile isolation, redaction) and `docs/guides/github-credentials-runbook.md`
(how each class is minted, rotated, revoked).

## Specs (verbatim, user)

- **S1:** "el manejo de tokens y PATs en github se me hace muy cumbersome. Al
  igual que con forgejo selfhosted, preferiría hacer todo mediante cli, tener
  estandares y manuales/guides para que los agentes abran issues y demas
  interacciones necesarias."
- **S2:** "el objetivo es arquitectonico y ambiguo. Me da igual la 'topologia'
  de tokens. Esas 'mecanicas' las tenes que decidir vos. El 'core intent' es
  poder manejar TODO mediante la CLI y por agentes."
- **S3:** "Quiero diseñar el mejor setup posible y long-term focused, no un
  'pequeño fix o workaround'."
- **S4:** "Unificar en .agents/skills/." (the broker's CLI must live in the
  same skill root as the rest of the harness)

## Framing (load-bearing)

Facts established in the `gh-cli-harness` tracker (see its Log L9/L10):

- GitHub is **not** an origin here. `forgejo` is canonical; `github`,
  `github-backup` and `origin` are mirrors. The broker exists for API work
  only.
- The keyring holds **one credential per (host, account)** — upstream
  `keyring.Set("gh:<host>", account, token)`. The agent credential therefore
  cannot live in the keyring without displacing the human one.
- A GitHub App **cannot** open issues on third-party repositories and
  **cannot** read a user's notifications. So C1 (human) and C3
  (notifications) survive the App; the broker only covers what an App can do.
- A classic PAT is minted with the scopes you tick, permanently. That is the
  debt the broker exists to stop paying.

**Therefore: the broker is not a way to avoid C1 or C3.** It is the way to
stop *distributing* C2-shaped power. A consumer that needs to read a
notification still needs a credential; what the broker changes is that the
credential is derived, short-lived, attributable and revocable — instead of a
90-day secret that a consumer holds forever.

## Decision (broker mechanics — owned by the agent, per S2)

| Concern | Decision | Why |
| :--- | :--- | :--- |
| Root credential | GitHub App **private key** in OpenBao | it is the only credential that mints other credentials; a private key is not a bearer token and cannot be replayed as one |
| Issued credential | installation token, **TTL capped at 30 min** | the App's own token lives ~1h; capping below that makes revocation-by-expiry the backstop |
| Consumer auth | each consumer has its own broker credential (deny-by-default purpose table) | one consumer must not mint for another |
| Audit | per issuance: consumer, purpose, TTL, permission set, token **fingerprint** (sha256 prefix) — never the value | a leak must be attributable without the audit log being a leak itself |
| Delivery | broker → consumer over the local channel (in-cluster HTTP, or the host CLI); the value is handed to the process, never to a log, an argv or a transcript | same rule as every other credential in this repo |
| Denial | unknown purpose, over-long TTL, or a consumer asking for a repo it does not own → refuse loudly | a broker that guesses is a broker that leaks |

The broker is **not** a general-purpose secret service. It mints GitHub
installation tokens, for named purposes, with a TTL, and it records the
issuance. Nothing else.

## Design

### A. The two deployment shapes

1. **Host CLI (minimum viable, T3).** `mise run gh:token --purpose <p>
   --ttl <m>` reads the App key from OpenBao, mints an installation token,
   prints it **once** to stdout for the calling process to consume, and
   appends an audit line without the value. Same access path as
   `mise run bao:auth` (KeePassXC → secret-tool → env).
2. **In-cluster service (T4, optional).** A small HTTP service that the
   CronJobs call. It exists only if the host CLI cannot serve a consumer that
   runs in the cluster — which T5 answers. Do not build it before T5 says
   so.

### B. Purpose table (deny-by-default)

| Purpose | Repos | Permissions | Max TTL |
| :--- | :--- | :--- | :--- |
| `repo-metadata` | own repos | `metadata: read` | 15 min |
| `labels` | own repos | `issues: write` (labels) | 15 min |
| `release-publish` | own repos | `contents: write` | 30 min |
| `mirror-sync` | own repos | `contents: read` | 30 min |

Anything not in this table is refused with exit 2 and a message naming the
unknown purpose. Adding a row is a reviewed change to this document.

### C. Invariants (testable)

- I1. The root private key never leaves OpenBao and never appears in a
  response, log, argv or transcript.
- I2. An issued token is never written to disk, never logged, and never
  echoed by a task that is not the consumer itself.
- I3. Every issuance writes exactly one audit record, and that record does
  not contain the token value.
- I4. TTL > 30 min is refused. TTL <= 0 is refused.
- I5. An unknown purpose is refused.
- I6. The broker refuses to run when the OpenBao credential is unreachable,
  loudly (no silent fallback to a long-lived token).

### D. Where C3 fits

C3 (classic PAT, `notifications` only) cannot be brokered: it is not derived
from the App and it is the only credential that can read notifications. It
stays a 90-day credential in OpenBao with the expiry-header check, and the
poller holds it. The broker's job is to remove the need for *other*
long-lived tokens, not to pretend C3 does not exist.

## Tasks

| ID | Task | Specs | Route | Commit |
| :--- | :--- | :--- | :--- | :--- |
| **T1** | `docs/guides/github-token-broker.md` — protocol, threat model, purpose table, TTL policy, audit format | S1,S2,S3 | inline | `docs(gh): document the token broker protocol` |
| **T2** | OpenBao path + payload-contract entry for the App private key | S1,S3 | inline | `feat(secrets): declare the GitHub App key payload` |
| **T3** | Host CLI: `mise run gh:token` (mint, TTL cap, deny-by-default, audit) | S1,S2,S4 | delegated writer | `feat(gh): add the token broker CLI` ✅ |
| **T4** | In-cluster broker service — **only if T5 says a consumer needs it** | S2,S3 | delegated writer | `feat(gh): add the in-cluster token broker` (conditional) |
| **T5** | Consumer inventory: which consumers hold long-lived credentials today, and which the broker replaces **(HARD PREREQUISITE for T3)** | S1,S2 | inline | `docs(gh): inventory the credential consumers` ✅ |
| **T6** | Migrate the first consumer (the notifications poller, or CI) off its long-lived credential | S1,S2 | delegated writer | `feat(gh): move a consumer onto brokered tokens` |
| **T7** | Audit trail + revocation runbook (revoke one issued token, revoke the root) | S1,S3 | inline | `docs(gh): document broker audit and revocation` |
| **T8** | Tests for the invariants I1-I6 | S2,S3 | delegated writer | `test(gh): cover the broker invariants` |

T2 depends on `feat/secrets-payload-contract` landing: `secrets/contract.yaml`
and the `bao:audit` / `bao:converge` tasks do not exist on `main` yet.

## Acceptance criteria

- No consumer holds a long-lived GitHub credential that the broker could
  issue instead (or the consumer inventory explains why it cannot).
- The broker refuses an unknown purpose, an over-long TTL and a missing
  OpenBao credential, each with a distinct loud error.
- One audit record per issuance, and the audit trail contains no token value
  (proved by grep over the audit log).
- The root private key never appears in a log, a transcript, a commit or
  Engram.
- The broker's CLI is documented in the same skill root as the rest of the
  harness (`.agents/skills/gh-core/`).

## Constraints

- Never print, paste or commit a token or a private key; verify by effect.
- Never push feature work or open PRs against `github`, `github-backup` or
  `origin`.
- Repo artifacts in English; Spanish only when the target context is Spanish.
- Do not toggle RDD; follow the repo's existing delivery policy.

## Evidence (route declaration, read-only, before any edit)

- `docs/conventions/github-cli-standard.md` §2 — the class table, the keyring
  one-credential-per-(host, account) rule, the C1 scope budget.
- `docs/guides/github-credentials-runbook.md` — the C2 App provisioning
  ceremony, the OpenBao → env path, the rotation ceremonies.
- `scripts/gh-harness.sh` — the wrapper pattern the broker CLI mirrors
  (profile pinning, host allowlist, names-only output).
- `mise/tasks/cluster/bao-auth` — the host → OpenBao access pattern
  (KeePassXC → secret-tool → env, on demand, never ambient).
- `secrets/contract.yaml` + `docs/conventions/external-secrets-contract.md`
  (on `feat/secrets-payload-contract`) — the payload shape for T2.
- Engram #840/#855 — the Forgejo token broker, the twin this task mirrors.

## Log

### L1 (Original Request)
> "el manejo de tokens y PATs en github se me hace muy cumbersome. Al igual
> que con forgejo selfhosted, preferiría hacer todo mediante cli, tener
> estandares y manuales/guides para que los agentes abran issues y demas
> interacciones necesarias. Ya exporte un GH_TOKEN env var con un PAT classic
> con muchos permissions. Asi que, podrias hacer un read-only explore aca y en
> internet best practices para crear un 'harness improvement gh cli' setup?
> busca en engram para ver si ya he pensado y planificado sobre esto"

### L2 (Decision Answers)
> "el objetivo es arquitectonico y ambiguo. Me da igual la 'topologia' de
> tokens. Esas 'mecanicas' las tenes que decidir vos. El 'core intent' es
> poder manejar TODO mediante la CLI y por agentes. Abrir issues en repos
> externos siguiendo estandares y mejores practices, leer notifiaciones e
> integrarlas con mi ntfy alerts pipeline del cluster, y demas funcionalidades
> 'core' de github que no estoy teniendo en cuenta. Forgejo selfhosted es mi
> 'main' origin, github es un mirror para conseguir trabajo solamente."
> Scope: "Quiero diseñar el mejor setup posible y long-term focused, no un
> 'pequeño fix o workaround'."
> Skills root: "Unificar en .agents/skills/."

### L3 (Derivation)
This tracker was created by the `gh-cli-harness` tracker, T5, as the GitHub
twin of the Forgejo token broker (Engram #840/#855). The class split
(C1/C2/C3), the keyring rule and the OpenBao material rule were all
established there and are reused here by reference, not restated: the broker
is a distribution mechanism for C2-shaped power, not a fourth credential
class.

The decision that needed no further input from the human: the broker mints
**installation tokens** from a GitHub App private key, caps the TTL at 30
minutes, and audits every issuance by fingerprint. The forgejo twin's shape
(the user did not choose it; the same complaint and the same role produced
it) is the precedent.
