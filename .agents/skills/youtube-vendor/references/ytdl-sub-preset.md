# ytdl-sub preset para el lane youtube-vendor

Backend decidido: `ytdl-sub dl` (one-shot por CLI, no requiere subscription file).
Fuente: `jmbannon/ytdl-sub`, docs `ytdl-sub.readthedocs.io` (página `usage`, presets `tv_shows`).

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
      preset_parent: "Jellyfin TV Show by Date"
      download:
        download_url: null  # lo pone cada invocación dl
      output_options:
        output: "tv_shows/{show_name}/Season {upload_year}/s{upload_year}.e{upload_month}{upload_day}{upload_hour}{upload_minute} - {title}"
      file_extensions:
        thumbnail_extension: jpg
      subtitles:
        subtitles_allow_auto_generated: true
        subtitles_embed: false
```

## Ejemplos

```bash
# Previsualizar sin bajar (qué variables resuelve el preset)
ytdl-sub -c config.yaml view --preset jellyfin_youtube \
  --overrides.show_name "Canal X" \
  --download.url "https://www.youtube.com/watch?v=XXXX"

# Vendorear 1-N URLs sueltas (el prompt de la skill termina acá)
ytdl-sub -c config.yaml dl --preset jellyfin_youtube \
  --overrides.show_name "Canal X" \
  --download.url "https://www.youtube.com/watch?v=A" \
  --download.url "https://www.youtube.com/watch?v=B" \
  --download.url "https://www.youtube.com/watch?v=C"
```

Lo que deja por video: `.mp4` + `.info.json` + `.nfo` + `-thumb.jpg` + subs
si las hay, más `tvshow.nfo`/`poster.jpg`/`fanart.jpg` por show.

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
