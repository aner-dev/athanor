# Identity plane coverage contract

Normative table for every hostname served by the internal gateway, derived from ADR-119. ADR-119
states the decision (§4 attach, §7 exclusions, §8 rollout); this file is the **enforceable form** of
that decision: one row per hostname, with the policy that answers when Authelia is consulted.

A hostname missing from this table is a defect, not an omission: the gate fails on it.

## The two layers (do not conflate them)

| Layer | Question | Where it lives | Failure mode when missing |
|-------|----------|----------------|---------------------------|
| **A — attach** | Is Authelia consulted at all for this host? | `HTTPRoute.spec.rules[].filters[]` with `type: ExternalAuth`, `backendRef` → `authelia-authelia:9091`, `path: /api/authz/ext-authz/` | The route is open. `access_control` never runs, so `default_policy: deny` and the `one_factor` wildcard protect nothing. |
| **B — policy** | When consulted, what does Authelia answer? | `apps/authelia/base/helm-release.yaml` → `access_control` | A gated host with no reachable rule falls back to `default_policy: deny` (fail-closed, but a lockout, not a protection). |

Layer A is the actual control. Layer B only executes if A invokes it.

## Attaching a route is four things, not one

Measured on 2026-11-16 while gating the Longhorn console: the ACL rule and the filter went
in first, and the console answered **500** for two consecutive merges. Each missing piece fails
differently, and the failure modes are easy to misread as a network problem:

| # | Piece | Where | Failure signature when missing |
|---|-------|-------|--------------------------------|
| 1 | ACL rule with the right policy | `apps/authelia/base/helm-release.yaml` | The wildcard answers `one_factor`; a privileged surface silently downgrades. Nothing fails loudly. |
| 2 | `ExternalAuth` filter on the route | The `HTTPRoute` rule that serves the host | The route stays open (`200`). Authelia is never consulted. |
| 3 | **`ReferenceGrant`** naming the route's namespace | `apps/authelia/base/networking/reference-grant.yaml` | Route status `ResolvedRefs=False  RefNotPermitted  "Cross namespace references are not allowed"`; the gateway answers **500** and Authelia logs **nothing at all**. |
| 4 | Egress lane to the IdP (when the namespace restricts egress) | The app namespace's CNP | Same `500`, but this time the check leaves the namespace and is dropped. Distinguish from (3) by the route status: `ResolvedRefs=True` here. |

Diagnostic order, and it is cheap: read the route's `status.parents[].conditions` **before** touching
any policy. `RefNotPermitted` is a grant problem, never a CNP problem, and the gateway's `500` is
generic for both.

Success signature: anonymous `GET` answers `302` to `https://auth.athanor.local/?rd=...`, and
Authelia logs the authorization decision for that host.

## Vocabulary (fixed)

`class` — who authenticates:

| class | Meaning |
|-------|---------|
| `edge` | Authelia `externalAuth` filter on the route. Authelia is the authority. |
| `oidc` | The app is an Authelia OIDC client and runs its own login UI. |
| `app-login` | The app has its own credentials and Authelia is not involved. Recorded as **migration debt**. |
| `bypass` | Excluded by ADR-119 §7, with the reason quoted. Authelia answers allow. |
| `public` | Intentionally unauthenticated by decision, with the reason. |

`policy` — **mandatory** column, exactly one of:

| policy | When | Requirement |
|--------|------|-------------|
| `one-factor` | Default for the internal plane. | Nothing to write: the `*.athanor.local` wildcard supplies it. |
| `two-factor` | Surfaces that manage privileged state: volumes, secrets, identity, network. | An explicit `access_control` rule is **required**; inheriting the wildcard silently downgrades it. |
| `n/a (app-login)` | Only with `class: app-login`. | The debt entry must name what blocks the migration. |
| `bypass` | Only with `class: bypass`. | The ADR-119 §7 reason, quoted. |
| `public` | Only with `class: public`. | The decision that makes it public, and who owns it. |

## Current census (measured 2026-11-16)

`attach` was verified live: anonymous `GET https://<host>/`, expecting `302 → https://auth.athanor.local`.

| hostname | class | policy | attach | reason |
|----------|-------|--------|--------|--------|
| flux.athanor.local | edge | one-factor | ✅ 302 → auth | ADR-119 §8.3 read-only UI |
| hubble.athanor.local | edge | one-factor | ✅ 302 → auth | ADR-119 §8.3 read-only UI |
| vmui.athanor.local | edge | one-factor | ✅ 302 → auth | ADR-119 §8.3 read-only UI |
| vmagent.athanor.local | edge | one-factor | ❌ **200** | ADR-119 §8.3 names it; filter never attached (T4) |
| longhorn.athanor.local | edge | **two-factor** | ✅ 302 → auth | Manages volumes, snapshots, replicas. Gated 2026-11-16; step-up proven by the operator |
| grafana.athanor.local | oidc | one-factor | n/a (302 → own login) | OIDC client `grafana`; token leg pending bridge wiring (T5) |
| forgejo.athanor.local | oidc | one-factor | n/a (200, own login) | OIDC client `forgejo`; git-over-HTTPS shares the host (ADR-119 §7) |
| auth.athanor.local | edge | one-factor | n/a (self) | The IdP itself; enrolment and step-up live here |
| headplane.athanor.local | app-login | n/a (app-login) | ❌ 302 → own /admin | Deleting this login is contingent on headscale's own user model (T5) |
| prowlarr / lidarr / qui / slskd / navidrome (.athanor.local) | app-login | n/a (app-login) | ❌ app answers | ADR-119 §8.4 "bound at route creation"; retrofitted by T5 |
| blocky.athanor.local | app-login | n/a (app-login) | ❌ 200 | DNS admin UI; T5 |
| rustfs.athanor.local | bypass | bypass | ❌ 403 (S3 auth) | Machine endpoint, bearer/S3 credentials |
| bao.athanor.local | bypass | bypass | ❌ 307 own UI | ADR-119 §7: break-glass root of trust, feeds Authelia's own secrets |
| ntfy.athanor.local (+ :9444) | bypass | bypass | ❌ 200 | ADR-119 §7: bearer tokens, never a session cookie |
| registry.athanor.local | bypass | bypass | ❌ 200 | ADR-119 §7: machine endpoint (docker/OCI credentials) |
| vpn.athanor.fyi / vpn.athanor.local | bypass | bypass | ❌ 200 | ADR-119 §7: headscale API route |
| personal-site / portfolio-site (.athanor.local) | public | public | n/a | Static public sites (ADR-119 §7) |
| athanor.fyi / *.athanor.fyi | public | public | n/a | External plane, two registrable domains cannot share a cookie |
| echo-repro.athanor.local | **stale** | — | ❌ 404 | Leftover test route; delete (T5) |

## Authoring rules

1. **A new internal route is not done until it has a row here.** With no row the gate fails.
2. **An `edge` row requires the filter in the same change** that creates the route.
3. **`two-factor` requires its own `access_control` rule.** The wildcard is `one-factor`; inheriting
   it is a silent downgrade on a privileged surface.
4. **`bypass` and `public` require a quoted reason** from ADR-119 §7, or an ADR amendment adding it.
   Exclusions are decisions with owners, never defaults.
5. **`app-login` is debt, not a resting state.** The entry names what blocks migration.

## Fail-closed declaration (ADR-119 §6)

If Authelia is unreachable, every `edge` host returns 403. Accepted for read-only surfaces. For
`two-factor` surfaces (`longhorn`) the blast radius is larger and must be stated when the filter
lands: a lockout there is recovered through `auth.athanor.local` (the IdP keeps its own `one_factor`
rule) — never through another gated app.

## Verification

Two proofs, both required:

1. **Static** — `tests/scripts/test-identity-plane-coverage.sh` (T3): table ↔ routes ↔
   `access_control` cross-check, with a baseline so it reports zero NEW failures.
2. **By effect** — anonymous probe per `edge` host: `302` to `https://auth.athanor.local` is the
   only accepted green. `200` is open, `5xx` is a broken route (and a broken route is not a
   protected route).
