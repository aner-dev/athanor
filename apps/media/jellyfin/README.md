# Jellyfin — video lane, L4 reader (`media` namespace)

Self-hosted media server for the homelab video library: one web UI plus native
clients (Roku, Android, desktop) over the LAN and the Tailnet. It is the L4
**reader** of the arr-stack: it renders the library, it never writes it.

- ODD: `odd/tasks/cine-harness-phase1.md` T2 (S2), paper `odd/tasks/cine-harness.md`.
- Standards: `docs/guides/arr-stack-standards.md` (L4), `docs/guides/arr-stack-topology.md`
  (path layout + mount contract), `docs/guides/cine-playback-human-guide.md` (operator use).

## Shape

| Piece | Value | Why |
|---|---|---|
| Vehicle | bjw-s `app-template` 5.3.0 via shared OCI pin | ADR-113: no upstream chart exists |
| Image | `jellyfin/jellyfin:2026111613` + index digest | official image, no `User:` and no root preinit, so pod-level 568 is the whole identity contract; tags are date-stamped (`crane ls`, read 2026-11-18) and the pin is by digest |
| Identity | `568:568`, `fsGroup 568`, `runAsNonRoot`, `drop ALL` | shared media group (L0); the image runs as the user it is given |
| Strategy | `Recreate` | RWO `/config` sqlite + shared RWO `qbittorrent-data` claim |
| `/config` | `longhorn-strict-local` 5Gi, `keep`, group `jellyfin` | `library.db` holds libraries, users, API keys, resume points and played state — NOT derivable from the files |
| `/cache` | `emptyDir`, `sizeLimit: 10Gi` | transcodes, trickplay tiles and the image cache are 100% regenerable; the only volume a transcode storm can grow |
| Libraries | `media/movies` + `media/tv` + `media/youtube`, **one** claim entry, three `subPath` mounts, `readOnly: true` | mount isolation is the enforcement (`arr-stack-topology.md`): the reader cannot write NFO, artwork or subtitles because the mount is read-only |
| Probes | `GET /health` on 8096 | anonymous, answers as soon as the HTTP server is up (the image itself declares `HEALTHCHECK_URL=.../health`) |
| Exposure | `jellyfin.athanor.local` → `internal-gateway` listeners `http:80` **and** `websecure:443` | Roku cannot validate the private CA (standards L4: `http://…`, never https); browsers get TLS. No `external-gateway` parent, ever |
| Egress | `api.themoviedb.org` + `image.tmdb.org` on 443 | Jellyfin's own metadata/image plane, enumerated with source evidence in `networking/cnp.yaml` |
| Metrics | none | Jellyfin ships no `/metrics`; see Observability |

## Mount contract (why three subPaths and one claim entry)

Jellyfin is a **consumer**: `docs/guides/arr-stack-topology.md` gives it
`media/movies` + `media/tv` + `media/youtube` through `subPath`, `readOnly: true`,
on the single `qbittorrent-data` claim. Three consequences worth knowing:

1. **One persistence entry, N subPath mounts.** Two entries pointing at the same
   PVC wedged volume setup with `failed to process volumes=[…]: context deadline
   exceeded` (2026-11-17 incident,
   `docs/til/2026-11-17-komga-double-volume-entry.md`). Never split this entry.
2. **Read-only is the whole "never writes NFO" rule.** There is no Jellyfin
   setting to trust: the library tree is mounted `ro`, so a metadata saver that
   tries to write NFO or artwork fails at the filesystem. Fix wrong
   metadata/subtitles in Radarr (NFO) or Bazarr (`.srt`), never "in Jellyfin".
3. **`youtube/` is a separate library, never merged with `movies/`.** The
   topology marks it ACTIVA (2026-11-18) with a different preset and a different
   identity: mixing it into the movies library muddies the Cine Harness P0
   identity (`docs/research/cine-harness-decision.md`).

## Precondition (blocks the deploy, not the PR)

`media/movies`, `media/tv` and `media/youtube` must exist **inside** the
`qbittorrent-data` claim, owned `568:568`, **before** the first start.

- `media/movies` is created by Radarr's writer-side `init-media-movies`.
- `media/tv` (Sonarr is phase 2) and `media/youtube` (Fase 0) have no writer yet:
  qBit's `init-data-dirs` creates only `torrents/{incomplete,complete}` and
  `media`.
- A missing dir is created `root:root` by the kubelet for the subPath bind and
  Jellyfin registers an empty library. Seeding/chown is a human/ops step (T0),
  never an init container here: writing into the library is the producer's job.

## Operator steps (UI state, not manifest state)

Libraries are `library.db` state — there is no environment knob for them. On
first start:

1. Complete the setup wizard, create the admin user.
2. Add **three** libraries, each its own root (a Jellyfin library cannot share
   any part of another library's path):
   - Movies → `/data/media/movies`
   - Shows → `/data/media/tv`
   - Shows → `/data/media/youtube`, content type **TV Show by Date** (the
     per-show/date preset), and keep it out of the movies library.
3. Leave metadata savers that WRITE disabled/unchecked where the UI offers them
   — the mount already forbids writing, and a UI that appears to allow it would
   only produce failed-task noise.
4. Do **not** enable a periodic "scan + remove missing items" while Radarr is
   moving files: Jellyfin deletes items whose files vanished mid-move, and with
   them the watch state that feeds the vault stub. Scan on demand until the
   writer lane is quiet.

## Adoption (parent-owned, not in this slice)

The manifests build and are complete; the family aggregator entry that deploys
them is **not** part of T2's edit surface. Live adoption needs two lines in
`apps/media/production/kustomization.yaml`:

```yaml
  - ../jellyfin/base
  - ../jellyfin/base/storage
```

Prune-aware (`kustomize-overlays.md` §6 rule 4): uncommenting deploys,
removing later deletes the HelmRelease/Route/ReferenceGrant/CNP — the `/config`
claim survives only because it carries `helm.sh/resource-policy: keep`.

## Secrets

**None.** The official image bundles its own TMDb API key, the admin user is
minted in the wizard and stored as a hash in `library.db`, and no other workload
holds a Jellyfin API key in this slice (the phase-2 watch-state exporter will be
the first consumer, and its key is that slice's contract record). So there is no
`security/` directory and no `ExternalSecret` here.

## Backups

`/config` only: Longhorn daily snapshot + weekly S3 backup for the `jellyfin`
group, plus `helm.sh/resource-policy: keep` on the claim. `/cache` is an
`emptyDir` and is deliberately not covered. The media tree belongs to the
`qbittorrent-data` claim's own lane.

**OPEN (never silent):** the same question navidrome and komga leave open — a
volume snapshot of a running sqlite (WAL) volume restores consistently through
Longhorn but is not a portable logical dump. Jellyfin has no scheduled sqlite
backup of its own. A portable dump into the `athanor-vault` RustFS lane stays a
follow-up until the harness needs to prove the watch state survives a rebuild.

## Observability

**Sin métricas por diseño.** The server exposes no Prometheus endpoint without
the OpenTelemetry plugin (not installed, and installing a plugin opens
`repo.jellyfin.org` egress — a new authorization). So: no `/metrics` expected,
no `VMServiceScrape`, no `athanor.io/metrics-scrape` label on the Service, no
dedicated blackbox probe. Readiness/liveness go to `GET /health` on 8096 and the
Gateway is the only L7 health signal.

## CNP

Ingress on 8096 from the reserved `ingress` entity (both listeners terminate at
the Gateway, so Roku over `:80` and browsers over `:443` arrive with the same
identity — not with cilium-envoy pod labels, which never match because Envoy is
hostNetwork) and from any endpoint in `media` (the seam for the phase-2
watch-state exporter). Egress is enumerated to the TMDb API and the TMDb image
CDN with source evidence; DNS is inherited from the cluster-wide CCNP and never
duplicated here.

## Known risk carried by this slice

`readOnlyRootFilesystem: true` on the official Jellyfin image is proven by the
image's own writes (`/config`, `/cache`, `/tmp`) but **has not been observed
running** — this slice is pre-merge and no cluster was rolled out. If the pod
fails on a write to the rootfs, the correction is another writable `emptyDir`
mount, not a blanket `readOnlyRootFilesystem: false`.
