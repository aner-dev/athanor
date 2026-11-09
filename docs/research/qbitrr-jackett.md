# Research: qBitrr + Jackett — relevance for the arr-stack

Date: 2026-11-09. Slice: `feat/qbittorrent-server` (stacked on `feat/arr-stack` #350).
Question: should either be integrated? Verdict first: **neither as base; qbit_manage later as L1.5 housekeeping.**

## What qBitrr is (not a typo)

Feramance/qBitrr (PyPI `qBitrr2`, image `feramance/qbitrr`, MIT): "intelligent glue between qBittorrent and the *Arr ecosystem". Config `[qBit] Host/Port/User/Password` + one section per *arr (`URI`, `APIKey`, `Category`) + `[Settings] CompletedDownloadFolder`. Features: stalled/failed detect + auto-blacklist + re-search, auto-search missing/upgrades, seeding ratio/time per tracker, HnR protection, auto-pause on disk, Overseerr/Ombi, multi-qBit ("VPN isolation"), React WebUI. Ref: https://github.com/Feramance/qBitrr

Confused names, real layers:
- qBittorrent = client (L1, decided).
- qbit_manage (StuffAnThings) = housekeeping INSIDE decided model: tags per tracker, category per `save_path`, `cat_change`, remove unregistered/orphaned, **tag_nohardlinks**, share limits, recycle bin, scheduler, webhooks. L1 housekeeping. Ref: https://github.com/StuffAnThings/qbit_manage
- qBitrr = L1.5 that re-implements *arr search. NO.
- autobrr = IRC/RSS announces → client or *arr (early swarm). Own intro: "This isn't needed if your use case is feeding the *arrs only. Since they have RSS support already". NO for this stack. Ref: https://autobrr.com/introduction
- cross-seed = cross-seeding from existing torrents; requires Torznab via Prowlarr or Jackett. Consumer of L2, phase 2. Ref: https://github.com/cross-seed/cross-seed

## Jackett vs Prowlarr (L2)

Jackett (https://github.com/Jackett/Jackett) = translation proxy to Torznab/TorrentPotato. No Prowlarr mention, no sync to *arr: one manual Torznab indexer per tracker per app; its own README warns the `all` endpoint loses per-indexer control and caps at 1000 results.

Prowlarr (https://github.com/Prowlarr/Prowlarr) = same proxy PLUS Indexer Sync to Lidarr/Mylar3/Radarr/Readarr/Sonarr ("no per app Indexer setup required"): Sync Level (`Add and Remove Only` | `Full Sync` | `Disabled`), App Profiles, sync by capabilities/categories, priorities travel to apps, per-indexer proxy (SOCKS/HTTP/FlareSolverr). Quick-start: https://wiki.servarr.com/prowlarr/quick-start-guide — "Download clients are for Prowlarr in-app searches only and do not sync to apps".

TRaSH only maintains Prowlarr guides (https://trash-guides.info/Prowlarr/); no Jackett page. Verdict: **Prowlarr is L2 SSOT; Jackett as base duplicates and degrades it** (two truths, two API keys, Full Sync fighting manual Torznab entries). Sole exception: a private tracker with no Prowlarr definition → Generic Torznab in Prowlarr pointing at Jackett, if and only if that tracker appears.

## ROI (what matters)

- qbit_manage: NO with 5 manual movies (cost > saving). YES from the first paid burst (≈200 torrents / 300-500 GB): share limits (1.0 / 72h rule), remove-unregistered (ban avoidance), tag_nohardlinks (L0 regression detector), recycle bin + disk auto-pause. ~5 min/torrent manual (~16h/burst) vs ~2h setup + pin. Slice AFTER torrent-plane works, BEFORE first paid month. Watch: pin cross-check vs `qbittorrent-api` SUPPORTED_VERSIONS.
- qBitrr: NO. Parallel searcher burns API hits against Query/Grab limits, extra secret + path-mapping surface, noise while netns is VPN-blocked by design.
- Jackett base: NO. Conditional patch only (above).
- autobrr / cross-seed: NO now; cross-seed phase 2 with private-ratio trackers.

## Slice boundary (binding)

`feat/qbittorrent-server` stays thin: gluetun + qBit (+ `/data` wiring from L0). No qBitrr, no Jackett, no housekeeping in this slice. qbit_manage = later L1.5 slice with its own secret + pin + scheduler decision. Prowlarr slice owns Sync Level + the "does NOT sync download clients" boundary.
