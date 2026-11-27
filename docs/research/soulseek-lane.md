# Research: Soulseek lane (slskd + bridge → Lidarr import)

Fecha: 2026-11-13. Estado: VEREDICTO — slskd + soularr, slice 1. Nicotine+ = puerta manual, nunca pipeline.
Origen: scout GitHub + docs oficiales (todo verificado, nada inventado). Rama: `feat/navidrome` (docs) — los manifests van en su propio lane cuando el VPN lo habilite.

## 1. slskd — el pilar (veredicto: apto)

- Daemon cliente-servidor con UI web + API REST (`/api/v0/...`, `X-API-Key`, roles + CIDR por key, JWT alternativo), Swagger en `/swagger` (flag `feature.swagger`), métricas `/metrics`, webhooks y "scripts" de usuario sobre eventos (= disparador de post-proceso). Fuente: `github.com/slskd/slskd` (4.279★, AGPL-3.0, v0.26.2 2026-10-23, push 2026-11-13).
- Docker/binarios oficiales; **sin chart oficial** (comunidad: TrueCharts, bjw-s app-template en home-ops). Usa websockets/SignalR → el proxy debe hacer `Upgrade`. No soporta `X-Forwarded-For` a propósito → auth/IPs en el borde, no en CIDR por key tras ingress.
- Recursos: sin cifra oficial; mantenedor "no bajaría de 512MB, me sorprendería >2GB", usuario 125MB ocioso (discussion #1703). El share-cache es el consumidor (`memory` vs `disk`; OOM con shares grandes, issues #1358/#1372). Dimensionar: ~512Mi–1Gi, techo 2Gi, cache en disco si el nodo es chico.
- **¿VPN como torrents? NO igual.** Sin tracker; el riesgo no lo impone el protocolo. Pero sí conviene **puerto de escucha abierto** (`soulseek.listen_port`, default 50300): sin forward hay malos resultados y no browse. Integración VPN **opcional y no enruta tráfico**; con gluetun ya presente por el plano torrent, `integration.vpn` + `port_forwarding` es lo único que da puerto dinámico correcto. Soulseek es protocolo sin cifrar (aviso de Nicotine+); tu ética (nunca P2P sin VPN) lo pone detrás del plano existente, no en red propia.

## 2. Nicotine+ — fallback manual (veredicto: fuera del pipeline)

Cliente GTK desktop (estable 3.3.11). Existe `--headless` básico pero **sin documentar en `doc/`** (0 hits) y sin API/servidor. Uso: operador buscando a mano, o contenedor noVNC de terceros. Nunca componente del pipeline.

## 3. Bridges Lidarr↔Soulseek (Lidarr nativo: NO — wiki `/lidarr/supported`, pedido #444 cerrado sin implementar)

- **soularr (`mrusse/soularr`, NO `mruscetta` — 404) — slice 1.** 1.014★, GPL-3.0, v1.2.3, push 2026-10-22. Mecánica verificada en `soularr.py`: lee wanted de Lidarr (`get_wanted` missing/cutoff_unmet, paginado), encola en slskd (`transfers.enqueue`), taggea con mutagen, importa con `DownloadedAlbumsScan` + poll (timeout 3600). Script por intervalo, no download-client. Requiere que Lidarr vea el download_dir de slskd con **mismo UID/GID** (mismo PVC/`fsGroup`).
- **`Lidarr.Plugin.Slskd` (allquiet-hub) — alternativa.** Indexer + download client dentro de Lidarr. 64★, push 2026-10-27. Requiere Lidarr **nightly** (plugins no están en stable) + slskd ≥ 0.26.0 + key `readwrite` (con 0.26.2 pide `administrator` por bug revertido). Costo: correr nightly + egress a github.com al instalar.
- **`slusk` (hyzr-dev/slusk) — observar.** Go, 16★, un autor, estado en Postgres, cliente propio (slskd opcional experimental), dashboard. Hoy no.
- Plugin nativo de Lidarr en `develop` existe (Soulseek indexer/DC) pero exige nightly: misma conclusión que el plugin — no para slice 1.

## 4. Arquitectura slice 1 (una lane)

Lidarr define el wanted → slskd busca/descarga (estado en PVC `/app`, cache disco) → soularr taggea + dispara `DownloadedAlbumsScan` → Lidarr importa → Beets (clásica) → Navidrome. Observabilidad: `/metrics` slskd + logs soularr (no hay job-events). `listen_port` estático con forward real en el borde; VPN reusando gluetun.

## 5. Cuatro repos fuera del scout (análisis 2026-11-13, operador)

- **Tubifarry (`TypNull/Tubifarry`, MIT) — alternativa al bridge que hay que mirar en serio.** Plugin de Lidarr (install por URL en `System → Plugins`): Slskd como **indexer + download client dentro de Lidarr** (nativo-ish, sin script externo), más Queue Cleaner, Codec Tinker (conversión FFmpeg por reglas), Lyrics Fetcher (LRCLIB/Genius, `.lrc` + embed), Search Sniper, MetaMix (Discogs/Deezer/Last.fm) y listas Arr-Soundtracks. Requiere Lidarr con soporte de plugins (= nightly, mismo costo que `Lidarr.Plugin.Slskd`). **Riesgo propio**: Codec Tinker convierte formatos — para FLAC puro debe estar OFF o auditado. Revisa el orden slice 1: soularr (externo, corre en stable) vs Tubifarry (integrado, más rico, pide nightly + disciplina de no-conversión).
- **sockseek (`fiso64/sockseek`, ex-`sldl`) — batch manual, no pipeline.** CLI C# scriptable: query, playlists Spotify/YT, CSV, URLs MusicBrainz/Bandcamp/SoundCloud, ranking con `--pref-format flac`, modo daemon/remote (`:5030`). No comparte (v4 promete cliente completo + UI) → exige cuenta separada si corrés otro cliente. Encaje: **herramienta de burst por wantlist** (CSV o colección MB → flac) con import posterior vía Manual Import/beets. Fricción: Spotify exige app propia con Premium del dueño.
- **aurral (`lklynet/aurral`) — capa discovery, evaluar después.** "Find new music, get it, play it, on your own server": discovery con razones, Flows (playlists programadas que se descargan solas), import Spotify/YT/Last.fm/ListenBrainz, biblioteca propia (**Lidarr opcional**), descargas vía yt-dlp/slskd/Usenet/Tidarr/deemix, escucha por browser/Subsonic/carpeta a Navidrome-Plex-Jellyfin. Hoy no decide nada; cuando L3b ande se evalúa si compite o complementa a Lidarr.
- **SeekerAndroid (`jackBonadies/SeekerAndroid`, GPL-3.0-only) — herramienta de bolsillo.** Cliente Soulseek completo para Android (búsqueda, wishlist, descarga, share, chat, port forwarding; Play + IzzyOnDroid). No es infra: es rescate manual desde el teléfono; lo descargado cae en el teléfono, no en el pipeline.

## 6. Abierto para el lane (no para hoy)

Imagen exacta (`slskd/slskd` Docker Hub vs `ghcr.io/slskd/slskd` vista solo en terceros); CPU/RAM medidos en k8s; comando de import de slusk (¿`DownloadedAlbumsScan`?); versión de Nicotine+ con `--headless`. Estado slskd→PVC y `fsGroup` compartido se fijan al escribir manifests.

## Fuentes

- `github.com/slskd/slskd` (README, `upstream:docs/config.md`, `upstream:docs/reverse_proxy.md`, discussion #1703, issues #1358/#1372)
- `github.com/mrusse/soularr` (`soularr.py`, README), `github.com/allquiet-hub/Lidarr.Plugin.Slskd`, `github.com/hyzr-dev/slusk`
- `wiki.servarr.com/lidarr/supported`, `Lidarr/Lidarr#444`
