# Research: Lidarr en el pipeline musical (roles, límites, handoffs)

Fecha: 2026-11-13. Estado: MAPA CERRADO — el procedimiento L3b fija los handoffs de §6.
Origen: scout verificado en `wiki.servarr.com`, `trash-guides.info`, `github.com/Lidarr/Lidarr`. Rama: `feat/navidrome` (docs).

## 1. Roles: quién es quién (corrige "Lidarr = Prowlarr de música")

- **Prowlarr** = gestor de indexers, plano de configuración. **No sincroniza download clients** a los apps (solo sirven para buscar dentro de Prowlarr). Sync a Lidarr en `Settings → Apps` (`Add and Remove Only` / `Full Sync` / `Disabled`), por categorías: un indexer solo-`tv` no se sincroniza a Lidarr.
- **Lidarr** = library manager + automatización ("monitor RSS feeds… grab, sort and rename… upgrade"). Ciclo: RSS cada 15–60 min sobre lo nuevo (huecos solo vía Wanted→Missing/Cutoff Unmet o búsqueda manual) → grab **directo a qBit** (Prowlarr no proxya) → vigila la cola por API → importa → matchea → renombra.
- **Import/rename: solo Lidarr.** Copiar archivos al root folder bypasea el pipeline (no los levanta). Externo (Bandcamp, slskd) → `Wanted → Manual Import`.

## 2. Metadata y tagging (corrige "tagging básico": escribe, y eso es riesgo)

- Fuente única **MusicBrainz**, sin override local; propagación por metadata server Servarr **horaria**. Modelo: `Album` = release group, `Release` = edición; no se añaden tracks ni prensados sueltos; descarta releases con recordings de video.
- **Sí escribe tags**: `Write Metadata to Audio Files` (sync total / solo import inicial / solo descargas nuevas / nunca) + `Embed Cover Art` + `Scrub Existing Tags`. **Riesgo material**: sin protección de hardlink — reescribe in place y **corrompe la copia en seeding**. Decisión de diseño: modo + prohibición de retag mientras se seedea.
- Naming sin tokens work/movement; **clásica fuera del sweet spot** ("expect substantial manual work", Beets/Picard como compañeros). **work/`mb_workid`/parentwork = territorio Beets** (plugin `parentwork`, "especially designed for classical music"). Valida el split de `arr-music`: Lidarr mueve, Beets etiqueta lo clásico.
- No verificado: tabla campo-por-campo de frames que escribe Lidarr (`audio-tags-reference` = 404); sin evidencia de WORK/MOVEMENT por Lidarr.

## 3. Quality profiles y Custom Formats (corrige "sin TRaSH no hay CF")

- **CF sí existen**: ReleaseTitle regex, ReleaseGroup, IndexerFlag, Source, score + `Minimum Custom Format Score`, import/export JSON, Test Parsing. Lo que no existe es guía TRaSH (verificado: "TRaSH Guides do not have any guides related to Lidarr" → derivan a **la guía comunitaria de Davo**). Destilar Davo a procedimiento propio + Min score para forzar FLAC.
- Qualities con nombre: `FLAC`, `APE`, `WavPack`, `WAV`, `WMA`; **mp3/m4a/ogg/opus caen en `Unknown`** → reglas por quality los tratan como intercambiables. Quality definitions en kbps (sanity contra mal etiquetado).
- Debilidades vs Radarr/Sonarr: matcher por distance scoring (`media_format` pesa 1.0; CF sin efecto en import — feature #186 abierto desde 2018); **failed-download handling con redownload solo Usenet** (torrents: loop manual + `Remove and Blocklist`); listas (Spotify/Last.fm) lentas + 429; colecciones sueltas/clásica/singles fuera de alcance.
- Madurez: README advertía metadata server "recovering and rebuilding the cache" (GHI 5498) — comprobar estado antes de comprometerse.

## 4. Download clients y listas

- **qBittorrent sí**, con seed ratio **y** seed time por API (= tu ética de burst). Torrents: qBit, Transmission, Deluge, rTorrent, uTorrent, Vuze, Flood, Hadouken, Aria2, Download Station, Freebox + blackhole. Usenet: SABnzbd, NZBGet + otros.
- Import lists confirmadas: **Spotify**, **Last.fm** (sync lento por diseño; `POST /api/v1/command {"name":"ImportListSync"}`). Catálogo completo no verificado (`/lidarr/import-lists` = 404).
- Plugins (solo `develop`/`nightly`): indexers/DC de Soulseek, Deezer, Tidal… volver a `master` puede exigir restore (migraciones one-way).

## 5. Handoffs que el procedimiento L3b debe fijar

1. Prowlarr→Lidarr: nivel de sync (Full Sync pisa settings), categorías music en el test.
2. Lidarr→qBit: una category (p.ej. `lidarr-music`); **mismo filesystem** download-dir↔root o copy doble (Remote Path Mappings si cruza contenedores).
3. qBit→import: pausar, no remover (si el cliente borra el torrent se pierde el import); fallos = revisión manual.
4. Tag-writing: modo decidido + nunca retag en seeding (hardlink).
5. Lidarr→Beets: **Beets después**, sin pelear ownership; Beets dueño de work/parentwork/composer/lyrics.
6. Library→Navidrome: "reads only tags and is indifferent to folder structure" → **tags = contrato**; refresh vía Custom Script on-import.

## 6. Gaps explícitos del procedimiento

Contrato paths/hardlinks; política scrub; rama clásica (Beets manda); CF con Min score FLAC; loop manual de fallos torrent; Manual Import para externo y elección de prensado; búsqueda por MBID de **release group**; releases duración 0 / `Type: Unknown`; refresh Navidrome; guía de Davo destilada; estado del metadata server.

## Fuentes

- `wiki.servarr.com/{prowlarr,lidarr/faq,lidarr/settings,lidarr/concepts,lidarr/naming-guide,lidarr/tips-and-tricks,lidarr/troubleshooting,lidarr/supported}`
- `trash-guides.info/Lidarr`, `github.com/Lidarr/Lidarr` (README, #186, #444, #5498), `beets.readthedocs.io` (parentwork)
