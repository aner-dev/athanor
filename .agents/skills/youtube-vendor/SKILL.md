---
name: youtube-vendor
description: "Trigger: vendoreame, vendorear youtube, youtube a jellyfin, yt-dlp urls, pasar links a jellyfin. Convierte 1-N URLs de YouTube en biblioteca Jellyfin + nota PKM sin comandos a mano."
license: Apache-2.0
---

# YouTube Vendor — URLs → Jellyfin + PKM

Scope: repo only. Sin MATERIAL secreto. Sin click-ops fuera de la UI del downloader si se usa. Jellyfin L4 sigue unstarted: el paso scan es fail-closed.

## Input

Una o más URLs de YouTube (watch, playlist, canal). Opcional: nombre del show para Jellyfin.

## Output

Archivos bajo `/data/media/youtube/` + sidecars (`.info.json`, `.nfo`, subs, thumb) + nota draft en `001 - captura/Videos/`. Luego STOP: el humano cura, la skill no publica nada.

## Invariants

- Writer único del subtree: el job de vendoreo en `/data/media/youtube/`. Nunca `media/tv/`, nunca segundo writer.
- Backend: suscripciones en `subscriptions.yaml` (una por video) + `ytdl-sub sub` con preset Jellyfin. yt-dlp pelado solo si se descarta Jellyfin.
- Si Jellyfin no está desplegado, se informa `scan pendiente (L4 unstarted)` y no se finge éxito.
- Toda URL queda trazada (`videoId`, `source_url`, `library_path`). Sin dumps JSON en el vault: solo destilado.
- Un solo PVC `qbittorrent-data`; config del job en su propio PVC `longhorn-strict-local` si persiste estado.

## Procedimiento

1. Validá URLs (watch/playlist/canal) y definí show destino. Si falta el nombre, derivalo del canal.
2. Previsualizá sin bajar: `ytdl-sub -c config.yaml view "<url>"` y dry-run con `ytdl-sub sub --dry-run subscriptions.yaml -m <nombre>` (ver `references/ytdl-sub-preset.md`).
3. Ejecutá como Job one-off efímero (molde toolbox `mise/tasks/beets/run`: CronJob `suspend: true` → Job). Nunca podman en la workstation para el lane del cluster.
4. Verificá archivos + `.info.json` + `.nfo` + naming `sYYYY.eMMDDHH` bajo `media/youtube/`.
5. Dispará scan Jellyfin si existe; si no existe, reportá pendiente y seguí.
6. Generá la nota inbox con el frontmatter del preset (ver references) y estado `draft`.
7. Reportá: paths, `videoId`s, scan (ok/pendiente), nota creada, próximo paso de cura a los 30 días.

## References

- `references/ytdl-sub-preset.md` — preset mínimo, `subscriptions.yaml`, ejemplos `sub`/`view`, Job one-off, CNP egress, nota PKM.
