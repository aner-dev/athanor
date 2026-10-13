# ADR-077: Headplane Web Console for Headscale

## Status

Accepted

- **Date:** 2026-10-11
- **Deciders:** Aner
- **Technical Domain:** Networking (VPN)

## Context

Headscale ships no web UI: node enrollment, route/exit-node toggles, pre-auth keys,
user management, ACL editing, and DNS settings are CLI-only today. The upgrade track
(`odd/tasks/headscale-061-upgrade.md`) already defers `HeadscalePreAuthKey` migration
and `HeadscaleAutoApprover` + `acl_policy` adoption to follow-ups — all of which become
click-ops instead of CLI-ops with a console in place.

Web research (2026-10-11, mirrored to Engram topic `odd/headscale-closure/tasks`)
compared the three serious consoles:

- **Headplane** (`tale/headplane`, MIT, ~2.7k stars): server-side (Go + React Router),
  very active (`0.7.0-beta.2` April 2026, semver since 0.6.0), requires headscale
  ≥ 0.26. Widest surface: machine management, visual ACL/tags/groups editor, DNS and
  MagicDNS management, auth keys, audit log, backups, embedded web SSH, OIDC login
  with Headscale account linking (email-based), `api_key_path` secret-file support.
  Ranked best overall 77/100 (faun.dev comparison).
- **headscale-admin** (`OwnDing/headscale-admin`, ex-`GoodiesHQ`): stateless SvelteKit —
  the browser talks directly to the headscale API, API key lives in browser storage.
  Versions track headscale majors 1:1; 0.28 confirmed June 2026, 0.29 support unclear
  at decision time. No UI sessions, no OIDC login to the console itself, CORS handling
  required off-subdomain.
- **headscale-ui** (`gurucomputing/headscale-ui`, BSD-3): oldest (2022), slowest
  maintenance (9 commits in ~7 months; 2026.03.17 release covers headscale 28+).
  Narrowest scope: devices, users, pre-auth keys, routes/tags — no ACL editor, no
  OIDC, no DNS management. Static site pinned to `/web` on the same subdomain.

Repo constraints binding this decision: operator chart `0.5.1` (= operator `v0.6.1`)
with headscale `v0.29.4`; the API key is auto-managed by the sidecar with NO ESO
binding (headscale U3 decision — ESO would fight rotation); OIDC deferred until an
issuer exists (ADR-064 §3); per-workload DNS egress blocks are banned (ADR-037 —
`ccnp-global-dns-egress` owns DNS); CNP peer selectors follow ADR-040/061;
exposure is internal-first (ADR-064 §4); app secrets go SOPS (ADR-032).

## Decision

1. Deploy **Headplane** as THE headscale web console. `headscale-admin` stays
   documented fallback (cheapest if Headplane ever stalls); `headscale-ui` is
   rejected (narrowest scope, slowest maintenance).
2. Pin a **stable** Headplane release (semver, digest-pinned OCI
   `ghcr.io/tale/headplane`; never `:latest`, never pre-release — `0.7.0-beta`
   stays out until it goes stable). Resolve the exact tag at execution time.
3. Place it as a layer-05 app in `apps/headplane/`, reusing namespace
   `headscale-system` (which already carries `athanor.io/network-zone: infra`).
   Rationale: Headplane's only secret dependency is the auto-managed API-key
   Secret, and Secrets cannot be mounted cross-namespace — colocating avoids any
   copy/sync contraption next to the rotation-owned Secret.
4. Wire the API key **read-only**: mount Secret `headscale-sample-api-key` as a
   volume and point Headplane at it via `api_key_path`. No ESO, no ExternalSecret,
   no second Secret for it — the U3 no-fight invariant stands (a read-only mount
   follows rotation; it never contests ownership).
5. Give Headplane its own `cookie_secret` (web session encoding) via SOPS
   (ADR-032), never inline, never printed.
6. Persist `/var/lib/headplane` (sessions, OIDC links, agent state) on a small
   (`1Gi`) `longhorn-strict-local` PVC — same class rationale as the headscale
   data volume, sized to session state, not media.
7. Expose **internal-only first**: `HTTPRoute` on the internal gateway
   (hostname under `.athanor.local`, port 3000 backend), no external route until
   the OIDC + relay phase. Defer OIDC login per ADR-064 §3; the interim auth mode
   is the simplest upstream-supported one, pinned at execution — never anonymous
   without the internal-only + CNP compensating controls.
8. Scope its CNP to domain needs only: ingress envoy → `:3000`; egress to the
   headscale API (`:8080` Service) and, only when OIDC lands, `world:443` to the
   issuer. No per-workload DNS block (ADR-037 — inherited via CCNP).

## Consequences

### Positive

- Every deferred headscale follow-up (PreAuthKey migration, approvers, ACL policy,
  DNS reconciliation) gains a GUI path the day it lands — the console compounds.
- OIDC day links cleanly: Headplane maps IdP login → Headscale user by email claim,
  which is exactly the `HeadscaleUser` email field kept dummy-today by decision
  (`apps/headscale/README.md` — dummy stands until OIDC).
- Secret posture stays clean: one rotation-owned Secret, one read-only consumer,
  one SOPS secret — no new sync machinery, no browser-held keys, no CORS hacks.
- Single-namespace colocation keeps the deployment to Deployment + PVC + Service +
  HTTPRoute + CNP (+ SOPS Secret): small, reviewable, no cross-namespace RBAC.

### Negative / Trade-offs

- Heaviest of the three options: a stateful server (persistent dir mandatory) plus
  its own session secret, route, and policy — a full app, not a static bundle.
- Colocation blast radius: a Headplane misconfig shares `headscale-system` with the
  control plane. Accepted for single-node homelab; revisit if the namespace grows
  beyond console + control plane.
- Tag resolution risk: the exact pinned version is fixed at execution, not here —
  this ADR constrains the selection rule (stable, digest-pinned), not the tag.

## Related ADRs

- **Extends:** [ADR-064](064-headscale-deployment-decisions.md) (no-OIDC-first,
  internal-first exposure, pre-auth keys — this console operates inside those
  decisions, changing none of them).
- **Constrained by:** [ADR-037](037-cluster-wide-coredns-egress-ingress-baseline.md)
  (no DNS block), [ADR-040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md)
  + [ADR-061](061-cilium-peer-selector-standard.md) (CNP shape),
  [ADR-026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md)
  (gateway placement), [ADR-032](032-flux-sops-secret-management-and-decryption-strategy.md)
  (cookie secret via SOPS), [ADR-021](021-decoupled-global-issuer-and-workload-certificate-strategy.md)
  (endpoint TLS).
- **Refined by:** [ADR-078](078-headplane-cookie-secret-eso.md) (§5 `cookie_secret`
  vehicle SOPS → ESO + OpenBao; all other clauses unchanged).

## References

- Headplane repo: <https://github.com/tale/headplane/>
- Headplane docs (intro, configuration with `api_key_path`, SSO):
  <https://headplane.net/introduction>,
  <https://headplane.net/configuration>,
  <https://headplane.net/features/sso>
- headscale-admin: <https://github.com/OwnDing/headscale-admin>
- headscale-ui + 2026.03.17 release:
  <https://github.com/gurucomputing/headscale-ui>
- Dashboard comparison: <https://faun.dev/toolbox/compare-headscale-dashboards/>
