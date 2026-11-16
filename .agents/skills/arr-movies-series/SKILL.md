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

## Metadata egress (the proxy plane, 2026-11-16)

`toFQDNs` es una **caché**, no una regla: cuando el proxy FQDN de Cilium está
mudo (`received=0`, caché vacía) las APIs de metadata mueren con
`EHOSTUNREACH 113` aunque el DNS resuelva, y la política se lee como si cubriera
al peer. La respuesta del stack es un forward proxy en el mismo namespace
(`apps/media/gost`: HTTP CONNECT `:8888` + SOCKS5 `:1080`), `HTTP_PROXY` /
`HTTPS_PROXY` / `NO_PROXY` en el cliente y una lane `toEndpoints` al proxy en el
CNP del cliente. Nunca lo "arregles" abriéndole `toEntities: world` al cliente, y
nunca borres la regla `toFQDNs`: se queda para el día que el datapath se repare.
La prueba es un par: un lookup autenticado desde el pod del cliente devuelve 200
**y** el log del proxy muestra `[http] <podIP> -> http://:8888 -> <host>:443`.
El razonamiento completo, incluido el caveat de k3d (probar contra el pod IP,
nunca contra el ClusterIP): `docs/til/2026-11-16-cilium-fqdn-proxy-mute-forward-proxy.md`.

## Procedimiento
1. Prowlarr primero (indexers + Sync Level), después Radarr (movies-first), Jellyfin monta `media/` RO por `http` en LAN.
2. Jellyfin admin + *arr UIs Tailnet-only; solo consumers con `*.athanor.local`.
