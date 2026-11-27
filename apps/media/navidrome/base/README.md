# Navidrome — music lane (`media` namespace)

Self-hosted music server for the homelab library: Subsonic/OpenSubsonic API for
clients (subtracks primary / Tempus fallback on mobile, Feishin primary /
Supersonic fallback on desktop), web UI for browsing.
Deployed once **with a real library** — an empty or fake-album library has zero
value and was explicitly excluded.

- ODD: `odd/tasks/navidrome-deployment.md` (tasks/checks), `odd/tasks/navidrome.md` (paper).
- Verdict and upstream facts: `docs/research/navidrome-server-selection.md`.

## Shape

| Piece | Value | Why |
|---|---|---|
| Vehicle | bjw-s `app-template` 5.3.0 via shared OCI pin | ADR-113: no upstream chart exists |
| Image | `deluan/navidrome:0.64.2` + digest | re-read with `crane digest` at authoring; never `:latest` |
| Identity | `568:568`, `fsGroup 568`, `EnforceNonRootUser=true` | image has no PUID/PGID — it runs as the `user:` it is given (upstream #531); there is no umask option upstream, so ownership comes from `fsGroup` |
| External services | `EnableExternalServices=false` | upstream defaults to on (`ND_AGENTS=deezer,lastfm,listenbrainz`); with no egress allowed each lookup would burn a DNS+connect timeout |
| Strategy | `Recreate` | RWO sqlite volume + RWO media claim shared with the torrent plane |
| `/data` | `longhorn-strict-local` 2Gi, `keep`, group `navidrome` | `navidrome.db` holds playlists/starred/playcounts — NOT regenerable from files; legacy operator-managed `navidrome.toml` is no longer read |
| Config | `configmap-navidrome-config.yaml` → `/etc/navidrome/navidrome.toml` (RO, subPath) | GitOps SSOT for `Tags.PansofiaPeriod` + `PlaylistsPath`; standard GENRE untouched |
| Pansofia playlists | `configmap-pansofia-playlists.yaml` → `/music/playlists` (RO) | the three `.nsp` smart playlists; the mount must live **inside** MusicFolder (see Surface config) |
| `/music` | `subPath media/music` of `qbittorrent-data`, **read-only** | producer-owned volume (`storage-management.md` Q2); writing there would break the *arr hardlink contract |
| Scanner | `ScanOnStartup=true`, `Schedule 0`, `PurgeMissing=never` | one scan per pod start; never purge while Lidarr moves files |
| Probes | `GET /ping` on 4533 | unauthenticated, honest readiness (listener up ≠ scan finished) |
| Exposure | `navidrome.athanor.local` → `internal-gateway/websecure` + temporary `internal-gateway/http`, split per path | family-internal service, no external gateway parent; `/` is the Authelia-gated UI, `/rest` + `/share` stay open for Subsonic clients. The HTTP listener is LAN-only and cleartext; remove it when the tailnet path is proven (odd/tasks/navidrome-lan-http.md) |
| SSO | edge `ExternalAuth` on `/` + `ND_EXTAUTH_TRUSTEDSOURCES=10.42.0.0/16`, `ND_EXTAUTH_USERHEADER=Remote-User`, and a `Remote-*` strip on `/rest` + `/share` | no OIDC provider upstream (T1 audit); the header is what turns Authelia's answer into a Navidrome user, so the open rules must not be able to supply one |
| Egress | none | no Deezer/Last.fm/Spotify/ListenBrainz agents in v1 |

## SSO (edge-split, T4)

The route carries two audiences on one hostname (`odd/tasks/sso-debt.md` T4):

- `/` — the browser UI, behind Authelia's `ExternalAuth` filter (ADR-119 §4).
  Unreachable Authelia ⇒ `403`; break-glass is reverting the filter block in
  `base/networking/route-http.yaml`, never another gated app.
- `/rest` (Subsonic/OpenSubsonic API) and `/share` (public links) — no
  `ExternalAuth` filter: their clients authenticate with per-client Navidrome
  credentials or with the share link itself, so a cookie-based filter would
  break playback. Both rules do strip the identity headers (next section).

Navidrome trusts the gateway's `Remote-User` header only because
`ND_EXTAUTH_TRUSTEDSOURCES` names the Pod CIDR the gateway's upstream
connections come from (`cilium_host`'s address,
`docs/til/2026-11-02-kubelet-shares-cilium-host-src-ip.md`); upstream's option
pair is `ExtAuth.UserHeader` / `ExtAuth.TrustedSources` (old `ReverseProxy*`
names are gone) and an empty trusted-sources list means *deny all*.

### Header strip on the open rules (T8)

The gateway is the trusted source for **every** rule on this hostname, so the open rules are part
of the trust boundary: a LAN client could send `Remote-User: admin` on a `/rest` call and
Navidrome — whose only check is that the request came from `10.42.0.0/16` — would read it as that
user. Both open rules therefore carry a `RequestHeaderModifier` filter that `remove`s
`Remote-User`, `Remote-Groups`, `Remote-Email` and `Remote-Name` before the request reaches the pod
(`base/networking/route-http.yaml:73-105`). The only `Remote-*` Navidrome can ever see is the one
Authelia's `ExternalAuth` filter injected on `/`.

- **Not on `/`, on purpose.** Envoy applies route-level header removal in the router filter, i.e.
  *after* the `ExternalAuth` response has been injected — stripping there would delete Authelia's
  own `Remote-User` and break SSO.
- **Not by narrowing trust.** `ND_EXTAUTH_TRUSTEDSOURCES` stays `10.42.0.0/16`: the gateway is the
  source for the gated rule as well, and Navidrome offers no per-path trusted-source option, so
  the CIDR cannot tell the rules apart. Narrowing it would have to mean "no header trust at all",
  which removes the SSO identity, not the hole.
- **Verification owed by the pre-merge k3d lane**, not provable from a render: the route must read
  `Accepted=True` (an unsupported filter would take the whole route to `Accepted: False` /
  `UnsupportedValue`, so the blast radius of being wrong is the entire hostname),
  `curl -k -H 'Remote-User: admin' https://navidrome.athanor.local/rest/ping.view` must answer as an
  anonymous Subsonic request, and `/` must still resolve to the Authelia identity. A
  header-modifier filter was already applied by this gateway in the headscale lane
  (`docs/til/2026-10-29-tailscale-android-silent-death-cilium-edge.md` §3); `RequestHeaderModifier`
  itself is Core in `schemas/gateway.networking.k8s.io/httproute_v1.json:399-456`. Break-glass =
  delete the two `RequestHeaderModifier` blocks — playback never depended on them.

`ND_PASSWORDENCRYPTIONKEY` is deliberately not set: upstream
keeps it optional, and overriding the built-in obfuscation key is a one-way,
secret-bearing change that belongs in `production/`.

## Clients (evidence refreshed 2026-11-22)

- **Mobile — `subtracks`** (primary, reversible UX choice). It does not use
  Navidrome's server-side `savePlayQueue`/`getPlayQueue`, so there is no
  cross-device resume; it does persist `playback_cursor` every 15 s locally and
  restore the position on restart. `Tempus` (active fork of the stale Tempo)
  is the fallback when true server-side queue sync is required. `Symfonium`
  declines Subsonic queue sync by design; its other features are out of the
  playback-only intent. The open-source clients trust user-installed CAs, so
  the Headscale Android CA blocker does not apply here.
- **Desktop — `Feishin`** (primary). Navidrome/Jellyfin/OpenSubsonic client
  with file-backed JSON + CSS themes, so the period/movement surface can be
  adapted visually ([guide](../../../docs/guides/feishin-desktop-config.md)).
  Server metadata lives in the renderer store and the password in Electron
  `safeStorage`: no credentials in Git. Theme selection is localStorage and is
  not templateable; the look itself is an optional observation (S4), not a gate.
- **Desktop fallback — `Supersonic`** (v0.22.1). Native Go/Fyne + MPV, gapless
  output, 15-band EQ, bidirectional server queue with local fallback,
  MPRIS/media keys, no metadata-enrichment mission; password in the OS keyring
  ([guide](../../../docs/guides/supersonic-desktop-config.md)). `Psysonic` is
  the runner-up (Tauri/Rust, gapless, queue sync, but newer and
  feature-heavy). `Aonsoku` has an unresolved gapless issue and `Sublime Music`
  is end-of-maintenance.
- **Web UI:** admin and browsing only. Upstream closed Web UI gapless as
  `not_planned` (navidrome#745) and its queue state is browser-local, so a
  dedicated client is the better transport for continuous classical works.

## Surface config (what the server, not the client, owns)

Everything a client should *render* rather than *decide* is declared here, in
`configmap-navidrome-config.yaml` (the `navidrome.toml` GitOps SSOT, mounted
read-only at `/etc/navidrome/navidrome.toml` and pointed at by
`ND_CONFIGFILE`) plus `configmap-pansofia-playlists.yaml` (the `.nsp` smart
playlists).

| Knob | Value | Why |
|---|---|---|
| `PlaylistsPath` | `"playlists"` | **Relative, and it is a glob list, not a directory.** Navidrome evaluates it against MusicFolder (default `.:**`). An absolute path matches nothing and fails **silently** — no warning, zero imported playlists. |
| playlist mount | ConfigMap at `/music/playlists` | Must be inside MusicFolder for the glob to match. The earlier CrashLoop was not the nesting itself: kubelet had to **create** the mountpoint inside the read-only subPath and got `mkdirat … read-only file system`. With `media/music/playlists` pre-created (owner 568:568) the nested mount works. Verified live 2026-11-25: three `.nsp` → three smart playlists. |
| `CoverArtPriority` | `cover.*, folder.*, front.*, embedded` | Artwork is server-owned. `al-<albumId>` serves the work-level cover, `mf-<mediaFileId>` serves per-movement art for anthologies. |
| period axis | `genre` | The only period field Navidrome is known to filter on, so it is the one the `.nsp` rules use. The custom `PansofiaPeriod` tag is extracted into `media_file.tags` and read by the PKM adapter; no smart-playlist key for it is proven, so it stays out of playlist rules. |

The `.nsp` import happens on scan, and `ND_SCANNER_SCHEDULE=0` means scans run
at startup only: after changing a `.nsp`, a restart (or an explicit
`/rest/startScan`) is what makes it visible. A read-only mount is correct here
— smart playlists are imported, never written. Playlists created in the UI live
in `navidrome.db`, not in files.

### Album means work (classical convention)

Coverage is keyed by album: Navidrome resolves artwork per album id. A
multi-disc classical release that carries `album = "Disc 1"` / `album = "Disc
2"` therefore shows **two** covers for **one** work. The library convention is
`album` = the work title, `disc` = the physical volume, which collapses the
release to one album row and one work-level cover, while movement data still
comes from the `movement`/`movementtotal` tags.

## Precondition (blocks the deploy, not the PR)

`media/music` must exist **inside** the `qbittorrent-data` claim and be owned
`568:568` **before** the first start. It is not created by the torrent plane's
`init-data-dirs` (that only makes `torrents/{incomplete,complete}` and `media`).
With a missing dir the kubelet creates it `root:root` for the subPath bind and
Navidrome scans an empty library. Seeding is a human/ops step (T0): real albums,
classical vertical first, no fake test albums.

## Secrets

**None, by design.** The admin user is minted on first UI login and stored as a
password hash inside `navidrome.db`; there is no upstream API token for the
v1 surface. So this app has no `ExternalSecret`, no `security/` directory, and
`validate-secrets-contract.sh` expects zero references from it. A subsonic API
consumer that needs a user is created in the UI, not projected from OpenBao.

## Backups

Provisional lane (T3): Longhorn daily snapshot + weekly S3 backup for the
`navidrome` group, plus `helm.sh/resource-policy: keep` on the claim. This is
the whole v1 safety net for playlists/starred/playcounts.

**OPEN (never silent):** whether the sqlite file should additionally get a
logical backup — Navidrome ships its own `Backup.Path` / `Backup.Schedule` /
`Backup.Count` options (verified upstream 2026-11-13) which write sqlite copies
inside `DataFolder`, i.e. on the same volume a Longhorn snapshot already
covers — or a portable dump into the `athanor-vault` RustFS lane. A volume
snapshot of a running sqlite (WAL) volume restores consistently through
Longhorn, but it is not a portable logical backup; the RustFS verdict for this
app stays open until that is answered.

## Observability

**Sin métricas por diseño.** Navidrome expone Prometheus solo con `ND_PROMETHEUS_ENABLED=true` (default false) y v1 lo deja apagado: no hay `/metrics` esperado, no hay `VMServiceScrape`, no hay label `athanor.io/metrics-scrape` en el Service, no hay label `athanor.io/gateway` (reserved-pending). Tampoco hay probe `blackbox` dedicado — readiness/liveness van a `GET /ping` en 4533.

## CNP

Ingress on 4533 from two lanes: the reserved `ingress` entity (gateway traffic
arrives with that identity, not with cilium-envoy pod labels — Hubble-proven)
and any endpoint in `media` (family lane, so a future Lidarr/beets job can talk
to the Subsonic API without a new policy). DNS is inherited from the
cluster-wide CCNP — never duplicated here.
