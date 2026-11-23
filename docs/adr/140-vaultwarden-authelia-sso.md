# ADR-140: Vaultwarden Native Authelia OIDC SSO

- **Status:** Superseded by ADR-142 (Bitwarden Browser-Extension SSO with Vaultwarden)
- **Date:** 2026-11-23
- **Deciders:** Aner (operator decision recorded in `odd/tasks/vaultwarden-authelia-sso.md` L2)
- **Technical Domain:** Security / Identity
- **Supersedes:** ADR-134 (Vaultwarden Exposure Options)
- **Related ADRs:** ADR-088, ADR-113, ADR-119, ADR-134

## Context

ADR-134 accepted Option A for Vaultwarden: internal-only `*.athanor.local` exposure behind one
Authelia `ExternalAuth` filter on the browser route. The operator later rejected the edge-only UX:
opening `https://vaultwarden.athanor.local` after signing in with Authelia at
`https://forgejo.athanor.local` still asked for Vaultwarden's own email and password, and the
web-vault login offered no **Sign in with Authelia** button. The design answer is "todo debe ser
sign in with authelia": one Authelia login on the internal plane must carry into the vault UI.

The live diagnosis separates two failures. The earlier `POST /identity/connect/token` → `415` was
the edge response-header framing defect fixed in PR #837; the current `400` with
`Username or password is incorrect. Try again.` is a genuine credential rejection, not a JWT or
header artifact. Anonymous edge `GET` still redirects (`302`) to Authelia, so an already-valid
Authelia session explains why no interstitial appears. Chasing a stale KeePass payload would not
produce the missing SSO button: an edge filter proves identity to the gateway, but it never becomes
an OIDC sign-in option inside Vaultwarden's own login UI.

ADR-119 assigns one process and one `access_control` policy to both halves of the identity plane,
but assigns each app to **one** half: OIDC-capable apps speak OIDC, apps that cannot are filtered at
the edge. It is either/or, not both. The Miniflux precedent (PR #835) added a native generic OIDC
client and removed its edge filter; Vaultwarden now follows the same shape. Keeping the filter and
adding OIDC would double-enforce the same policy, keep the browser-only limitation, and leave a
route-scoped break-glass path that no longer matches the app's own login.

Upstream constraints are load-bearing (Vaultwarden 1.35+ OIDC support and Authelia's integration
guide, verified in the spec's L4 evidence): the app is configured with `SSO_ENABLED`,
`SSO_AUTHORITY`, `SSO_CLIENT_ID`, `SSO_CLIENT_SECRET`, `SSO_SCOPES` and `SSO_PKCE`; the Authelia
client is a confidential OIDC client with PKCE S256; and the redirect URI is
`https://vaultwarden.athanor.local/identity/connect/oidc-signin`. Upstream states explicitly:
"A master password will still be required and not controlled by the SSO". SSO replaces the
email/password *account authentication* step and reuses the Authelia browser session; it cannot
derive the key that decrypts the vault. No configuration removes that step.

## Decision

1. **Replace the browser route's Authelia `ExternalAuth` filter with native Authelia OIDC** for
   `vaultwarden.athanor.local`. ADR-134's Decision items 1-2 (the single `ExternalAuth` filter and
   the `ReferenceGrant` around it) are superseded by this record; its internal-only exposure,
   tailnet-for-off-LAN rule, no-public-route posture and human-vs-machine boundary stay in force.
   The edge filter and its Vaultwarden `ReferenceGrant` entry are removed in the same change that
   adds the OIDC client, per ADR-119's either/or model.

2. **Register exactly one Authelia OIDC client for Vaultwarden with this exact shape:**

   | Field | Value |
   |-------|-------|
   | Client | confidential client `vaultwarden` on Authelia's OIDC provider (`https://auth.athanor.local`) |
   | Token endpoint auth | `token_endpoint_auth_method: client_secret_basic` — the client secret is projected by ESO from OpenBao, never printed or committed |
   | PKCE | `require_pkce: true`, `pkce_challenge_method: S256` |
   | Redirect URI | `https://vaultwarden.athanor.local/identity/connect/oidc-signin` |
   | Scopes | `openid offline_access profile email` |
   | Access control | the existing `*.athanor.local` `one_factor` rule; no second policy and no `two_factor` rule for this host |

   The client secret is authored through the governed `contracts/contract.yaml` proposal procedure
   (proposal → dry-run → human apply → `bao:converge` → `bao:audit`), not by direct agent edit. No
   secret value appears in this record or any companion documentation.

3. **Configure the app for native SSO:** `SSO_ENABLED`, `SSO_AUTHORITY`, `SSO_CLIENT_ID`,
   `SSO_CLIENT_SECRET`, `SSO_SCOPES` and `SSO_PKCE` in the Vaultwarden workload. Because the pod
   cannot reach the issuer through the Gateway, it consumes the in-cluster TLS issuer endpoint with
   `hostAliases`, `NO_PROXY`, CA trust and the two CNP lanes required by ADR-119's Amendment §6 and
   the Miniflux precedent (app egress to the issuer, issuer CNP consumer).

4. **Make the web-vault login offer "Sign in with Authelia"** and reuse the existing
   `athanor.local` session: a login already completed at Forgejo or another internal app must not
   be repeated at Vaultwarden. The login page still shows a native email/password path because
   **break-glass is native login with `SSO_ONLY=false`**, as ADR-119 §6 requires; the admin token
   remains a separate operator-only break-glass, not a daily sign-in method.

5. **State the master-password constraint plainly in operator and human-facing docs:** after SSO
   authenticates the account, the Vaultwarden master password is still required to decrypt the
   vault, on every device and on every unlock. It is not an SSO claim, not an Authelia factor, and
   not removable by configuration; it must stay in the operator's human KeePassXC vault, with
   recovery codes stored outside the vault they protect.

6. **Keep implementation and proof outside this docs slice.** The manifests, contract proposal,
   durable tests, human secret-apply gate and `k3d-local-dev` validation are tasks T2-T5 of
   `odd/tasks/vaultwarden-authelia-sso.md`. No live cluster mutation follows from accepting this
   decision; the identity-plane coverage row and guides describe the target shape that those tasks
   must land.

## Consequences

### Positive

- The web vault gains the expected SSO button and reuses the one Authelia session across the
  internal plane instead of forcing a second email/password authentication.
- One identity policy remains (ADR-119): the `one_factor` wildcard serves the OIDC client, and
  removing the filter eliminates the browser-only ExtAuth path for this host.
- The `400` credential-rejection symptom is no longer the front door: the account is federated,
  while the native credential path remains explicitly recorded as break-glass (`SSO_ONLY=false`).
- The edge hop and its `Remote-*` response-header interaction disappear from the vault login POST,
  so the historical `415` failure mode cannot recur through that mechanism.

### Negative / Trade-offs

- SSO becomes a runtime dependency for new vault sign-ins when Authelia is unavailable; the
  retained native login is the recovery path, and that break-glass must be drilled in the k3d lane.
- The confidential client adds a secret to rotate and a governed contract proposal to land; an
  expired or mismatched client secret fails at the OIDC token exchange, not at the gateway.
- The master password remains unavoidable. SSO is account authentication, not key derivation, so
  the operator still has to enter it and still has to protect it outside Vaultwarden.
- This docs-only slice intentionally leaves the coverage row ahead of the manifests: the static
  identity-plane gate cannot go green for this host until T2 registers the client and removes the
  filter. No live verification is claimed here.
- Native Bitwarden API clients and mobile remain unverified. Removing the edge filter does not by
  itself authorize a native-client path or remove the master-password step on those clients.

## Related ADRs

- **ADR-119** — one Authelia process and one `access_control` policy; OIDC and edge ExtAuth are
  alternative attachment modes per app, and native login stays as break-glass.
- **ADR-134** — internal-only exposure decision retained; only its edge-filter Decision items 1-2
  are superseded here.
- **ADR-088** — secret payload contract and ESO/OpenBao projection for the confidential client.
- **ADR-113** — chart vehicle for any workload change this decision requires.

## References

- `odd/tasks/vaultwarden-authelia-sso.md` — S1-S6, T1-T5 evidence and execution guardrails.
- `docs/conventions/identity-plane-coverage.md` — per-host class/policy contract for
  `vaultwarden.athanor.local` (`oidc` / `n/a`).
- `docs/guides/vaultwarden-human-guide.md` and `docs/guides/vaultwarden-owner-gates.md` —
  operator and human-facing steps after this change.
- Authelia's Vaultwarden OIDC integration guide and Vaultwarden's `.env.template` SSO section
  (upstream facts verified in the spec's L4 evidence; not re-fetched in this docs slice).
