# Radarr — movies library manager (arr-stack L3a)

Owns: monitor movies, grab direct to qBittorrent, import, rename. It is the
**only writer of `media/movies`** — one writer per subtree
(`docs/guides/arr-stack-topology.md`): anything dropped into
`/data/media/movies` by hand bypasses the pipeline, and Radarr will never see
it (use `Wanted → Manual Import`). Radarr is the P0/P1 owner of that subtree:
identity (`tmdbId`/`imdbId`) and the cached bibliography that hangs off it.

Layer map: `docs/guides/arr-stack-standards.md` (L0–L4). Feature doc:
`odd/tasks/cine-harness-phase1.md` (S1 = this slice). Mold: `apps/media/lidarr`
(same manager shape, different subtree).

## Invariants (do not "optimise" these)

- **One mount, no subPath.** `qbittorrent-data` is mounted once at `/data`.
  subPath returns `EXDEV` on `link(2)` — live-proven — and turns every import
  into a full copy.
- **Download dir and library root share the filesystem.**
  `/data/torrents/complete` → `/data/media/movies`. `Remote Path Mappings`
  bridges containers, never filesystems; if it looks necessary, the mount roots
  diverged.
- **`strategy: Recreate`.** The pod holds a RWO claim plus a single-writer
  sqlite DB in `/config`; a rollout surge deadlocks on the attach, and two
  writers against `radarr.db` corrupt it.
- **Stable channel only.** The image tag is an exact `-ls<n>` stable pin with a
  digest; `nightly-*` migrates the DB one way and never goes back.
- **Prowlarr owns the indexers** (`Add and Remove Only`). Radarr never holds a
  tracker definition of its own, and Prowlarr never syncs download clients —
  qBit is configured here.

## Naming SSOT (S1)

Radarr is the naming authority for movies (TRaSH Jellyfin-flavoured,
`docs/guides/trash-guides-principles.md` §4 + `arr-stack-standards.md` L3a):

- the **folder** carries the movie identity: title, release year and the
  `imdbid`/`tmdbid` tokens, so Jellyfin matches without guessing;
- the **id belongs in the file name** as well, because the folder is created at
  add-time and sometimes without an ID;
- reserved characters (`< > : " / \ | ? *`) are filtered — unfiltered names are
  what make an arr re-import its own output (the download loop the scheme
  exists to prevent);
- nothing else writes names into `media/movies`; TMM/MediaElch/FileBot are
  banned there (`docs/research/cine-harness-decision.md`).

## Metadata: Kodi/Emby minimal, P0/P1 only

Two metadata consumers, minimal field sets, and nothing more:

- **Kodi (XBMC) NFO** — the durable, portable form of the P0/P1 record;
- **Emby (legacy) NFO** — the shape Jellyfin actually reads.

Scope is P0 (identity: `tmdbid`/`imdbid`, title, year) + P1 (cached
bibliography: overview, genres, runtime, ratings, cast/artwork URLs) — exactly
what the `t-pelicula` stub consumes. **Not** in scope: subtitles (Bazarr owns
them, T3), and any P2/P4 reception material — ratings written *here* would
collide with the vault's own rating field, and the vault is the only owner of
reception (`docs/research/cine-harness-decision.md` §1/§2). Nothing is
bidirectional into `/data/media`.

## Operator preconditions — NOT in this envelope

Click-ops and human gates, deliberately not manifests (they live in
`radarr.db`, so a manifest cannot express them without an app-side
config-as-code vehicle — same posture as Lidarr, and the reason
Recyclarr/Guide-Sync is the eventual GitOps answer):

1. **Naming scheme** set per §Naming SSOT (Settings → Media Management). Until
   it is set, imports work but names drift from the Jellyfin contract.
2. **Metadata consumers** enabled per §Metadata, everything else off.
3. **qBittorrent category** `radarr-movies` with save path
   `/data/torrents/complete`, created in the qBit UI **before** the download
   client is added here.
4. **VPN month.** Nothing downloads before the torrent tunnel exists; the
   download client stays unconfigured and Radarr idles with an empty library.
5. **No TMDb import lists.** Those are the only code path that talks to
   `api.themoviedb.org`; the CNP does not open it (`base/networking/cnp.yaml`
   records why). Enabling one is a new policy lane, not a world rule.

## Pending wiring

**Closed in this slice** (cine-harness-phase1 T1, human approval
`approve-all-three`, 2026-11-18):

- ~~**Reciprocal CNP halves.** A Cilium connection is admitted only when *both*
  ends allow it. Radarr's own policy says "grab qBittorrent" and "read Prowlarr";
  the matching ingress halves live in
  `apps/media/qbittorrent/base/networking/cnp.yaml` and
  `apps/media/base/networking/cnp.yaml` (prowlarr's policy) and are **not**
  present yet — so until they land, grabs and indexer sync read
  `POLICY_DENIED` against a perfectly healthy pod.~~ **Landed:** prowlarr egress
  → `radarr:7878` is lane 4 of `apps/media/base/networking/cnp.yaml` (that file,
  not `apps/media/prowlarr/`, is where prowlarr's policy lives), and qBittorrent
  ingress ← radarr on `8080` is lane 3 of
  `apps/media/qbittorrent/base/networking/cnp.yaml`. Both ends of both
  connections now allow.
- ~~**Aggregator entry.** `apps/media/production/kustomization.yaml` does not
  list `radarr/` yet: that entry *is* the production-adoption decision
  (`docs/conventions/kustomize-overlays.md` §4/§6) and it is a human call, made
  once the two lanes above are closed.~~ **Landed:** `../radarr/base` +
  `../radarr/base/storage` are listed in `apps/media/production/kustomization.yaml`
  (the storage entry pin-free, so the RecurringJobs keep `longhorn-system`).
  Prune-aware: dropping those two lines again deletes the manifests from the
  cluster; only the `/config` claim survives, via its `keep` policy.

Still open:

- **API key contract (T3).** The key is app-minted on first boot (prowlarr
  precedent) and nothing consumes it yet. When Bazarr lands, one OpenBao record
  feeds `RADARR__AUTH__APIKEY` here and `RADARR_API_KEY` in Bazarr from a
  single source, so reader and manager cannot disagree.

## Storage and backup

`/config` is a chart-managed 5Gi PVC on `longhorn-strict-local` (sqlite belongs
on strict-local, never on the media class), kept across `helm uninstall` by
`helm.sh/resource-policy: keep`, and enrolled in the `radarr` Longhorn
RecurringJob group (daily snapshot, retain 7; weekly S3 backup, retain 4). The
movie files are producer-owned and re-acquirable (ADR-047) — the job protects
the decisions, not the media.

## Access

`radarr.athanor.local` on the **internal** Gateway only (Tailnet + LAN;
`website-exposure.md`). No external route, ever, for a library manager.

## Observability: metrics absence declared

Radarr exposes **no** `/metrics` endpoint — upstream has no metrics controller.
Per the family rule the absence is declared rather than faked: no
`VMServiceScrape`/`VMPodScrape`, no `athanor.io/probe: blackbox` on its Service.
What you *can* observe: pod liveness/readiness on `/`, and container logs. The
`media` namespace already carries `athanor.io/metrics-scrape: "true"` for its
sibling qBit target — that label admits vmagent into the namespace and collects
nothing from Radarr until a scrape object exists here.
