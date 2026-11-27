# ytdl-sub preset para el lane youtube-vendor

Backend decidido: `ytdl-sub sub` sobre `subscriptions.yaml` (una suscripción por video; `url` es string único, no lista).
Fuente: `jmbannon/ytdl-sub`, docs `ytdl-sub.readthedocs.io`. Verificado con `ytdl-sub 2026.11.16`: la sintaxis vieja (`preset_parent`, `download_url`, `file_extensions`, flags `--download.url`) ya no existe.

## Por qué no yt-dlp pelado

yt-dlp sabe `--write-info-json`, `--write-description`, `--write-subs`,
`--write-auto-subs`, `--write-thumbnail`, `--embed-metadata`. Lo que NO sabe es
NFO ni numeración `sYYYY.eMMDDHH`: eso lo aporta ytdl-sub con sus presets
`Jellyfin TV Show by Date` (pone season poster en el folder del show y genera
tags NFO). Con yt-dlp puro el naming Jellyfin se reimplementa a mano.

## config.yaml mínimo (vendorear en el repo o en /config del job)

```yaml
configuration:
  working_directory: /data/media/youtube

presets:
  jellyfin_youtube:
    preset:
      - "Jellyfin TV Show by Date"
    download:
      url: ""  # lo pone cada suscripción
    overrides:
      tv_show_directory: "tv_shows"  # el preset padre arma Season/naming sYYYY.eMMDDHH
    subtitles:
      allow_auto_generated_subtitles: true
      embed_subtitles: false
```

## `subscriptions.yaml` (una suscripción por video, N URLs sueltas)

```yaml
nombre_corto_unico:
  preset: jellyfin_youtube
  overrides:
    tv_show_name: "Nombre del Show"  # si falta, derivalo del canal
  download:
    url: "https://www.youtube.com/watch?v=XXXX"
```

## Ejemplos

```bash
# Previsualizar variables de una URL (no baja nada)
ytdl-sub -c config.yaml view "https://www.youtube.com/watch?v=XXXX"

# Dry-run: qué nombres finales va a dejar, sin descargar
ytdl-sub -c config.yaml sub --dry-run subscriptions.yaml -m <nombre>

# Vendorear (el prompt de la skill termina acá)
ytdl-sub -c config.yaml sub subscriptions.yaml
```

Lo que deja por video: video (formato según fuente: webm/mkv/mp4) + `.info.json` + `.nfo` + `-thumb.jpg` + subs si YouTube las expone, más `tvshow.nfo`/`poster.jpg`/`fanart.jpg` por show.

## Ejecución en cluster (molde toolbox)

CronJob `suspend: true` (schedule imposible, ej. 31-Feb) que se clona a Job
one-off. Precedente: `mise/tasks/beets/run:1-40`, doc
`apps/media/beets/base/README.md:1-20`. El pod monta `qbittorrent-data` en
`/data` sin `subPath` (subPath rompe hardlinks: `EXDEV` en `link(2)`).

## Red (CNP)

Pod nuevo = lane de egress 443 a `world` con peer nombrado + DNS heredado de
`ccnp-global-dns-egress`, labels namespace-prefixed (ADR-040). Molde:
`apps/media/qbittorrent/base/networking/cnp.yaml:75-89` (lane 1: egress 443 a `world` + DNS heredado).

## Nota PKM (inbox, draft)

```yaml
id: <epoch>
aliases: []
tags: [video, youtube]
date_created: <fecha>
status: draft
videoId: <youtube_id>
channel: <canal>
library_path: /data/media/youtube/...
watch_status: pending
source_url: https://www.youtube.com/watch?v=...
```

Cuerpo: idea principal, `extractos/marcas` con timestamps, `mis ideas`,
relaciones. Regla 30 días: sin idea/extracto/relación se archiva o borra
(rama `docs/youtube-tv-research`, todavía sin mergear — la nota de research que
fija la regla llega con ella, no antes).

## Pendientes fuera del slice

- Registrar `media/youtube/` en `docs/guides/arr-stack-topology.md` + ADR-114
  (hoy lista `{movies,tv,music,comics,manga,games}`, §Layout canónico).
- Jellyfin L4: al desplegarlo, agregar el scan real al paso 5 de la skill.

## Sidecars para Audiobookshelf

El mismo batch de vendoreo deja, al lado del audio, los sidecars que ABS consume
en el scan local: `.nfo` con título/autores/series/colecciones, `cover.jpg` (el
`-thumb.jpg` que produce ytdl-sub se copia con ese nombre canónico porque ABS
prefiere una portada local), `.info.json` con `source_url`/`videoId` y
`metadata.json` con el descriptor `title.json` normalizado. `metadata.json` lo
escribe el paso de vendoreo desde el descriptor declarativo; ytdl-sub entrega
`.nfo`, `.info.json` y el thumb, pero no genera ese JSON por sí solo.

La identidad P0 no es la ruta: `source_url`/`videoId` se mapean al `identity.p0`
declarado (`canal:<videoId>`, o ISBN/OLID cuando existen) y esa misma clave viaja
al frontmatter `identidad` de la nota PKM. Autores, series y colecciones son P1
y pueden vivir en el sidecar/ABS; la crítica, el diario de escucha y cualquier
transcripción son P3/P4 y quedan en el vault: nunca se copian a la biblioteca.

Tras el batch, el scan se dispara con `POST /api/libraries/<id>/scan` usando el
token del host-plane. No hay clicks en la UI: la UI queda reservada al setup
inicial, igual que en `spoken-library`.
