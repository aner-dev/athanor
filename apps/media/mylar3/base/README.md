# Mylar3 (L3b — comics acquisition manager)

Owns: monitor comic series, search via Prowlarr Torznab, grab direct to
qBittorrent, import into `/data/media/comics`. This is **infrastructure only**
(feature doc `odd/tasks/mylar3-comics-acquisition.md`, S2–S4): no provider was
ticked, no VPN was bought, no manga app is deployed here, and no live cluster
state was checked for this slice.

## Envelope contract

- **Image:** `lscr.io/linuxserver/mylar3:0.11.0`, OCI index digest
  `sha256:1964a63fbb7f95e45923e74cf5174e78c8fda92f567f261e51bf8de535418a15`
  (tag + digest pinned in `helm-release.yaml`).
- **WebUI:** `:8090` via `ClusterIP` Service `mylar3`. No HTTPRoute; use
  `kubectl -n media port-forward svc/mylar3 8090:8090` when access is needed.
- **Identity:** pod `568:568`, `UMASK=002`, `PUID/PGID=568`; LSIO s6 preinit
  runs container-side as root with the minimal capability set.
- **Probes:** liveness/readiness are real `httpGet` requests to `GET /` on
  8090. **No dedicated health endpoint was verified upstream** (F6), so these
  prove an HTTP answer, not Mylar3 application state; a login redirect is an
  acceptable 3xx. Deliberately not a `/api?cmd=...` probe: that surface is
  unverified and would need auth.
- **Storage:** `/config` is a 2Gi `longhorn-strict-local` RWO PVC with
  `helm.sh/resource-policy: keep`. The shared `qbittorrent-data` claim is
  mounted **once** at `/data`, **no subPath**, so `link(2)` from
  `/data/torrents/complete` into `/data/media/comics` stays on one vfsmount.
  LSIO's alternate `/comics` and `/downloads` volumes are not used: a second
  mount of the same claim would break the hardlink contract. An init container
  creates/owns the comic root (`/data/media/comics`) on every start, reusing
  qBit's pinned python image (no new pin, ADR-015).
- **Declared paths:** comic location `/data/media/comics`; download/complete
  path `/data/torrents/complete`.
- **No secrets:** no ExternalSecret, API key, qBit/Prowlarr credential or
  provider account in this slice. Users configure those in the UI after the
  gates (below).
- **No new backup group:** ADR-131 moved Longhorn membership to lifecycle
  classes and retired per-app groups. This base authors no per-app
  RecurringJob manifest and no `recurring-job-group.longhorn.io/*` PVC label. If the `/config` class assignment requires scheduled protection,
  the **operator** labels the live Volume post-merge with
  `recurring-job-group.longhorn.io/<class>=enabled` after the class job
  exists, resolving `pvc-*` live rather than hardcoding it
  (`docs/conventions/longhorn-recurring-jobs.md` §2). No claim is made here
  that a job is firing.

## Network contract

`networking/cnp.yaml` selects `app.kubernetes.io/name=mylar3` (namespace-
prefixed peer selectors) and allows only three egress peers: qBit `:8080`,
Prowlarr `:9696` and gost `:8888`. DNS is inherited from
`ccnp-global-dns-egress`; there is no `world` lane, no `:53` lane, no metrics
lane and no ingress lane (kubelet probes bypass CNP evaluation).

Reciprocal halves:

- qBit's CNP enumerates callers, so this slice adds an explicit `mylar3` lane
  on `:8080` to `apps/media/qbittorrent/base/networking/cnp.yaml`.
- Prowlarr's CNP already admits the whole `media` family on `:9696`
  (`apps/media/base/networking/cnp.yaml`); no duplicate rule was added.
- gost's CNP already admits the whole `media` family on `:8888`
  (`apps/media/gost/base/networking/cnp.yaml`); no duplicate rule was added.

## Operator steps (post-merge, after the VPN/provider gates)

1. Create the qBit category for comics (name is an operator choice) with save
   path `/data/torrents/complete`; verify it appears in qBit before adding the
   download client.
2. In Mylar3's UI add qBittorrent as the download client: in-cluster endpoint
   `http://qbittorrent.media.svc.cluster.local:8080`, WebUI API v2, with
   credentials entered by the operator. Nothing credential-shaped lands in
   Git.
3. In Prowlarr's UI add the Mylar application (Torznab sync, F4) and map the
   comics category; no indexer is ticked by this slice. Confirm the Torznab
   URL resolves to Prowlarr `:9696` from inside the namespace. This slice
   wires only Mylar3 → Prowlarr on `:9696`; if the operator later enables
   Prowlarr's push sync into Mylar3, that direction needs its own rule pair
   (Prowlarr egress + Mylar3 ingress on `:8090`) in a follow-up slice.
4. Set Mylar3's comic location to `/data/media/comics` and its
   completed-download folder to `/data/torrents/complete` in the app settings.
   Exact field labels vary by build and were not verified live here; do not
   substitute a guessed env var. The qBit category above must point at the
   same path so imports can hardlink.
5. Metadata stays deferred: `ENABLE_META=false`, no metadata provider/API key.
   Revisit only when the metadata slice is authorized; the gost lane is
   already present.
6. If the lifecycle class requires it, apply the Volume label described above
   and verify a firing snapshot before calling the volume protected.

## Upstream evidence (fetched by scouts 2026-11-20)

| # | Source | Used for |
|---|--------|----------|
| F1 | https://docs.linuxserver.io/images/docker-mylar3/ | image, WebUI 8090, `/config`, `/comics`, `/downloads`, `PUID/PGID/UMASK` |
| F2 | https://api.github.com/repos/MylarComics/mylar3/releases/latest | maintained fork, release `v0.11.0` |
| F3 | https://hub.docker.com/v2/repositories/linuxserver/mylar3/tags/0.11.0 | OCI index digest pinned here |
| F4 | https://raw.githubusercontent.com/Prowlarr/Prowlarr/develop/src/NzbDrone.Core/Applications/Mylar/Mylar.cs | Prowlarr → Mylar Torznab indexer sync |
| F5 | https://raw.githubusercontent.com/MylarComics/mylar3/stable/mylar/torrent/clients/qbittorrent.py | qBit WebUI API v2 client, credentials in UI |
| F6 | https://mylar.nerdfirehurricane.com/docs/api/endpoints | `/api?cmd=...` API; no dedicated health route verified |

Repo-local molds: `apps/media/lidarr/base` (manager envelope, single `/data`
mount), `apps/media/chaptarr/base` (writer root init), `apps/media/komga/base`
(config PVC shape), `docs/conventions/longhorn-recurring-jobs.md`.
