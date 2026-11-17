# Identity plane coverage contract

Normative table for every hostname served by the internal gateway, derived from ADR-119. ADR-119
states the decision (§4 attach, §7 exclusions, §8 rollout); this file is the **enforceable form** of
that decision: one row per hostname, with the policy that answers when Authelia is consulted.

Enforced by `tests/scripts/test-identity-plane-coverage.sh`. A hostname missing from this table is a
defect, not an omission: the check fails on it.

## The two layers (do not conflate them)

| Layer | Question | Where it lives | Failure mode when missing |
|-------|----------|----------------|---------------------------|
| **A — attach** | Is Authelia consulted at all for this host? | `HTTPRoute.spec.rules[].filters[]` with `type: ExternalAuth`, `backendRef` → `authelia-authelia:9091`, `path: /api/authz/ext-authz/` | The route is open. `access_control` never runs, so `default_policy: deny` and the `one_factor` wildcard protect nothing. |
| **B — policy** | When consulted, what does Authelia answer? | `apps/authelia/base/helm-release.yaml` → `configMap.access_control` | A gated host with no reachable rule falls back to `default_policy: deny` (fail-closed, but a lockout, not a protection). |

Layer A is the actual control. Layer B only executes if A invokes it.

## Attaching a route is four things, not one

Measured on 2026-11-16 while gating the Longhorn console: the ACL rule and the filter went in first,
and the console answered **500** for two consecutive merges. Each missing piece fails differently,
and the failure modes are easy to misread as a network problem:

| # | Piece | Where | Failure signature when missing |
|---|-------|-------|--------------------------------|
| 1 | ACL rule with the right policy | `apps/authelia/base/helm-release.yaml` | The wildcard answers `one_factor`; a privileged surface silently downgrades. Nothing fails loudly. |
| 2 | `ExternalAuth` filter on the route | The `HTTPRoute` rule that serves the host | The route stays open (`200`). Authelia is never consulted. |
| 3 | **`ReferenceGrant`** naming the route's namespace | `apps/authelia/base/networking/reference-grant.yaml` | Route status `ResolvedRefs=False  RefNotPermitted  "Cross namespace references are not allowed"`; the gateway answers **500** and Authelia logs **nothing at all**. |
| 4 | Egress lane to the IdP (when the namespace restricts egress) | The app namespace's CNP | Same `500`, but the check leaves the namespace and is dropped. Distinguish from (3) by the route status: `ResolvedRefs=True` here. |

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
| `n/a` | Only with `class: app-login` or `oidc`. | The debt or the native login must be named in `reason`. |
| `bypass` | Only with `class: bypass`. | The ADR-119 §7 reason, quoted. |
| `public` | Only with `class: public`. | The decision that makes it public, and who owns it. |

## Current census (measured 2026-11-16)

`attach` was verified live: anonymous `GET https://<host>/`, expecting `302 → https://auth.athanor.local`.
One host per row, on purpose: a cell listing several hosts cannot be checked mechanically.

| hostname | class | policy | attach | reason |
|----------|-------|--------|--------|--------|
| flux.athanor.local | edge | one-factor | 302 → auth | ADR-119 §8.3 read-only UI |
| hubble.athanor.local | edge | one-factor | 302 → auth | ADR-119 §8.3 read-only UI |
| vmui.athanor.local | edge | one-factor | 302 → auth | ADR-119 §8.3 read-only UI |
| longhorn.athanor.local | edge | two-factor | 302 → auth | Manages volumes, snapshots, replicas; step-up proven 2026-11-16 |
| vmagent.athanor.local | edge | one-factor | no filter | ADR-119 §8.3 names it; filter never attached (T4 follow-up) |
| auth.athanor.local | edge | one-factor | n/a (self) | The IdP; keeps one_factor so recovery is always reachable |
| grafana.athanor.local | oidc | n/a | n/a (oidc) | OIDC client `grafana`; token leg moving to the bridge (T12) |
| forgejo.athanor.local | oidc | n/a | n/a (oidc) | OIDC client `forgejo`; git-over-HTTPS shares the host (ADR-119 §7) |
| headplane.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Browser-only headscale console; the edge filter supersedes its own admin login (T5) |
| prowlarr.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Browser-only WebUI; the ADR-119 §8.4 retrofit landed (T5) |
| lidarr.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Browser-only WebUI, same shape as prowlarr (T5) |
| radarr.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Browser-only WebUI, same shape as prowlarr; route landed on main after the census (T5) |
| qui.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Browser-only qBittorrent UI; the filter also covers its SSE stream (T5) |
| homepage.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Browser-only Homepage panel; edge filter supersedes no login (Fase 1) |
| slskd.athanor.local | app-login | n/a | no filter | Excluded by decision (T5): served by a native client that authenticates with its own credentials, not a browser session |
| navidrome.athanor.local | app-login | n/a | no filter | Excluded by decision (T5): serves Subsonic API clients that authenticate with their own per-client credentials, not a browser session |
| linkding.athanor.local | app-login | n/a | no filter | Excluded by decision (T5): a browser extension authenticates with its own API token, not a session cookie. The route currently answers 404 — no backend is deployed; deploy is under analysis, so neither reconcile nor removal is pending |
| blocky.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Browser-only DNS admin UI; both the live route and the dormant blocky-ui duplicate carry the filter (T5) |
| rustfs.athanor.local | bypass | bypass | no filter | Machine endpoint, S3 credentials |
| bao.athanor.local | bypass | bypass | no filter | ADR-119 §7: break-glass root of trust, feeds Authelia's own secrets |
| ntfy.athanor.local | bypass | bypass | no filter | ADR-119 §7: bearer tokens, never a session cookie |
| registry.athanor.local | bypass | bypass | no filter | ADR-119 §7: machine endpoint (docker/OCI credentials) |
| vpn.athanor.fyi | bypass | bypass | no filter | ADR-119 §7: headscale API route |
| vpn.athanor.local | bypass | bypass | no filter | Same headscale route, internal name |
| athanor.fyi | public | public | n/a | External plane; two registrable domains cannot share one cookie |
| portfolio.athanor.fyi | public | public | n/a | Static public site |
| personal-site.athanor.local | public | public | n/a | Static public site |
| portfolio.athanor.local | public | public | n/a | Static public site |
| komga.athanor.local | app-login | n/a | no filter | Excluded by decision (S1/T5): serves the Komelia reference client over Komga's own users + API keys; an Authelia hop would break every non-browser client |

## Authoring rules

1. **A new internal route is not done until it has a row here.** With no row the check fails.
2. **An `edge` row requires the filter in the same change** that creates the route, plus the
   `ReferenceGrant` entry when the route lives outside the `authelia` namespace.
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

## The in-cluster bridge, and its watched retirement condition

An `oidc` client pod cannot reach the issuer through the Gateway: pod-originated traffic to the internal
Gateway VIP (`192.168.100.241`) does not complete (`docs/research/postmortem-2026-11-15-datapath-handoff.md`).
Until it does, `oidc` clients reach `auth.athanor.local` through the TLS bridge
`authelia-in-cluster-issuer` (ClusterIP `10.43.250.10`) plus a `hostAliases` entry in each consumer.
That bridge is a workaround with a **retirement condition**, and the condition is now measured instead of
remembered: `probe_success{job="blackbox-auth-vip"}` — a VMProbe (`probes/auth-vip-probe.yaml`, blackbox
module `auth_vip_tls_host`) that asks the VIP for `https://192.168.100.241/` with `Host` and SNI
`auth.athanor.local` and a 3s timeout. It is **0 today by design**; value `1` held for 30 minutes makes
`AuthVipHandoffWorking` (`rules/auth-vip-retirement-rule.yaml`, `severity: info`) fire, and that alert is the
instruction to retire the bridge: delete `authelia-in-cluster-issuer` and the consumer `hostAliases`. The
condition expires when the upstream hand-off defect closes (open, no date) — the watcher and the bridge retire
together, so neither can outlive its reason.

## Verification

Two proofs, both required:

1. **Static** — `tests/scripts/test-identity-plane-coverage.sh`: contract ↔ routes ↔
   `access_control` cross-check. Runs in CI.
2. **By effect** — anonymous probe per `edge` host: `302` to `https://auth.athanor.local` is the
   only accepted green. `200` is open, `5xx` is a broken route (and a broken route is not a
   protected route). This one needs a cluster and lives in the `identity-plane-audit` skill.
