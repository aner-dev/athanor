# slskd — Soulseek daemon, IDLE (`media` namespace)

Soulseek client daemon: Web UI, `/api/v0` (`X-API-Key`), a Swagger document and a
Prometheus endpoint on one HTTP listener. In this slice it runs connected to
**nothing** — `SLSKD_NO_CONNECT=true` (`helm-release.yaml:120-121`) makes upstream
skip the Soulseek server dial at startup, so the daemon boots, serves UI/API and
never opens a peer connection.

That is a stance, not staging lag. **Never P2P without the tunnel.** The paid VPN
month is the precondition for *removing* `no-connect`, never a reason to keep it.
Three facts keep the stance auditable instead of aspirational:

- `soulseek.listen_port` is frozen at **50300** (`helm-release.yaml:103-104`) while
  the port is closed in **both** directions by policy
  (`networking/cnp.yaml:40-73`): no world egress to peers, no world ingress on
  50300/TCP.
- **No shares are configured.** The release's env block
  (`helm-release.yaml:87-200`) declares no share root, so even a future connection
  has nothing to upload until a share decision is taken deliberately.
- Denied egress plus upstream's startup version check would burn a DNS resolve and
  a connect timeout to log a failure nobody can fix; the check is off by config
  (`SLSKD_NO_VERSION_CHECK`, `helm-release.yaml:122-127`).

- ODD: `odd/tasks/soulseek-lane.md` (S2, S4, S5; T0/T1/T3).
- Wired from the family entry point: `apps/media/production/kustomization.yaml:20`
  (base) and `:31` (`base/storage`, pin-free).

## Shape

| Piece | Value | Why |
|---|---|---|
| Vehicle | bjw-s `app-template` 5.3.0 via the shared OCI pin (`helm-release.yaml:9-20`) | ADR-113: upstream publishes images only, no chart to vendor or mirror; CRD class 3 (verified-absent), so no `crds` keys |
| Image | `ghcr.io/slskd/slskd:0.26.2` + digest (`helm-release.yaml:84-86`) | highest stable tag read at authoring; upstream publishes tags only, the digest is **our** pin |
| Configuration | `SLSKD_*` env only, never a `slskd.yml` (`helm-release.yaml:88-96`) | precedence is Defaults < env < YAML < CLI and the YAML file is runtime-writable by the UI; a git-owned file would be a second, mutable source of truth |
| Identity | `568:568`, `fsGroup: 568` (`OnRootMismatch`) (`helm-release.yaml:319-329`) | one uid for the whole media family; the downloads tree is shared with soularr and, at L3b, with Lidarr's import |
| umask | `SLSKD_UMASK=002` (`helm-release.yaml:109-110`) | not the image default `0022`: what slskd writes must stay group-writable so Lidarr can hardlink/rename it |
| Strategy | `Recreate` (`helm-release.yaml:32-36`) | RWO sqlite `/app` plus RWO shared claim: a surge pod deadlocks on the attach, and two processes on `slskd.db` is corruption |
| `/app` | `longhorn-strict-local` 2Gi RWO, `helm.sh/resource-policy: keep`, group `slskd` (`helm-release.yaml:274-291`) | `slskd.db` (transfers, users/groups, shares cache), logs and any UI-made option — operator effort, not regenerable, and *not* the payload |
| `/data` | `existingClaim: qbittorrent-data` mounted **whole**, no `subPath` (`helm-release.yaml:292-303`) | producer-owned claim; a `subPath` mount returns `EXDEV` on `link(2)` and would defeat the hardlink import contract |
| Download dirs | `/data/soulseek/{complete,incomplete}` created by `init-data-dirs` (`helm-release.yaml:46-59`, env `:183-186`) | slskd does **not** create configured directories (upstream requires them to exist and be writable), and a single whole-claim mount means the kubelet creates none of them |
| Exposure | `slskd.athanor.local` → `internal-gateway`/`websecure` only (`networking/route-http.yaml:60-147`) | family service; no external-gateway parent anywhere in the file |
| Identity at the edge | `PathPrefix /` (UI + `/hub`) carries Authelia `ExternalAuth`; `/api/v0` and `/metrics` are open lanes that strip `Remote-*` (`networking/route-http.yaml:73-106`) | T5: the browser surface is gated, the cookie-less machine lanes are not — see *Identity plane* |
| Egress | none beyond the cluster DNS baseline (`networking/cnp.yaml:40-73`) | T1 decision, below |
| Metrics | `/metrics` on 5030, auth off (`helm-release.yaml:132-144`), and **no edge `ExternalAuth`** (`networking/route-http.yaml:92-106`) | the CNP is the perimeter, not a second credential; a scraper carries no cookie |
| Probes | `GET /` on 5030 (`helm-release.yaml:209-231`) | `/health` waits for a Soulseek session — it cannot pass here |
| Resources | 100m/256Mi → 1000m/1Gi, GC heap 512Mi (`helm-release.yaml:245-255`, `:187-194`) | the image ships a 2Gi heap limit, above our 1Gi cap: without the override the kernel OOM-kills before the GC feels pressure |

## Egress — the T1 decision

**Both world lanes are absent, and both absences are decisions**
(`networking/cnp.yaml:40-73`):

- *Egress*: nothing in the idle release has an off-cluster destination — no server
  dial, no peer connection. A `toEntities: world` lane would be a door opened for
  traffic that cannot be justified yet.
- *Ingress*: `world:50300/TCP` is what peers dial to fetch from us. It stays closed;
  an open port advertises an address we are not willing to expose untunneled.
- DNS is inherited from the cluster-wide baseline (`ccnp-coredns`, ADR-081
  corollary 5), which is why there is no `egress:` key at all rather than an empty
  one (`networking/cnp.yaml:71-73`).

**Why not "just pin the ports", the qBittorrent precedent.** qBittorrent holds a
world lane for a finite, pinnable set (trackers, VPN plane). Soulseek peer
transfers are the opposite shape: a client dials arbitrary peer IPs on whichever
ports those peers listen on, so the only faithful rule is *all ports to world* —
exactly the un-reviewable rule this repo refuses to write
(`networking/cnp.yaml:53-58`).

**The sanctioned purchase-time shape (recorded, not implemented).** slskd runs
inside the VPN pod's network namespace, the qbittorrent/gluetun mold
(`apps/media/qbittorrent/base/helm-release.yaml:77-78`); off-cluster traffic then
leaves with the *tunnel's* identity and the world lane belongs to the tunnel
policy, never to this pod. slskd's native `integrations.vpn` control-server
integration reads the forwarded listen port from gluetun instead of a hard-coded
50300 (`networking/cnp.yaml:60-65`). Removing `no-connect` without that shape is
the one thing the policy is written to prevent (`:66-69`).

**The rejected alternative**: direct world egress plus `world:50300` ingress on
*this* pod. It exposes the home IP for the same bytes the tunnel carries better,
and it needs the all-ports rule above.

## Endpoints

| Surface | Detail | Reference |
|---|---|---|
| UI | `https://slskd.athanor.local/` → `internal-gateway` section `websecure`, `PathPrefix /` **behind the Authelia `ExternalAuth` filter**, backend Service port 5030 | `networking/route-http.yaml:67-107`; Service `helm-release.yaml:259-266` |
| `/api/v0` | Same host, `PathPrefix /api/v0`, **no filter** — the lane authenticates with `X-API-Key`, so a cookie-based gate would break it, not protect it | `networking/route-http.yaml:53-59` |
| WebSocket | The UI is a SPA fed by a SignalR hub on `/hub` over a long-lived `Upgrade` on the same listener. `/hub` is under the gated `/` rule: the filter decides authorization once, at the handshake, with the browser cookie. **Never** add a `timeouts:` block — Gateway API leaves them at 0 (no timeout) and a finite one kills the UI on reconnect | `networking/route-http.yaml:6-11`, `:67-81` |
| `/swagger` | On, by `SLSKD_SWAGGER` — this documents `/api/v0` and is the acceptance surface (T3) | `helm-release.yaml:128-131` |
| `/metrics` | Prometheus exposition on the same 5030 port, app authentication deliberately off **and** no edge filter (`PathExact /metrics`) — the scrape path carries no session cookie | `helm-release.yaml:132-144`, `networking/route-http.yaml:60-66` |
| 5031/TCP | HTTPS listener, self-signed, upstream default and not env-disableable — intentionally **unpublished**: the Service exposes 5030 only and the CNP allows 5030 only; TLS terminates at the gateway | `networking/route-http.yaml:12-14`, `networking/cnp.yaml:22-39` |

Cross-namespace routing needs the grant: `allow-internal-gateway-slskd`
(`networking/reference-grant.yaml:11-20`) — the name carries `-slskd` because
`media` already holds prowlarr's, qui's and navidrome's grants against the same
Gateway.

## Probes

`GET /` for both liveness (initial delay 20s, period 30s) and readiness (10s/10s),
timeout 5s, 3 failures (`helm-release.yaml:209-231`).

`/health` is what upstream's own Dockerfile `HEALTHCHECK` uses **with
`--start-period=60m`** (`helm-release.yaml:201-210`), and it is **not** unusable
here: measured live on 2026-11-13 after the merge, `GET /health` answered `200
Healthy` while `SLSKD_NO_CONNECT=true`. An earlier draft of this README claimed
the opposite — that it would fail forever while disconnected — and that claim was
wrong; it is called out here so nobody re-derives it from the Dockerfile's
start-period, which is a startup grace for a *connected* release.

`/` stays the probe because it is the surface this release exists to serve:
`GET /` returning 200 means the HTTP server and its sign-in flow are up, and it
does not move with upstream's health-aggregate shape. Kubelet probes bypass CNP
evaluation, so neither lane needs a probe rule (`networking/cnp.yaml:28-32`).

Not exposed, and not needed: no `startupProbe` is declared, because a failed
liveness probe is already the slow-start guard here.

## Storage

| Path | Backing | Notes |
|---|---|---|
| `/app` | PVC `longhorn-strict-local` 2Gi RWO, `helm.sh/resource-policy: keep` (ADR-098), labels `recurring-job-group.longhorn.io/slskd` (`helm-release.yaml:274-291`) | survives `helm uninstall`; enrolled in the **`slskd`** group, never `default` |
| `/data` | `existingClaim: qbittorrent-data`, single `globalMounts: [{path: /data}]` (`helm-release.yaml:292-303`) | the producer's claim: qbittorrent's snapshots, groups and backup target already cover this tree |
| `/data/soulseek/complete`, `/data/soulseek/incomplete` | created and owned `568:568`, mode `775`, by `init-data-dirs` (`helm-release.yaml:46-59`) | load-bearing, not tidying (see Shape) |
| `/.net`, `/tmp` | `emptyDir` (`helm-release.yaml:304-313`) | the only two writable paths the image needs outside its volumes under a read-only rootfs |

Backups (`storage/recurring-jobs.yaml:28-54`): daily local snapshot `0 3 * * *`
retain 7, weekly S3 backup `0 4 * * 0` retain 4, concurrency 1, group `slskd`.
Scope is `/app` only — the downloads tree is **not** covered here on purpose
(`:1-27`): doubling the backup budget for a byte a producer-owned claim already
protects is waste, and an empty `/app` is survivable (the daemon rebuilds its
databases and re-learns shares on the first scan), which is why the group stops at
one local snapshot plus the shared weekly offsite job. `base/storage` is not listed
in `base/kustomization.yaml` (`:17-19`) because those jobs live in
`longhorn-system` and must escape the `media` namespace pin; `production/kustomization.yaml:12`
wires it.

## Identity and isolation

- Pod-level `runAsNonRoot: true`, `runAsUser/Group: 568`, `fsGroup: 568`,
  `fsGroupChangePolicy: OnRootMismatch`, `seccompProfile: RuntimeDefault`
  (`helm-release.yaml:315-331`). The pod-level uid matters to the image's own
  `entrypoint.sh`: given a non-root `--user` it skips `usermod`/`chown` and only
  requires `APP_DIR` to be writable by 568, which `fsGroup` provides
  (`:319-322`).
- Container: `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`,
  `capabilities.drop: [ALL]` (`helm-release.yaml:232-244`). Everything persisted is
  under `/app` or `/data`; the two image scratch paths (`/.net`, the .NET bundle
  extraction dir created `0o777` in the Dockerfile, and `/tmp` for tini/.NET) are
  the `emptyDir` mounts above — a future image needing another rootfs path fails
  loudly at startup instead of silently writing outside a volume.
- `init-data-dirs` is the only root process: `runAsUser: 0` with `CHOWN`,
  `DAC_OVERRIDE`, `FOWNER` added and `ALL` dropped otherwise, its own read-only
  rootfs (`helm-release.yaml:60-67`). It needs root because it creates directories
  inside a producer-owned claim and must *assert* `568:568` on them.
- No Kubernetes API from the pod: `automountServiceAccountToken: false`,
  `enableServiceLinks: false` (`helm-release.yaml:315-317`).

## Identity plane — who authenticates (T5)

Two credentials, and the order matters. Authelia is attached **at the edge**, in front of the
browser surface; slskd's own login still runs behind it:

| Lane | Edge filter | Who authenticates |
|---|---|---|
| `/` (SPA, `/hub` WebSocket, `/swagger`) | Authelia `ExternalAuth` (`networking/route-http.yaml:108-147`) | Authelia first (302 → `auth.athanor.local`), then slskd's own username/password (`SLSKD_USERNAME` / `SLSKD_PASSWORD`, `helm-release.yaml:146-153`) |
| `/api/v0` | no `ExternalAuth`, `Remote-*` stripped (`:77-91`) | `X-API-Key` (`SLSKD_API_KEY`, `helm-release.yaml:176-180`) |
| `/metrics` | no `ExternalAuth`, `Remote-*` stripped (`:92-106`) | nobody — the CNP and the in-cluster origin are the perimeter (`helm-release.yaml:132-144`) |

**The double prompt is a decision, not an oversight.** slskd ships no OIDC client and no
trusted-header login (upstream #1927, #339/#374), so there is no mechanism by which the Authelia
identity could *supersede* the app login: the edge filter is the only attach point available, and
it layers in front. The alternative — dropping slskd's own login to make Authelia the sole
credential — is `SLSKD_NO_AUTH=true`, and it is **deliberately not set** here.

**Rule for `SLSKD_NO_AUTH`:** it is not a quiet toggle. Setting it changes who authenticates on a
listener that also serves `/api/v0`, so it is declared in the same change that flips it (manifest
comment + this table + the contract row in `docs/conventions/identity-plane-coverage.md`), never
as a drive-by env addition. Until then it stays absent.

Fail-closed: if Authelia is unreachable every gated request answers `403` (no `failOpen` in the
CRD), including the `/hub` handshake — the browser is refused before the SPA is ever served.
Break-glass is reverting the filter block, not opening a bypass. The two open lanes are unaffected
in that state, which is the point of splitting them: the API and the scrape path keep working when
the identity plane is down (`docs/conventions/identity-plane-coverage.md`, fail-closed declaration).

**No header-auth is being introduced.** Authelia's `Remote-*` headers are allow-listed on the
filter because every gated route in this repo allow-lists them, and slskd ignores them: upstream
has no trusted-header login (that is exactly the #339/#374 gap). Nothing on this listener reads
`Remote-User` as an identity, so the edge filter authorizes the *request*, and slskd still
authorizes the *user*.

**The open lanes strip those headers anyway (T8).** `/api/v0` and `/metrics` carry a
`RequestHeaderModifier` that `remove`s `Remote-User`, `Remote-Groups`, `Remote-Email` and
`Remote-Name` before the request reaches the pod (`networking/route-http.yaml:77-106`). Today that
closes nothing that is open — slskd reads none of them — and it is taken for two reasons: the day
slskd gains proxy/header auth (the #339/#374 feature, which is the one reason this file would stop
ignoring these headers) the open lanes would otherwise become a silent impersonation path, and a
forged identity header has no business reaching a backend or its logs. It is a no-op for both
lanes' clients: soularr sends `X-API-Key`, VMAgent sends nothing. Removal is applied on the open
rules only — on the gated `/` rule it would run after `ExternalAuth` has injected the legitimate
`Remote-User` and would break the identity path.

Verification owed by the pre-merge k3d lane, not provable from a render: `RequestHeaderModifier` is
a Core Gateway API filter and a header-modifier filter was already applied by this gateway in the
headscale lane (`docs/til/2026-10-29-tailscale-android-silent-death-cilium-edge.md` §3), but an
unsupported filter would take the whole route to `Accepted: False` / `UnsupportedValue` — so the
lane owes the route `Accepted=True` and a forged `Remote-User` on an open lane reaching slskd
without it. Break-glass = delete the two `RequestHeaderModifier` blocks.

ReferenceGrant: `media` is already named by `allow-externalauth-routes` in
`apps/authelia/base/networking/reference-grant.yaml` (the same entry prowlarr, qui and radarr use),
so no grant change accompanies this route.

## Secrets (names only)

Contract payload `secret/data/k8s/media/slskd` → target Secret `media/slskd-secrets`,
via `openbao-store` (`ClusterSecretStore`), `refreshInterval: 1h`,
`creationPolicy: Owner`, `deletionPolicy: Delete` (`security/external-secret.yaml:20-33`):

| Secret key | Contract property | Consumed as |
|---|---|---|
| `API_KEY` | `api_key` | `SLSKD_API_KEY` (`helm-release.yaml:176-180`) |
| `WEB_PASSWORD` | `web_password` | `SLSKD_PASSWORD` (`helm-release.yaml:149-153`) |
| `JWT_KEY` | `jwt_key` | `SLSKD_JWT_KEY` (`helm-release.yaml:158-162`) |

The env-var ↔ property mapping lives in the HelmRelease so one file answers "which
env gets which property" (`security/external-secret.yaml:12-14`). No SOPS, no
hand-written leaf Secret; every `remoteRef` needs a matching contract property or
`scripts/validate-secrets-contract.sh` reports `unknown-manifest`
(`security/external-secret.yaml:6-9`). The UI username is a plain env value
(`helm-release.yaml:146-148`) — not a secret.

**Deliberately absent: Soulseek network credentials.** No `SLSK_USERNAME` /
`SLSK_PASSWORD` in the contract projection, no `SLSKD_SLSK_USERNAME` /
`SLSKD_SLSK_PASSWORD` in the env (`security/external-secret.yaml:16-19`,
`helm-release.yaml:195-200`). A credential that exists before the network does is a
secret nobody rotates and a login nobody tested; it enters with the VPN month.

## Recorded deviations and open items

1. **The primary API key keeps upstream's default `Administrator` role.** The env
   vehicle takes a plain string, so role and CIDR can only be expressed as a
   `role=..;cidr=..;key` tuple — the `api_keys` map that would pin `ReadWrite` is a
   YAML construct and cannot ride on env (`helm-release.yaml:164-180`). The real
   perimeter is the CNP: only gateway-originated traffic and the `media` family can
   reach 5030 at all. slskd's own CIDR filter is not a second line of defence here
   because upstream supports no `X-Forwarded-For` *by design*, so every request
   behind the gateway appears to come from the gateway. Pinning `ReadWrite` belongs
   with the YAML config the purchase-time shape introduces.
2. **Metrics authentication off** (`SLSKD_METRICS_NO_AUTH`,
   `helm-release.yaml:132-144`). The scrape path belongs to the VictoriaMetrics
   plane; leaving the second basic-auth pair on would create a rotation coupling for
   zero added protection behind the CNP.
3. **`/health` is not probed, but it does answer** — see Probes: `200 Healthy`
   while disconnected (measured 2026-11-13). Revisit the probe choice only if the
   UI entry point stops being the thing this release exists to serve.
4. **README-recorded fallback for a read-only rootfs failure** (lane decision, *not*
   in the manifest, never applied silently): if the pod crash-loops on an
   `EROFS`/permission error against the rootfs, the fallback is
   `readOnlyRootFilesystem: false` for this container, landed as its own diff with
   the offending path named and kept for as long as that path exists. The
   manifest's current intent is the opposite — an unknown rootfs write must fail
   loudly at startup rather than succeed outside a volume
   (`helm-release.yaml:235-241`).
5. **Open, purchase-time**: remove `SLSKD_NO_CONNECT` only together with the
   tunnel-routed shape; add `SLSKD_SLSK_USERNAME`/`SLSKD_SLSK_PASSWORD` to the
   contract in the same slice; re-pin the API key role; re-tune the resource block
   from VictoriaMetrics once transfers exist.
6. **Two logins on the browser surface (T5, accepted)**: Authelia at the edge plus
   slskd's own UI login, because upstream offers no OIDC client and no
   trusted-header auth to let the edge identity supersede it. Closes when slskd
   gains either (upstream #1927, #339/#374) — then the edge filter becomes the only
   prompt and `SLSKD_USERNAME`/`SLSKD_PASSWORD` retire **together with** the
   `SLSKD_NO_AUTH` decision recorded above, never one without the other.

## Verification

Acceptance is by effect, not by manifest shape. The ladder that gates a diff in
this directory (`odd/tasks/soulseek-lane.md` §Checks): `scripts/validate-kustomize.sh`
(L1 build), `scripts/validate-kubeconform.sh` (L2/L3 schema + CRD), the
`scripts/check-values-subset.sh` GATE (every value key must exist in the
app-template schema), `scripts/validate-secrets-contract.sh` (the three
`remoteRef`s above), and `scripts/check-base-integrity.sh --base forgejo/main`
before any push.

Post-merge acceptance is **T3, with no downloads**: `GET /swagger` and `GET
/metrics` answer through `slskd.athanor.local` from LAN/Tailnet, the transfer queue
is empty, the UI loads and survives a WebSocket reconnect, and the hardlink probe
on the shared claim is unaffected. No call that starts a transfer is part of that
acceptance — this release is never connected.
