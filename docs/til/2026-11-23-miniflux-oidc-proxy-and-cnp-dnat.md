# Miniflux SSO had three independent failures: edge auth, bootstrap, proxy

**Date**: 2026-11-23

## Context

`https://miniflux.athanor.local/` offered "Sign in with Authelia", but clicking it
came back to Miniflux's own login; typing a local password failed too. The ODD
task `odd/tasks/miniflux-authelia-sso.md` (S2–S7) tracked the incident. Nothing was
missing from the browser's Authelia session — three separate product behaviours
stacked up, each with its own signature.

## Surprise

### 1. Edge validation is not an app login

The live `HTTPRoute/miniflux` had only an `ExternalAuth` filter to Authelia's
`/api/authz/ext-authz/`, and the Deployment had no `OAUTH2_*` configuration.
Authelia validated the HTTP request, but Miniflux never received an identity and
correctly rendered its own login page. A successful Authelia check therefore
still ended at Miniflux's login — exactly the user's report. Fix: remove the
duplicate edge filter (one check, in the app; ADR-119), configure Miniflux's
native generic OIDC with a dedicated Authelia client `miniflux` and its client
secret mirrored into both OpenBao records, map the `groups`/`admins` claim to the
Miniflux admin role, and leave local auth enabled as break-glass.

### 2. `CREATE_ADMIN` is a first-boot flag, not a reconciliation loop

The log already said `Skipping admin user creation because it already exists
username=admin`. Rotating the OpenBao admin payload did not reset that existing
user: `POST /v1/login` with the new payload returned `401`. Fix: use Miniflux's
supported CLI `-reset-password` through a pseudo-terminal and verify with
digest-only comparison (SHA-256 prefixes, never printed values) plus `GET /v1/me`
→ `200`, `is_admin=true`. The local username is `admin`; a later local-login
attempt with the Authelia account name `authelia` was the wrong username, not a
second broken password.

### 3. The feed proxy also captured the OIDC legs

After the OIDC wiring deployed, `GET /oauth2/oidc/redirect` still answered `302 /`,
with `Failed to initialize OIDC provider ... context canceled` and
`Service Unavailable` in the pod log. Miniflux's `HTTP_PROXY`/`HTTPS_PROXY` point
at `miniflux-gost` for feeds; Go's proxy selection also applies to its own
server-side discovery, JWKS and token calls, so the issuer was dialed through
gost. Fix: set `NO_PROXY`/`no_proxy` on the app container to `auth.athanor.local`,
`10.43.250.10`, `localhost`, `127.0.0.1` — the feed proxy stays. The redirect then
became a 302 with PKCE S256 to the Authelia authorization endpoint, which 302s to
the portal; the human confirmed the UI login works.

## Two network gotchas found live

- Cilium matches `toPorts` **after DNAT**: the issuer Service exposes `443`, but
  its pod listens on `8443`. The consumer CNP must allow `8443`; a rule for `443`
  looks right and drops every OIDC leg (`Policy denied` to
  `authelia-in-cluster-issuer:8443`). See
  [A Service port is not the port Cilium matches](2026-11-16-service-port-is-not-the-cnp-port.md).
- The issuer's own CNP must list **every consumer explicitly** (namespace plus
  identity). Adding the Miniflux consumer lane was a separate change from adding
  Miniflux's egress lane; a missing entry produces a hang or timeout, not a
  `403`.

## How this class of bug hides

An in-pod `wget` with the proxy variables unset proved the issuer URL was
reachable from the right namespace — and proved nothing about the app, which
inherits different env. A discovery `200` is similarly weak: it does not exercise
token exchange or session creation. The true smoke check is
`GET /oauth2/oidc/redirect` and following its 302 into the Authelia portal, then
confirming an authenticated Miniflux session. Each of the three layers passed
some narrower check while the user-facing flow was still broken.

## Reusable rule for the harness / future skills

A native-OIDC consumer checklist must verify:

1. **One identity check** — no edge `ExternalAuth` left on a route whose app now
   owns the session.
2. **One-shot admin bootstrap vs rotation** — first-boot flags such as
   `CREATE_ADMIN` never reset an existing user; rotate through the supported CLI
   and prove it through the app API, accounting for distinct IdP and local
   usernames.
3. **Proxy bypass for the issuer host/IP** — `NO_PROXY`/`no_proxy` includes the
   issuer FQDN and its pinned bridge IP whenever the app also uses an HTTP proxy.
4. **CNP consumer lane + post-DNAT port** — consumer egress names the bridge's
   container port, and the destination CNP names the consumer explicitly.
5. **Real browser/redirect path** — follow the app's redirect into the portal;
   discovery and token probes alone are not the smoke check.

## References

- [ADR-119 — Identity plane: Authelia hybrid SSO](../adr/119-identity-plane-authelia-hybrid-sso.md)
  (§6: pod-reachable issuer and the two identity lanes).
- [OIDC / Authelia convention](../conventions/oidc-authelia.md) and
  [in-cluster client endpoints](../conventions/in-cluster-client-endpoints.md).
- [ODD task `miniflux-authelia-sso`](../../odd/tasks/miniflux-authelia-sso.md)
  (live evidence in the Log).
- [native-oidc-consumer skill](../../.agents/skills/native-oidc-consumer/SKILL.md)
  (executable form of the checklist above).
