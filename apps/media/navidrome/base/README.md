# Navidrome — music lane (`media` namespace)

Self-hosted music server for the homelab library: Subsonic/OpenSubsonic API for
clients (Tempus on Android, Supersonic/Feishin on desktop), web UI for browsing.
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
| `/data` | `longhorn-strict-local` 2Gi, `keep`, group `navidrome` | `navidrome.db` holds playlists/starred/playcounts — NOT regenerable from files |
| `/music` | `subPath media/music` of `qbittorrent-data`, **read-only** | producer-owned volume (`storage-management.md` Q2); writing there would break the *arr hardlink contract |
| Scanner | `ScanOnStartup=true`, `Schedule 0`, `PurgeMissing=never` | one scan per pod start; never purge while Lidarr moves files |
| Probes | `GET /ping` on 4533 | unauthenticated, honest readiness (listener up ≠ scan finished) |
| Exposure | `navidrome.athanor.local` → `internal-gateway/websecure` only | family-internal service, no external gateway parent |
| Egress | none | no Deezer/Last.fm/Spotify/ListenBrainz agents in v1 |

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
