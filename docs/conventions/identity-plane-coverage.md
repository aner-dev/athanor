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

Both are **closed enums** and the pairing is fixed: the gate rejects an unknown value (`enum`) as
firmly as an unallowed pair — `edge` takes `one-factor` or `two-factor`, `oidc`/`app-login` take
`n/a`, `bypass` takes `bypass`, `public` takes `public`. A new class or policy is an ADR-119 amendment
plus a gate change, never a row-level improvisation.

The `reason` column is enforced where it carries a claim the gate can check: an `app-login` row must
name its migration blocker as `blocker: <what>` (`app-login-reason`). "Excluded by decision" without a
named blocker is a resting state, and ADR-119 treats `app-login` as debt.

## Current census (measured 2026-11-16)

`attach` was verified live: anonymous `GET https://<host>/`, expecting `302 → https://auth.athanor.local`.
One host per row, on purpose: a cell listing several hosts cannot be checked mechanically.

Attach is counted **per rule**, not per host: every rule of an `edge` host that has a `backendRefs`
must carry the filter, so a route whose second rule serves a backend unfiltered is a defect even when
its first rule is gated. A rule with no `backendRefs` (a pure `RequestRedirect`) hands nothing to an
upstream and is exempt; its redirect target is matched by a gated rule.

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
| miniflux.athanor.local | oidc | n/a | n/a (oidc) | OIDC client `miniflux`; native session, edge filter removed; local auth stays break-glass (odd/tasks/miniflux-authelia-sso.md) |
| slskd.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Edge-split: / gated, /api/v0 open (soularr X-API-Key lane) and /metrics open (VMAgent scrape lane); open lanes strip Remote-* request headers (T8, structural); blocker: slskd ships no OIDC/LDAP/header-auth (upstream #1927), API+scrape lanes stay cookie-less |
| navidrome.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Edge-split: / gated with ND_EXTAUTH_TRUSTEDSOURCES, /rest+/share open (Subsonic clients + share links use per-client creds); open lanes strip Remote-* request headers (T8) so a client-presented header is never trusted; blocker: no OIDC in navidrome, header trust scoped to gateway source |
| romm.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Browser-only ROM library UI; single rule fully gated, RomM native login stays as break-glass (ADR-119 §4); no OIDC registration in this slice |
| linkding.athanor.local | app-login | n/a | no filter | A browser extension authenticates with its own API token, not a session cookie; blocker: no backend is deployed yet (the route answers 404), so its native OIDC client cannot be proven — deploy is under analysis, so neither reconcile nor removal is pending |
| blocky.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Browser-only DNS admin UI; both the live route and the dormant blocky-ui duplicate carry the filter (T5) |
| rustfs.athanor.local | bypass | bypass | no filter | Machine endpoint, S3 credentials |
| bao.athanor.local | bypass | bypass | no filter | ADR-119 §7: break-glass root of trust, feeds Authelia's own secrets |
| ntfy.athanor.local | bypass | bypass | no filter | ADR-119 §7: bearer tokens, never a session cookie |
| registry.athanor.local | bypass | bypass | no filter | ADR-119 §7: machine endpoint (docker/OCI credentials) |
| vpn.athanor.fyi | bypass | bypass | no filter | ADR-119 §7: headscale API route |
| vpn.athanor.local | bypass | bypass | no filter | Same headscale route, internal name |
| athanor.fyi | public | public | n/a | External plane; two registrable domains cannot share one cookie |
| www.athanor.fyi | public | public | n/a | Alias of athanor.fyi: one `route-external.yaml` serves both hostnames, same static public site |
| portfolio.athanor.fyi | public | public | n/a | Static public site |
| personal-site.athanor.local | public | public | n/a | Static public site |
| portfolio.athanor.local | public | public | n/a | Static public site |
| komga.athanor.local | app-login | n/a | no filter | Excluded by decision (S1/T5): serves the Komelia reference client over Komga's own users + API keys; an Authelia hop would break every non-browser client; blocker: Komga's own users + API keys (Komelia reference client) with no OIDC/header-auth mapping |
| librarr.athanor.local | app-login | n/a | no filter | Excluded by decision (librarr-books-engine S4): acquisition writer whose clients are Prowlarr and the OPDS e-readers, both of which authenticate with librarr's own users/API keys; an Authelia hop would break the OPDS and Torznab feeds (KOReader, Moon+ Reader, Prowlarr) that cannot carry a browser session; blocker: librarr's own users + API keys with no OIDC/header-auth mapping (mismo caso komga/jellyfin) |
| ente-api.athanor.local | app-login | n/a | no filter | Museum API for the Ente Android client and the desktop SPA; both authenticate with Ente's own account session, and the endpoint is handed to the phone by hand (7-tap developer settings) with presigned object URLs behind it, so an Authelia hop would break signup, OTP and upload alike; blocker: Ente's own JWT + account model with no OIDC/header-auth mapping (ADR-149) |
| s3.athanor.local | bypass | bypass | no filter | Machine endpoint, S3 credentials: Museum dials it with its own keys and embeds it in presigned URLs the phone and the browser call directly, so no cookie can exist on this path (ADR-052, ADR-149) |
| jellyfin.athanor.local | app-login | n/a | no filter | Excluded by decision (cine-harness S2): L4 reader with its own users; native clients (Roku on :80, mobile/desktop) authenticate directly against Jellyfin and an Authelia hop would break every non-browser client; blocker: Jellyfin's own users with no OIDC/header-auth mapping (mismo caso komga) |
| bazarr.athanor.local | app-login | n/a | no filter | Excluded by decision (cine-harness S3): family subtitle sidecar, pulls from Radarr and writes .srt siblings; no browser-session flow to gate at the edge; blocker: Bazarr's own login with no OIDC/header-auth mapping (mismo caso komga) |
| romm.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Edge filter IS the identity check here: RomM is a browser UI on `internal-gateway` and the games leg ships no OIDC registration (a client + secret on the identity plane, outside the leg), so per ADR-119 there is no third path. RomM's own login stays enabled underneath as the break-glass fallback (ADR-119 §4). Break-glass: delete the `filters:` block and Flux reconciles a route to RomM's own login. The `/api` save-sync lane (T11) does not exist yet, so there is no open rule to exempt. Recorded 2026-11-17: the route landed without this row and the coverage gate caught it. |
| routing.athanor.local | app-login | n/a | no filter | Valhalla routes and isochrones, called cross-origin by the tiles viewer; blocker: no OIDC in Valhalla and an Authelia hop would break the browser fetch (CORS preflight cannot carry a session) — internal-only, CORS pinned to tiles.athanor.local |
| geocode.athanor.local | app-login | n/a | no filter | Nominatim address search, machine-consumed by the tiles viewer via fetch; blocker: no OIDC in Nominatim and an Authelia hop would break the browser fetch (CORS preflight cannot carry a session) — internal-only, CORS pinned to tiles.athanor.local |
| suggest.athanor.local | app-login | n/a | no filter | Photon prefix autosuggest, machine-consumed by the tiles viewer via fetch; blocker: no OIDC in Photon and an Authelia hop would break the browser fetch (CORS preflight cannot carry a session) — internal-only, and Photon sets its own CORS for https://tiles.athanor.local (`-cors-origin`), so the route carries no CORS headers |
| radicale.athanor.local | app-login | n/a | no filter | CalDAV/CardDAV con htpasswd bcrypt propio (ESO); el hop Authelia rompería DAVx5/Thunderbird que no hacen SSO; blocker: radicale sin OIDC ni header-auth mapping (mismo caso linkding/komga) |
| tiles.athanor.local | edge | one-factor | filter added (verify 302 post-merge) | Static PMTiles country extract served by nginx; browser-only map clients |
| weather.athanor.local | app-login | n/a | no filter | Weather BFF (ADR-161): machine-consumed by Breezy freenet via 3 instance URLs; blocker: no login/SSO in the BFF by design and an Authelia hop would break the native client fetch — internal-only |
| audiobookshelf.athanor.local | oidc | n/a | n/a (oidc) | Native OIDC (abs-oidc S1/S3): the app runs its own login UI and Authelia is one of the two buttons, so no filter belongs on this route — an edge hop would answer the `Bearer` clients (mobile app, API tokens, the progress poller) with a web-login redirect. Client `audiobookshelf` (PKCE S256 required, callback + mobile-redirect + `audiobookshelf://oauth`); settings applied by `mise run audiobookshelf:oidc-settings`; native `admin` stays enabled as break-glass (`docs/guides/sso-break-glass.md` §5) |
| vaultwarden.athanor.local | oidc | n/a | n/a (oidc) | ADR-140 native Authelia OIDC: confidential client `vaultwarden` (PKCE S256, redirect `https://vaultwarden.athanor.local/identity/connect/oidc-signin`, scopes `openid offline_access profile email`), one_factor from the existing wildcard; edge filter and ReferenceGrant removed (ADR-119 either/or); native login stays as break-glass (`SSO_ONLY=false`) and the master password is still required; client registration lands in T2 |

## Authoring rules

1. **A new internal route is not done until it has a row here.** With no row the check fails. Scope is
the gateway attachment, never the DNS suffix: any hostname on a route with `parentRefs` needs a row,
whatever zone it lives in (`atuin.homelab.local` is in scope, and so are the `athanor.fyi` hosts).
2. **An `edge` row requires the filter in the same change** that creates the route — on **every rule
that has a `backendRefs`**, not just one of them — plus the `ReferenceGrant` entry when the route lives
outside the `authelia` namespace. A rule left open on purpose (a cookie-less machine lane) is accepted
red in the baseline with its closure named, never silently exempt.
3. **`two-factor` requires its own `access_control` rule.** The wildcard is `one-factor`; inheriting
it is a silent downgrade on a privileged surface.
4. **`bypass` and `public` require a quoted reason** from ADR-119 §7, or an ADR amendment adding it.
Exclusions are decisions with owners, never defaults.
5. **`app-login` is debt, not a resting state.** The entry carries `blocker: <what stops the
migration>`; a row without it fails (`app-login-reason`).
6. **An `oidc` row requires its client in `apps/authelia/base/helm-release.yaml`**, with a
`redirect_uris` entry on that hostname (`oidc-client`). The row is a claim about the client set; the
client set is the authority.
7. **A route namespace that carries an `ExternalAuth` filter must be named in
`apps/authelia/base/networking/reference-grant.yaml`** (`grant`). The CRD has no wildcards in `from`,
so the line is reviewable and a forgotten one is a gateway `500` with nothing in Authelia's log.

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
remembered: `probe_success{job="blackbox-auth-vip"}` — a VMProbe (`infrastructure/controllers/extended/observability/victoriametrics/base/observability/probes/auth-vip-probe.yaml`, blackbox
module `auth_vip_tls_host`) that asks the VIP for `https://192.168.100.241/` with `Host` and SNI
`auth.athanor.local` and a 3s timeout. It is **0 today by design**; value `1` held for 30 minutes makes
`AuthVipHandoffWorking` (`infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/auth-vip-retirement-rule.yaml`, `severity: info`) fire, and that alert is the
instruction to retire the bridge: delete `authelia-in-cluster-issuer` and the consumer `hostAliases`. The
condition expires when the upstream hand-off defect closes (open, no date) — the watcher and the bridge retire
together, so neither can outlive its reason.

## Verification

Two proofs, both required:

1. **Static** — `tests/scripts/test-identity-plane-coverage.sh`: contract ↔ routes ↔
   `access_control` cross-check, plus the ReferenceGrant and OIDC-client cross-checks. Runs in CI.
   Its checks, each baselined independently so a known-red base stays a GATE:`gate` (every host on an
   attached route has a row), `stale` (no row without a route), `enum` (closed class/policy enums and
   pairing), `app-login-reason` (the debt names its blocker), `attach` (per rule, not per host),
   `oidc-client`, `policy`, `grant`.
2. **By effect** — anonymous probe per `edge` host: `302` to `https://auth.athanor.local` is the
   only accepted green. `200` is open, `5xx` is a broken route (and a broken route is not a
   protected route). This one needs a cluster and lives in the `identity-plane-audit` skill.
