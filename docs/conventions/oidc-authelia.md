# OIDC Strategy — 100% Authelia, No Separate Engine

**Status:** normative for this homelab. Engine live (portal 200, edge 302s verified);
OIDC stanza and its first two clients (`grafana`, `forgejo`) land with PR #430 —
active once that merges, native login verified per app after the roll.
Decided in ADR-119; researched in `docs/research/oidc-implementation-analysis-authelia.md`
and `docs/research/sso-engines-dev-prod-2026-11.md`.

## Strategy (the one sentence)

Every OIDC flow in this homelab is served by Authelia itself — there is no
standalone IdP (no Keycloak, no Zitadel, no Authentik, no oauth2-proxy), and
there will not be one unless this document is amended with a new ADR.

## Why Authelia alone (recap, receipts in ADR-119)

1. **One process, both halves.** Authelia exposes `/api/authz/ext-authz` (edge,
   `ExtAuthz` implementation) AND a first-party OIDC 1.0 provider. One user file,
   one `access_control` policy, one session store — never two systems to keep in
   sync after a rebuild.
2. **The alternatives all add a second component.** Keycloak has no forward-auth /
   ext-authz surface (needs oauth2-proxy in front); Zitadel/Kanidm need the same
   companion for the edge half. Each companion is another deployment, another
   backup lane, another break-glass path on a single node with one operator.
3. **What Authelia is NOT matters less here.** No SAML, no LDAP, no admin-UI flows.
   With one operator and the file backend, none of those are on the roadmap; if
   per-app flows ever outgrow one policy, THAT is the moment to re-open the engine
   choice (Authentik is the named successor), not before.

## Implementation

- **Issuer:** `https://auth.athanor.local` (Authelia `authelia_url`; session cookie
  domain `athanor.local`, RFC 6265 §5.2.3). Discovery document at the standard
  `/.well-known/openid-configuration` path once the stanza lands.
- **Signing:** JWKS `key_id: authelia-oidc-rs256`, RS256 ≥ 2048 bit. Private key lives
  ONLY in OpenBao (`k8s/authelia/authelia`, `oidc_issuer_private_key`,
  `human-ceremony`), projected by ESO; HMAC secret beside it (`oidc_hmac_secret`).
- **Flows used:** authorization code + refresh tokens (what Grafana and Forgejo
  speak: login redirect, code exchange, `userinfo` for identity). No device flow,
  no SAML — not needed, not configured.
- **Client policy:** one OIDC client per app, each with its own `client_secret`
  from OpenBao — never a shared client. Redirect URIs are per-app standard paths
  (verify each at bind time in Fase 2; do not copy-paste across apps).
- **Native apps and their fallback:** Grafana (`GF_AUTH_GENERIC_OAUTH`) and Forgejo
  (`[oauth2]`) keep their native logins configured. OIDC failing means "log in the
  old way", never lockout — same S2 fallback principle as the edge.
- **Same policy as the edge:** OIDC clients and forward-auth routes resolve against
  the same `access_control` (`default_policy: deny`, ordered rules in git). The
  users file (`users_database.yml`, argon2id, OpenBao-only) is the single identity
  source for both halves.

## Native consumer checklist (Miniflux incident, 2026-11-23)

Beyond the client policy above, each OIDC-native rollout checks:

- **Issuer proxy bypass:** if the pod sets `HTTP_PROXY`/`HTTPS_PROXY` for other
  traffic, put the issuer FQDN *and* the pinned in-cluster bridge IP in
  `NO_PROXY`/`no_proxy` on the app container. Go otherwise proxies discovery and
  token legs; the symptom is a `302 /` plus `context canceled`, not a DNS error.
- **Issuer CNP consumer:** the bridge policy names the new consumer's
  namespace/identity explicitly, and the consumer's egress names the bridge's
  post-DNAT container port (`8443`, not Service `443`). See
  [in-cluster client endpoints](in-cluster-client-endpoints.md).
- **Local break-glass:** keep the app's native login configured and reachable;
  OIDC failure means "log in the old way", never lockout.
- **Bootstrap vs rotation:** `CREATE_ADMIN`-style first-boot flags do not reset
  an existing user. Rotate the payload, reset through the app's supported CLI
  (pseudo-terminal where required), then prove it through the app API; the local
  username may differ from the IdP one (`admin` vs `authelia` in Miniflux).
- **Real-path check:** follow the app's own redirect (`GET /oauth2/oidc/redirect`
  in Miniflux) into the Authelia portal and confirm the resulting session;
  discovery `200` alone is not the login proof.

Incident record: [Miniflux OIDC, proxy and DNAT TIL](../til/2026-11-23-miniflux-oidc-proxy-and-cnp-dnat.md).

## Boundaries (load-bearing, from ADR-119 §7)

OIDC never covers: `openbao` (break-glass root of trust — gating it would make
recovery circular), `ntfy` + machine L4s (bearer tokens/keys, no cookie possible),
`registry.athanor.local`, Forgejo git-over-HTTPS API paths (carve-out, not login),
public sites. These are exclusions by design, not TODOs.

## Current state vs target

- TODAY (PR #430 open): the stanza is back with the two clients, the four client
  credentials are in OpenBao and materialized, and both apps carry their native
  OIDC config. Pending after merge: the pod roll and the human login test per app.
- FASE 2: restore `identity_providers.oidc` with Grafana + Forgejo clients, wire
  app-side config, prove code-flow login per app. (Implementation in PR #430;
  the login proof is the only step that stays open.)
- FASE 3–4: remaining UIs ride the edge (not OIDC) unless an app speaks it natively
  AND the ROI holds — OIDC-native is preferred, never mandatory per app.

## References

- ADR-119 (decision + rollout order + exclusions).
- `docs/research/oidc-implementation-analysis-authelia.md` (bake-off detail).
- `apps/authelia/README.md` ("Protecting a route" mold; OIDC template lands in Fase 2).
- `odd/tasks/authelia-rollout.md` (execution tracker; Fase 2 owns the client bindings).
- `docs/conventions/ui-authentication.md` (per-route procedure) and
  `docs/conventions/ubiquitous-language.md` (`identity-plane`, `protected-route`).
