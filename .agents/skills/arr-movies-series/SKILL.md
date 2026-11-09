---
name: arr-movies-series
description: >
  Trigger: radarr, sonarr, prowlarr, jellyfin, naming, quality profiles,
  TRaSH, feat/radarr. L2+L3a del arr-stack: indexers SSOT, hardlinks,
  naming Jellyfin-flavoured. Sin MATERIAL secreto.
license: Apache-2.0
---

# Movies & Series

Scope: homelab repo only. Prowlarr (L2) + Radarr/Sonarr (L3a) + Jellyfin (L4). Shapes TRaSH-grade, no click-ops.

## Invariants
- Mismo FS obligatorio (hardlinks + atomic moves default); Remote Path Mapping = síntoma de mount roots divergentes.
- Prowlarr SSOT de trackers; **no syncea download clients**; `Full Sync` choca con config-as-code.
- Naming Jellyfin: folder `[imdbid]/[tvdbid]`, ID en file mejor que en folder, filtrar reservados, `Season {season:00}`.
- Quality: Quality > CF > protocolo > indexer; Proper "Do Not Prefer"; perfil HD Bluray+WEB 6–15GB/1080p (Remux 20–40GB pega en 810GB).
- Recyclarr/Guide-Sync como CronJob (GitOps) en vez de UI.

## Procedimiento
1. Prowlarr primero (indexers + Sync Level), después Radarr (movies-first), Jellyfin monta `media/` RO por `http` en LAN.
2. Jellyfin admin + *arr UIs Tailnet-only; solo consumers con `*.athanor.local`.
