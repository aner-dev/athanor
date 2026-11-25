# ADR-119: Identity Plane — Authelia as Single Login, Hybrid OIDC + Edge Ext-Authz

**Status:** Proposed
**Date:** 2026-11-11
**Deciders:** Operator (owner), reviewed against the SSO ODD (`odd/tasks/sso-authelia.md`)
**Technical Domain:** Security / Identity / Gateway

## Context

The internal plane now serves 23 HTTPRoute surfaces on `internal-gateway` (`*.athanor.local`) and carries **zero edge authentication**: the only `filters:` block in any route manifest is a `RequestRedirect` on headplane (`apps/headplane/base/networking/route-http.yaml:20-22`). Each UI therefore owns its own login — Forgejo native sign-in, Grafana local admin from a Secret, ntfy users/tokens, headplane session cookie — while several UIs carry **no authentication at all** (`vmui`, `vmagent`, `hubble-ui`, `flux-operator`, `blocky`, `longhorn`, `rustfs`). Per-app re-authentication is the recurring cognitive tax the owner named: one verification step should open every UI.

Two facts constrain the decision, both measured in this repo rather than assumed:

1. **The gateway can enforce external auth at the edge, per route, fail-closed.** Cilium 1.20.4 implements GEP-1494 as an HTTPRoute `ExternalAuth` filter (`infrastructure/crds/gateway-api/crds.yaml:8372-8621`; `required: [backendRef, protocol]` at `:8599-8601`). The vendored CRD bundle contains **no `failOpen` field anywhere**: fail-closed is the only defined behaviour (`:8371-8376`). There is no gateway-level policy object in 1.20 — protection is attached route by route, rule by rule.
2. **The arr wave is next.** `apps/media/` (prowlarr) is already adopted without a route (`apps/kustomization.yaml:23`); ~13 UIs follow. An auth decision made afterwards would be retrofitted into each one after the fact.

The cluster is single-node, secrets flow through ESO + OpenBao (ADR-088), storage is Longhorn, and one operator runs it. There is no HA story and no second failure domain to spend.

## Decision

**Adopt Authelia (4.39.x, official chart) as the homelab's single identity plane, under a hybrid model with one policy.**

1. **One process serves both halves.** Authelia exposes `/api/authz/ext-authz` as a first-class `ExtAuthz` implementation *and* a first-party OIDC 1.0 provider. Edge enforcement and OIDC issuance are the same deployment, the same user file, and the same `access_control` policy — never two systems.
2. **Hybrid by app capability, uniform by policy.** Apps that speak OIDC (Forgejo, Grafana) authenticate against Authelia's OIDC provider; apps that do not (or that have no auth today) are protected by an `ExternalAuth` filter on their route. Both paths resolve against one `access_control` block with `default_policy: deny` and ordered rules in git: no admin-UI state to reconstruct after a rebuild.
3. **Single sign-on scope is the internal `*.athanor.local` plane.** The session cookie domain is `athanor.local` (no leading dot: RFC 6265 §5.2.3 makes Domain=athanor.local cover every subdomain, and the chart derives authelia_url from subdomain + domain, so a literal leading dot would render https://auth..athanor.local), which is what makes one verification step cover every UI. The external plane (`*.athanor.fyi`, apex `athanor.fyi`) is **out of scope**: two registrable domains cannot share one cookie, and its routes are either public static sites or a Tailscale coordination API. Widening the plane later is a cookie-domain change, not a redesign.
4. **Edge enforcement is route+rule scoped.** Each protected route carries `filters[].externalAuth` with `protocol: HTTP`, `backendRef` → the Authelia Service, `http.path` `/api/authz/ext-authz/`, and response headers `Remote-User`, `Remote-Groups`, `Remote-Name`, `Remote-Email`.
5. **State is small and git-defined.** Users come from the `file` backend with argon2id hashes stored in OpenBao and projected by ESO (ADR-088) — never in git, never in an admin UI. Sessions live in Authelia's `local` (SQLite) store on `longhorn-strict-local` (ADR-023/104 class governance); no Redis, no PostgreSQL.
6. **Fail-closed is accepted, not mitigated in-band.** If Authelia is unreachable, every protected route returns 403 — the correct behaviour for a verified login, and a knowingly worse blast radius than per-app credentials. The mitigation is out-of-band and route-scoped: **break-glass is the GitOps revert of one filter** on one route, plus the per-app native credentials that stay configured and reachable (see Consequences). No gateway-scoped switch exists, because the external gateway is internet-reachable.
7. **Excluded surfaces, by design and recorded here so they are not re-litigated per app:**
   - **OpenBao UI** (`bao.athanor.local`): it is the break-glass root of trust and the store that feeds Authelia's own secrets. Gating it behind Authelia would make recovery circular. It stays outside the perimeter.
   - **ntfy** (`ntfy.athanor.local`, TCP `ntfy-tls` `:9444`): clients present bearer tokens from a phone or CLI, never a session cookie; the existing README already forbids fronting it (`apps/observability/ntfy/base/README.md:176-180`).
   - **Machine endpoints**: `registry.athanor.local`, Forgejo's git-over-HTTPS API, and the L4 lanes (`forgejo` SSH `:2222`, `ntfy-tls` `:9444`). `ExternalAuth` is HTTP-only, and no machine client can complete an interactive redirect.
   - **Unauthenticated public surfaces**: `personal-site`, `portfolio-site`, and the `headscale` API route on `external-gateway`.
8. **Rollout order is part of the decision** (each step independently revertable):
   1. engine + gateway pattern on the disposable `k3d-local-dev` lane, then Authelia live with **no** protected route;
   2. OIDC-native apps (Grafana, Forgejo) — native login stays enabled, so the failure mode is "log in the old way";
   3. read-only, currently-unauthenticated UIs (`vmui`, `vmagent`, `hubble-ui`, `flux-operator`) — no native login is lost, so this is where edge enforcement pays first;
   4. arr UIs, bound at route creation as they land (`apps/media/` onward) — never retrofitted later.
9. **One cluster-wide policy edit is authorized:** Authelia listens on its documented default **9091**, which the gateway-Envoy egress lane does not permit today (`ccnp-entity-ingress-gateway-envoy.yaml:35-48` allows 80, 3000, 4000, 8080, 8200, 9001, 9080). The lane gains `9091` with the reason recorded inline, because the ext-authz hop is a route port and the list is meant to be legible per purpose.

## Consequences

**What this buys.** One verification step opens the internal plane, including UIs that had no auth at all. The perimeter becomes declarative and reviewable: protecting a new app is one filter in its route plus one policy rule, not a per-app auth integration. Apps that speak OIDC keep native, app-level authorization decisions; apps that do not are covered anyway.

**What it costs.** A single process in front of every protected UI: Authelia down means 403 everywhere it is attached, on a node with no HA. That is accepted with a route-scoped revert as the recovery path, and the drill and its timing are tracked in the ODD (`odd/tasks/sso-authelia.md`, T5). The `k3d-local-dev` 200/302/401/403 matrix is the gate that proves the Cilium↔Authelia combination works before any live route depends on it — Cilium's GEP-1494 support is recent (merged 2026-05-21) and Authelia documents Envoy Gateway, not Cilium, so this is **unproven until measured**.

**What stays unmeasured here.** Authelia publishes no minimum resource footprint; sizing follows the house "pequeño" tier (`docs/conventions/hardware-limits.md:44`) and is corrected from live usage rather than claimed. The session store's write rate under one operator has not been measured either.

**What must not drift.** The exclusions in Decision §7 are load-bearing: protecting OpenBao would remove the recovery path, and protecting ntfy or the L4 lanes would break clients that cannot present a cookie. Break-glass stays route-scoped; a gateway-level bypass would be a different decision with a different ADR.

## Considered Options

- **Authentik** — also serves both halves, through a separable outpost (`/outpost.goauthentik.io/auth/envoy`, port 9000) and has richer flows/stages. Rejected for now: PostgreSQL is mandatory (the chart's bundled instance is self-declared non-production), which for one node means CNPG plus a backup lane plus a second stateful failure domain before any UI is even protected. The correct choice if policy needs to grow into per-app flows and a UI-driven admin surface.
- **Keycloak 26.8 + oauth2-proxy** — the enterprise IdP, with realm import, token exchange and K8s SA federation. Rejected: Keycloak has no forward-auth/ext_authz surface of its own, so the edge half becomes a second component to run, watch and break-glass; heaviest option by far for one operator.
- **Zitadel (+ Dex) or Kanidm + oauth2-proxy** — smaller or more modern IdPs, both needing a companion for the edge half. Rejected on the same structural ground: the hybrid's whole point is one process behind one policy. Reconsiderable if the edge half is ever declared unnecessary (all UIs OIDC-native), where Kanidm's Rust footprint would be the interesting bake-off.
- **oauth2-proxy + any IdP** — the classic shape, but it puts the redirect/cookie semantics in a third component, and it is not an `ExtAuthz` implementation either.
- **No SSO; keep per-app logins** — honest, zero new blast radius, and it is the status quo today. Rejected because the arr wave would multiply the per-app tax by ~13 and leave the unauthenticated UIs unauthenticated.

## Amendment 2026-11-16 — enforcement, classification and the second factor

The decision above did not change. What follows records how it became enforceable, and the cases the
original text left unclassified.

1. **§4 is now executable, not aspirational.** `docs/conventions/identity-plane-coverage.md` holds one
   row per internal hostname with a **mandatory** `policy` column, and
   `tests/scripts/test-identity-plane-coverage.sh` cross-checks that table against the route filters
   and the rendered `access_control` rules. It runs as a **GATE** in `pr-gate.yaml` under the
   repository's baseline doctrine (zero NEW failures; a stale baseline entry also fails). A route
   that lands without a contract row or without its filter cannot merge. The first runs found
   `rustfs`/`vpn.athanor.local` drifted to `one_factor` while the contract calls them machine
   endpoints, `vmagent` named in §8.3 with no filter, and a route (`radarr`) that arrived on main
   after the census.
2. **Attaching a route is four things.** The ACL rule, the `ExternalAuth` filter, a `ReferenceGrant`
   naming the consumer namespace (Gateway API refuses a cross-namespace `backendRef`), and — only
   where the namespace restricts egress — an egress lane to the IdP. Every missing piece presents as
   a gateway `500`; only the route status separates them. Measured twice on 2026-11-16.
3. **§8.3 is complete.** `vmui`, `vmagent`, `hubble-ui` and `flux` are gated. `longhorn.athanor.local`
   is hereby classified, which the original text omitted: it manages volumes, snapshots and replicas,
   so it is `two_factor`, not a read-only surface. It is gated and the step-up is proven.
4. **Second-factor scope and cost.** Authelia offers TOTP (enrolled, no hardware) and WebAuthn
   (posture declared: attestation `none`, `user_verification` required, backup eligibility prohibited,
   passkey-as-first-factor still experimental and off). The scope is deliberately narrow: exactly one
   surface, the Longhorn console, demands `two_factor`. The operational demand is governed by session
   lifetime and `remember_me`, not by the number of gated apps — the prompt appears on entry to a
   `two_factor` rule, not on every app. There is no `rp_id`/`origin` setting: the relying party is
   derived from the request origin.
5. **Storage consequence.** Second-factor enrolments live only in Authelia's `db.sqlite3`, which also
   holds OIDC session state. That database is therefore a backup target: losing it invalidates
   sessions and forces re-enrolment. No external store exists for TOTP secrets.
6. **OIDC-native clients need a pod-reachable issuer.** The Gateway is an L7 load balancer that
   pod-originated traffic cannot reach (upstream hand-off open, no date), so an in-cluster TLS
   endpoint serves `https://auth.athanor.local` by ClusterIP with the same `Host` and
   `X-Forwarded-Proto` the Gateway would set. Each `oidc` client consumes it with `hostAliases`, CA
   trust from trust-manager, and **two** identity lanes (its identity on the issuer, and the bridge's
   container port on its own egress list — `toPorts` matches post-DNAT). **Retirement condition**: the
   bridge and its lanes are deleted once pod-to-Gateway works; it is a workaround with an expiry, not
   architecture.
7. **The session window is a product decision with a security price.** The decision above made one
   login cover the plane by sharing the cookie domain (`athanor.local`), but the window shipped at
   `inactivity: 5 minutes` / `expiration: 1 hour` — shorter than reading one log, so the session died
   mid-task and every UI asked again. Measured symptom: "I have to log in twenty times", while the
   mechanism was working exactly as configured. The window is now `inactivity: 12 hours` /
   `expiration: 7 days` / `remember_me: 1 month`, and both browsers must let the cookie survive a
   restart: `content.cookies.store: true` in qutebrowser (its global `accept: never` still bounds
   *which* sites may set a cookie, so persistence does not widen the surface) and
   `privacy.clearOnShutdown_v2.cookiesAndStorage: false` in Zen. Two consequences are accepted
   knowingly: an unlocked or stolen browser profile keeps the internal plane open for the window, and
   the second factor of a `two_factor` route rides the same session, so seven days is also seven days
   of elevated Longhorn. There is no machine-uptime concept to bind to; a long absolute expiration is
   the honest mapping of "until the machine shuts down".

## Amendment 2026-11-25 — the egress port set is not an SSOT

The parenthetical in §9 enumerated the `ccnp-entity-ingress-gateway-envoy` egress ports as a snapshot for legibility. It is a reading taken at writing time, not a contract: each port is added where a route needs it, with its reason recorded inline in the policy, and the policy file is the only SSOT for the set. Two routes have since needed ports the §9 list does not name — `9091`, this ADR's own ext-authz hop (already stated there), and `9000`, the RustFS S3 API listener behind the `s3.athanor.local` route that phones and Museum use for presigned URLs (ADR-147; `odd/tasks/ente-photos-deployment.md` T12). The closed task record `odd/tasks/sso-authelia.md` keeps its own snapshot verbatim, as history.

## Related ADRs

- ADR-050 (exposure axis) and ADR-026 (gateway placement) — the routes gaining filters sit on `internal-gateway`, not the internet-reachable external one.
- ADR-061 / ADR-081 (peer-selector standard and its executable gates) — the Authelia namespace CNP and its egress lane follow the lane forms and whitelist pre-check.
- ADR-088 (secret payload contract) — Authelia's material (session `encryption_key`, `jwt_secret`, OIDC client secrets, the users file) is declared in `secrets/contract.yaml` as `<app>-<responsibility>` payloads, projected by ESO.
- ADR-113 (chart vehicle) — Authelia ships an official maintained chart, so the vendor chart wins over app-template.
- ADR-023 / ADR-104 (storage class governance) — sessions on `longhorn-strict-local`, backed by the Longhorn recurring-job lane.
- ADR-115 (agent exec lanes) — an SSO operator skill that reads secrets must respect the read-only class boundary.
