# Lidarr (L3b — music library manager)

Owns: monitor artists/albums, grab direct to qBittorrent, import, rename. It is
the **only** writer of the music library: anything copied into
`/data/media/music` by hand bypasses the pipeline and Lidarr will never see it
(use `Wanted → Manual Import`, S5).

Layer map and the surrounding pipeline: `docs/guides/arr-stack-standards.md`
(L0–L4), `docs/research/lidarr-pipeline.md`. Feature doc:
`odd/tasks/lidarr-deployment.md` (specs S1–S16).

## Invariants (do not "optimise" these)

- **One mount, no subPath.** `qbittorrent-data` is mounted once at `/data`
  (S7/S12). subPath returns `EXDEV` on `link(2)` — live-proven — and turns
  every import into a full copy. Navidrome may use subPath because it mounts
  read-only and never creates a link.
- **Download dir and library root share the filesystem.**
  `/data/torrents/complete` → `/data/media/music`. `Remote Path Mappings`
  bridges containers, never filesystems.
- **Lidarr does not write tags** (`Write Tags: Never`, `import.move/copy: no`,
  S4). Tags belong to Beets, after seeding: rewriting a seeded file's inode
  poisons the swarm. The Beets vehicle is the suspended CronJob at
  `apps/media/beets/` (S10), run on demand.
- **The API key comes from the contract**, never from `/config/config.xml`
  (S13). One record (`k8s/media/lidarr`, property `api_key`) feeds
  `LIDARR__AUTH__APIKEY` here and `LIDARR_API_KEY` in soularr.
- **stable only** (S1). The nightly channel migrates the DB one way.

## Operator preconditions — NOT in this envelope

These are click-ops or human gates, deliberately not manifests:

1. **qBittorrent category** `lidarr-music` with save path
   `/data/torrents/complete`, created in the qBit UI **before** the download
   client is added to Lidarr (S11). Probe:
   `GET /api/v2/torrents/categories` must list it.
2. **The VPN month** (S3). Nothing downloads before the tunnel exists; the
   download client stays unconfigured and Lidarr idles with an empty library.
3. **The contract record** for the API key (S13). Until it exists the pod stops
   in `CreateContainerConfigError` — that is fail-closed, not a bug.
4. **`arr-stack-pipeline-canary.md` fixtures** for the acceptance run (S9).

## Not here on purpose

- No external HTTPRoute: internal gateway only.
- No metrics endpoint: Lidarr exposes none (the `media` namespace carries the
  cluster-wide scrape/perimeter labels).
