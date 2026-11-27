# ODD: Navidrome music lane — paper decisions (no cluster)

Status: PAPER. No manifests in this slice — decisions only, so the deploy
slice lands once with a library. Deploy ODD: `odd/tasks/navidrome-deployment.md`
(branch `feat/navidrome`). Base `forgejo/main`. Depends on: D2
(landed as `feat/qbittorrent-d2-single-mount`), `feat/prowlarr` merged
(`media` ns exists), ns-migration of qBit into `media`, seed of
`media/music`.

## Why this exists

Navidrome is the self-hosted music server (Subsonic/OpenSubsonic, Go+React,
SQLite). The player is transport only — metadata comes from tags + harness
notes. Deploying it with an empty RO library has zero user value and risks a
CrashLoop on missing `ND_MUSICFOLDER`, so: paper now, deploy once with music.

## Decided (paper, free to change until manifests)

- Vehicle: chartless app-template 5.3.0 per ADR-113 (no upstream Helm chart —
  navidrome.org documents Docker/binary only, helm-charts repo 404s).
  Image `deluan/navidrome` tag+digest read from registry at authoring time
  (ADR-009/015, never invented, never `:latest`).
- Identity: `568:568` + `fsGroup 568` + `UMASK 002`, `strategy: Recreate`,
  probes on `/ping`.
- `/data` (sqlite): PVC `longhorn-strict-local` 1–2Gi, `keep`,
  RecurringJob group `navidrome`. Backup verdict (made once, not retrofitted):
  `navidrome.db` holds playlists/starred/playcounts — NOT regenerable by
  rescan, unlike Prowlarr's indexer cache. Proposed: Longhorn snapshots +
  weekly S3; RustFS lane decision stays OPEN with follow-up (never silent).
- `/music`: `subPath media/music` RO off the shared claim — possible only
  after qBit lives in `media` (PVCs are namespace-local; no cross-ns mount,
  no second RWX music PVC per single-FS invariant).
- Scanner: `ScanOnStartup=true` at deploy, `Schedule 0` (watcher on same RO
  PVC), `PurgeMissing: never` while Lidarr moves files.
- Exposure: Route `navidrome.athanor.local` on internal-gateway/websecure;
  CNP ingress `fromEntities: [ingress] → 4533` + family lane
  `namespace: media → 4533`; egress nothing beyond inherited DNS (no
  Deezer/Last.fm/Spotify agents in v1). Tailnet ACL already carries 4533;
  Blocky wildcard already covers the name.
- Secrets: NONE by design (app mints its own admin in `navidrome.db`).
  No `secrets/contract.yaml` edit by an agent, ever.
- Observability: metrics absence declared in README (no `/metrics`
  expected); no `VMServiceScrape`, no `athanor.io/metrics-scrape` label,
  no `athanor.io/gateway` label (reserved-pending).

## Deploy acceptance (with library)

1. Mount `/music` RO, scan, verify `Album Artist` grouping +
   `Various Artists`/`COMPILATION=1` on real albums + classical `work`
   tags distinguishable.
2. Probe hardlink path unaffected (D2): `ln complete/x media/.probe`
   same inode, then remove.
3. Players: subtracks (primary mobile) and Feishin (primary desktop) are the
   defaults; Tempus is the mobile fallback when true server-side queue sync is
   required and Supersonic the desktop fallback. Verify queue save/load per
   client; visual theme is an optional observation, never an acceptance gate.

## Open at authoring time (verify before writing values)

- Exact Navidrome config key spelling (`ScanOnStartup` vs `ND_*`,
  `Scanner.PurgeMissing`) — upstream docs fetch failed during paper.
- `deluan/navidrome` default runtime UID + behavior with missing music
  folder (emptyDir + `ScanOnStartup=false` + `no-library` README if the
  exposure path must be proven early).
- Phone trust of the private CA for `https://navidrome.athanor.local`
  (only Roku addressed in standards).

## Explicitly NOT in v1

Cross-ns PVC mount; second RWX music PVC; fake test albums in the Retain
library; `PurgeMissing` delete mode; `default` RecurringJob group;
reverse-proxy-auth wiring; SOPS under `apps/`.
