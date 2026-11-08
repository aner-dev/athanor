# ADR-111: Host Credential Provisioning Under One Authorized Unlock

- **Status:** Proposed
- **Date:** 2026-11-05
- **Deciders:** Aner
- **Technical Domain:** Security (host credentials), Agent Harness, OpenBao

## Context

`docs/conventions/host-credential-standard.md` settled *where* an agent process
gets a host CLI credential: from OpenBao, into the environment of one process,
under one authorized KeePassXC unlock (the OpenBao root token). It stopped one
step short — **who fills the record**. The answer in that document is "the
human, with `bao kv put` and a UI-minted PAT", and that answer is prose, not a
capability gap.

Three findings measured 2026-11-05 (evidence in
`odd/tasks/host-credential-provisioning.md`):

1. **Seeding is plumbing.** `bao kv put` needs `BAO_TOKEN`, which the agent
   already holds after the one authorized pop-up. The bar was the text in §6
   of the standard and the phrase "Humans do ceremonies" in
   `docs/guides/human-vs-agentic-responsibility-matrix.md`.
2. **Forgejo can be minted with a token.** `docs/conventions/
   forgejo-token-lifecycle.md` stated "with a token alone, the agent **cannot**
   mint" and offered the user's password (path a) or `kubectl exec`
   `forgejo admin user generate-access-token` (path b). Forgejo **17.0.1** —
   the version this cluster runs — exposes `POST|GET|DELETE
   /api/v1/admin/users/{username}/tokens` (`routers/api/v1/admin/user_token.go`
   and its route registration in `routers/api/v1/api.go`, verified at tag
   `v17.0.1`), admin-token-authenticated and explicitly **not** requiring Basic
   auth. No password, no UI, no cluster write — and the `DELETE` closes the
   mint-use-DELETE lifecycle that today needs a second human act.
3. **The inconsistency.** The shipped agent path already hands the agent
   `forgejo_admin`'s PAT on demand (`mise run gt:agent`), and that account is a
   site admin. Refusing the agent the *derivation* call while handing it the
   whole admin token buys ceremony, not safety: the same power, no audit trail,
   one pop-up per command.

The one genuinely impossible act is a **GitHub classic PAT** (classes C1/C1a/C3
in ADR-100): UI plus 2FA by provider design, and the Notifications API rejects
App installation tokens. That row stays human; the agentic substitute there is
the App broker (`scripts/gh-harness.sh --credential broker`) and this ADR does
not change it.

Frequency decides whether an interactive acknowledgement is affordable at all:

| Mode | Mint events | Ack cost |
|---|---|---|
| Standing token per consumer (adopted) | 2 seeds + 2 rotations/quarter + ~2 new consumers/year ≈ **12/year** | ~1 human interaction/month |
| Per-session ephemeral tokens (rejected) | every agent session, several per session ≈ **20-100/day** | unaffordable |

Consumers today: `gt` (agent CLI), `podman` (registry PAT), `renovate-bot`
(own account, own lifecycle). The lifecycle document's own sunset clause
measures "10 consecutive agent sessions needing no new scope" — the repo's data
says new scopes are rare, so the ephemeral row is not the future here.

## Decision

Adopt **provisioning as agent plumbing under one authorized unlock**, with an
interactive acknowledgement per minted credential, and four controls. D1-D8 are
normative.

1. **D1 — The authorization boundary.** One authorized vault unlock
   (`eval "$(mise run bao:auth)"`, the only KeePassXC prompt) authorizes:
   reading any host-plane credential, seeding a host-plane record, and minting a
   scoped Forgejo token. Minting additionally requires the interactive
   acknowledgement in D2. **Unattended means no mint**: no ack, no credential
   creation.
2. **D2 — What an "ack" is, honestly.** A human decision recorded in the
   session, **not** a cryptographic control. The agent prints the exact request
   (target account, scopes, purpose, delete plan) with a nonce derived from
   those parameters; the human says yes; the request and the confirmation are
   appended to the driving plan's Log. Zero pop-ups. The *technical* controls
   are the manifest ceiling (D3), the vault gate (D1) and the audit line (D7).
   An ack is never described, in code or in documentation, as enforcement — a
   human who wants enforcement removes the capability, not the prompt.
   `host-mint.sh` recomputes the nonce from the arguments it is given, so a
   changed request cannot ride on an earlier yes; it cannot make a yes
   memorable, and it does not claim to.
3. **D3 — The scope ceiling lives in a manifest, not in prose.**
   `scripts/host-mint.manifest` declares, per target account, the maximum scopes
   an agent may mint. Deny-by-default: an account absent from the file, or a
   scope outside that account's line, is refused at parse time before any
   network call. The literal `all` and every admin-class scope are refused
   structurally. `scripts/gt-check-scopes.manifest` stays the *measurement* of
   granted scopes (a different question: what the account holds, not what it may
   be given); the two cannot drift silently because `scripts/host-mint.sh
   status` asserts granted ⊆ ceiling for every measured account and exits
   non-zero on a violation. The ceiling governs what may be *minted*. What the
   wrapper *reads* with — the stored bootstrap credential — is human-issued
   (UI, once) and necessarily carries `write:admin`, because the `/admin`
   token routes require the Admin scope category at Write level for
   POST/DELETE (live 2026-11-06; lifecycle doc). That scope is never minteable
   and never appears in this file: the minting key stays strictly more
   powerful than anything it can create.
4. **D4 — Standing token per consumer, not per-session ephemerals.** Default:
   one stored credential per consumer (`forgejo_admin_token`,
   `forgejo_registry_token`), rotated on a 90-day human-triggered cycle.
   Per-session ephemeral tokens are **not** adopted: they would need 20-100
   mints/day (Context table) and the lifecycle document's own sunset measurement
   says scope needs are front-loaded, ~zero later.
5. **D5 — Create is plumbing; overwrite is rotation.** `host:seed` writes a
   record only when the record, or the requested property, is absent.
   Overwriting a present property is a rotation and requires `--rotate` plus the
   D2 ack, mirroring the converge rotate guard (`mise/tasks/cluster/
   bao-converge`, ADR-088 §9). A blind overwrite invalidates whatever consumer
   already holds that value — the 2026-10 incident that produced that guard.
   Values arrive on stdin, never in argv, and are never echoed.
6. **D6 — The host plane stays outside the ESO payload contract.**
   `secrets/contract.yaml` describes `k8s/*` payloads External Secrets projects
   into namespaces (ADR-088 §12), and host-plane records are never
   ESO-projected. This capability inherits the contract's generator and rotation
   *vocabulary* without adding a contract payload, and it does not touch
   `secrets/contract.yaml`.
7. **D7 — Mint-use-DELETE becomes machine-enforced.** Every mint emits an audit
   line carrying the target account, the scopes, the purpose, the token id and a
   fingerprint — never the value — and `host:revoke` deletes by id through the
   same admin route. The lifecycle's own rule ("a token without a recorded
   delete is an incident") becomes checkable instead of aspirational. `revoke`
   deliberately needs no ack: the safe direction must not be harder than the
   dangerous one.
8. **D8 — Provider-UI-only credentials stay human.** GitHub classic PATs
   (C1/C1a/C3) cannot be minted by any API (ADR-100). The agentic substitute is
   the existing App broker (C2). The responsibility matrix keeps those rows
   human and states the provider reason, so nobody "fixes" them later by storing
   the account password.

## Consequences

### Positive

- An agent can go from an empty host plane to a working `mise run gt:agent`
  with one authorized unlock and one recorded ack per minted credential: no
  `bao kv put` typed by a human, no PAT created in a web UI.
- The scope ceiling is executable. "The agent must not grant itself scopes" is
  now a parse-time refusal with an exit code, not an honour system.
- Every mint leaves a token id, so a leaked or orphaned credential has a
  deletion command and an owner instead of a hunt through the provider UI.
- The outdated claim in the lifecycle document ("the agent cannot mint") is
  replaced by the measured route, which removes the incentive to route around
  the standard with a password.

### Negative / Trade-offs

- **A new write capability on the host plane.** Provisioning (not consuming) is
  now agent-reachable. The blast radius is bounded by the manifest ceiling, the
  vault gate and the audit line — not by the ack, which is a decision record
  (D2). A reviewer who wants a hard stop must remove the capability, not soften
  the prompt.
- One more manifest to keep current: a new consumer needs a ceiling line before
  it can be minted, and forgetting that line is a refusal rather than a silent
  grant (intentional).
- The ack costs one human round-trip per mint (~1/month at the measured rate).
  Under a per-session-ephemeral model it would be unaffordable; that is why D4
  rejects the model rather than skipping the ack.
- The live instance and the live vault are not test targets for this capability
  while the `:443` front door is down; proof is by effect against a mock admin
  API and a mock vault, and the live confirmation stays a human-gated item.

## Related ADRs

- ADR-088 (Secret Payload Contract) — the `k8s/*` payload vocabulary this
  capability borrows without joining (D6), and the rotation-order guard D5
  mirrors.
- ADR-095 (OpenBao Adopt Alias Without Rotation) — the same "a copy is not a
  rotation" instinct, applied to host-plane records.
- ADR-100 (GitHub as Mirror and Portfolio, Credentials by Blast Radius) — the
  C1/C1a/C2/C3 classes D8 keeps human by provider design.
- ADR-080 (Read-Only Observer Identity for AI Agents) — the opposite trade-off
  for the cluster plane; this record grants a bounded *write* capability on the
  host plane and states its controls instead of assuming them.
- ADR-053 / ADR-055 (ADR lifecycle and governance) — the shape of this record.

## References

- `odd/tasks/host-credential-provisioning.md` — the plan, its specs (S1-S5) and
  the measured evidence.
- `docs/conventions/host-credential-standard.md` — the one-pop-up rule and the
  host-plane routes.
- `docs/conventions/forgejo-token-lifecycle.md` — scope model, mint paths, the
  sunset clause.
- `docs/guides/human-vs-agentic-responsibility-matrix.md` — ceremony vs
  plumbing, per-operation authorization.
- `scripts/host-mint.sh`, `scripts/host-mint.manifest`, `scripts/host-seed.sh` —
  the executable form of D1-D7.
- Upstream Forgejo `v17.0.1`: `routers/api/v1/admin/user_token.go` (admin token
  CRUD, "admin-only and does not require Basic auth") and
  `routers/api/v1/api.go` (route registration).
