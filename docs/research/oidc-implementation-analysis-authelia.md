# OIDC implementation analysis — Authelia (single-user + Jellyfin/Roku)

Date: 2026-11-12. Companion to `sso-engines-dev-prod-2026-11.md` and
ADR-119 (`docs/adr/119-identity-plane-authelia-hybrid-sso.md`).
Status: decisions recorded; ADR-119 §7 amendment proposed (not yet applied).

## Operator constraints (verbatim)

- "mi madre solo usa jellyfin app en su roku TV de la TV/television que tenemos."
- "nada de forgejo y demas services son usados por mas users" — single-user
  operation beyond Jellyfin.
- "jellyfin tiene que ser desbloqueado una vez por el user general 'admin'"
  — in-app profiles (operator admin + mother) stay the authorization layer
  inside Jellyfin.

## D1 — Jellyfin is excluded from edge protection (Roku class)

The Roku app is a non-browser API client: it calls the Jellyfin API directly
and cannot complete the interactive redirect to `auth.athanor.local` nor
present the Authelia session cookie. Attaching an `ExternalAuth` filter to the
Jellyfin route would break login on the TV.

This is the same exclusion class ADR-119 §7 already records for ntfy and
registry ("no machine client can complete an interactive redirect").
Jellyfin-with-Roku belongs in that list. Control stays where it already is:
Jellyfin native auth (one admin unlock, per-profile PIN/password).

Proposed follow-up (not done here): append Jellyfin to the §7 excluded
surfaces as the "browser-less API clients" case, alongside ntfy/registry.

## D2 — No Authelia user for the second human

Because D1 keeps the mother off the edge entirely, she needs no Authelia
identity. Edge credentials: exactly one human (the operator). This also
retires the earlier "one Authelia user per human" guidance for this household:
it applies only to humans that cross the edge, and here there is one.

## D3 — No per-user/per-group ACL (`subject:` rules) in this slice

Correct as-is: with one edge identity, "authenticated" and "authorized" are
the same set on every protected route, so domain-tier rules (bypass vs
`one_factor`) exhaust the policy space. No `subject:` rules are declared.

Trigger that earns granular ACL (unchanged from analysis): the day a route
makes the operator think "this is not for everyone with a login" — e.g.
infra UIs at `two_factor` + `group:admins` while media stays `one_factor`,
or a guest/temporary identity. Until then, adding subjects is complexity
without a second subject to distinguish.

## D4 — OIDC clients deferred (Grafana, Forgejo later, not now)

State: provider already `enabled: true` with `clients: []`
(`apps/authelia/base/helm-release.yaml`). Deferring costs no rework: adding
one client later is ~15 minutes (client_id + ESO-projected secret +
redirect_uris + scopes) once the engine is proven live.

Why defer for a single-user household:

- The payoff of OIDC here is convenience (no KeePassXC fetch after the edge
  login; app knows *who* via claims for Grafana role mapping), not access
  control — there is nobody to map roles for yet.
- The edge pattern (forward-auth on read-only, currently-unauthenticated UIs)
  is where the perimeter pays first (ADR-119 §8 order); OIDC binds naturally
  after the engine answers (T9d), never before.
- Jellyfin core speaks no OIDC (only a third-party plugin — rejected as an
  identity-plane dependency), so nothing in the deferred set unblocks the
  mother's use case.

When to reconsider: the first week the password-fetch friction
outweighs 15 minutes per client, or the day a second edge human appears.

## OIDC client shape (for the later slice, reference only)

Per client: `client_id`, `client_secret` (generated, ESO-projected like the
other Authelia material per ADR-088), `redirect_uris` (app `/oauth2/callback`
or equivalent), scopes (`openid profile email groups` where the app consumes
groups), `claims_policy` only if the app needs group names for role mapping
(Grafana). Nothing here changes `access_control` tiers or the cookie domain.

## Sources

- Operator statements above (2026-11-12 session).
- ADR-119 §§2–3, 7–8; `apps/authelia/base/helm-release.yaml` (`access_control`,
  `clients: []`); `sso-engines-dev-prod-2026-11.md` §1b (blast-radius context
  for per-client tokens).
