# Research: selección del servidor de música (Navidrome vs resto)

Fecha: 2026-11-13. Estado: VEREDICTO — Navidrome titular, `epoupon/lms` único relevo.
Origen: prompt externo (DeepSeek Web UI) + scout propio en GitHub (13-nov-2026, todo verificado en repo/página, nada inventado) + approach del PKM + `odd/tasks/navidrome.md` (paper).

## 1. Requisitos que deciden (del PKM y del homelab)

Del approach cognitivo y el intent polímata (`pkm.musica`):

- Slot nocturno 60–120 min, **una obra completa, sin pantalla** → app móvil sobre Tailnet, gapless lado cliente, cola que se guarda y se retoma (Tempus/Supersonic sí; subtracks no).
- Repetición por días + diario → importan `playcounts`/`starred`/`playlists`, que viven en `navidrome.db` y NO se regeneran con rescan (backup real del sqlite).
- Metadata en tags + harness notes; **el player es solo transporte** → el servidor debe no romper clásica (`Album Artist`, `COMPILATION`, tags `work` distinguibles), no necesita entenderla a fondo.
- Nada de federación, Spotify, video musical ni teoría (vía B diferida).

Del homelab (single-node k8s):

- Binario único o imagen oficial, **sin BD externa** (mata Ampache/MySQL, Funkwhale/Postgres+Redis, Stretto/MongoDB).
- API Subsonic/OpenSubsonic (requisito móvil), chartless app-template, Tailnet+LAN, cero secretos por diseño.

## 2. Candidatos del prompt (veredicto corto, verificado)

- **Navidrome**: titular. 24.699 stars, push diario, GPL-3.0, Subsonic+OpenSubsonic+API Jellyfin, **SQLite-only** (Postgres es PR abierto #2821 desde 2024), imagen oficial `deluan/navidrome`. Reconoce `is_classical`/`showmovement` (PR #2601); `works`/`movements` en API solo en PR abierto #5659. Caveat: issue #1975 (locks SQLite sobre NFS) — no muerde acá (Longhorn es block, no NFS).
- **Jellyfin**: solo si se acepta experiencia musical básica a cambio de unificar. No es su carril (cine va por otro lado).
- **Funkwhale**: federación que nadie pidió + stack pesado. Deps confirmadas; el "~500 MB mínimo" del prompt **no tiene fuente upstream** (estimación de terceros).
- **Koel**: sin API Subsonic (confirmado: ausente de la lista oficial OpenSubsonic, player propio + tier pago) + stack PHP/MariaDB. Afuera.
- **Mopidy**: agregador (Spotify/YouTube/local), no servidor de biblioteca. Fuera de alcance.
- **Gonic**: 2.659 stars, **activo** (release 0.23.0 oct-2026, commits hasta el 12-nov) — el prompt lo declara "menos activo" y es **falso**. Go+SQLite, Subsonic+OpenSubsonic, jukebox gapless server-side. Contingencia single-binary, no titular (menos UI, comunidad chica).

## 3. Lo que el prompt no menciona (scout GitHub 13-nov-2026)

- **`epoupon/lms` (LMS, ≠ Lyrion) — único rival real.** 1.700 stars, activo (11-nov-2026), GPL-3.0, SQLite, C++20, Subsonic 1.16 + OpenSubsonic **con `works` y `movements`** (`SUBSONIC.md` del repo). Release groups, multi-disco, composer/conductor/lyricist, ReplayGain, Last.fm+ListenBrainz, transcoding. Pierde en comunidad chica, clientes menos probados e imagen menos rodada que `deluan/navidrome`.
- **Supysonic**: 290 stars, activo, Python+SQLite, API 1.12.0 sin OpenSubsonic. Funciona pero sin ventaja clásica.
- **Airsonic-Advanced**: dormido desde abr-2024 (~2,5 años). Afuera. (Fork `kagemomiji/airsonic-advanced` referenciado pero no verificado — no revierte el veredicto sin evidencia.)
- **mStream**: eliminó Subsonic en v6.26.0 (sep-2026) y recomienda Navidrome/Gonic. Afuera por decisión propia.
- **Polaris** (MIT, Rust): API propia, petición Subsonic abierta #229 sin resolver. Afuera (requisito móvil).
- **Stretto** (MIT): enlaza YouTube/SoundCloud + MongoDB, no sirve FLAC propios. Afuera.
- **Audiobookshelf** (15k stars): es de audiolibros/podcasts. Fuera de alcance.
- **Lyrion** (ex-Squeezebox): maduro pero SlimProto propio, cero Subsonic. Afuera.

## 4. Fact-check del prompt (honestidad del insumo)

| Claim | Veredicto |
|---|---|
| Gonic menos features y menos activo | **Refutado en actividad** (commits diarios, release oct-2026). Parcial en superficie (menos UI). Reformular: "más chico, no menos mantenido" |
| Koel sin Subsonic | **Confirmado** |
| Funkwhale ~500 MB mínimo | **Sin fuente** (deps pesadas sí confirmadas) |
| Navidrome idle 50–80 MB | **Refutado hacia abajo**: 14–26 MB medidos (toolchest, sizemyserver, Chikewa). El prompt lo hace ver más pesado de lo que es |

Conclusión sobre el prompt: conclusión correcta, evidencia descuidada (inventa números, ignora al único rival clásico-fuerte, omite el caveat SQLite-only).

## 5. Veredicto (razones propias, no las del prompt)

Navidrome gana por: API verificada + imagen oficial + desarrollo diario + comunidad 24k (menor riesgo operativo en k8s); SQLite-only encaja en single-node sin BD externa (esto solo elimina a Ampache/Funkwhale/Stretto); y su único déficit real (`works`/`movements` en API, PR #5659 abierto) **no bloquea**, porque el diseño ya pone la metadata en tags+harness con el player como transporte.

## 6. Lo que queda para el ODD (nada previo que racionalizar)

Verificado hoy contra upstream (navidrome.org + website repo + issue #531):

- **Config keys — RESUELTO.** Toda opción es env var con prefijo `ND_`, mayúsculas, nested con `_`: `Scanner.Schedule` → `ND_SCANNER_SCHEDULE` (≥v0.55; antes `ND_SCANSCHEDULE`, ya no funciona — truecharts #35274). Fuente: `navidrome.org/docs/usage/configuration/options`. El paper usaba `Schedule 0`/`PurgeMissing` nominales: normalizar a `ND_SCANNER_SCHEDULE` / `ND_SCANNER_PURGEMISSING` al escribir values.
- **UID — RESUELTO.** La imagen no tiene PUID/PGID (issue #531, deluan 2020): corre con el `user:` que se le dé; debe ser dueño de `/data` (si Docker crea el dir, queda root y muere con `Database could not be opened!` — website #427). `568:568` + `EnforceNonRootUser` + `/music` RO es consistente con docs (`.../usage/admin/security`: no correr como root).
- **Abierto para authoring en el ODD**: comportamiento con carpeta de música ausente (CrashLoop en `ND_MUSICFOLDER`?), phone trust de la CA privada (solo Roku está resuelto), lane de backup sqlite (provisorio: snapshots Longhorn + semanal S3; RustFS sigue OPEN).
- **Pre-deploy (humano/ops, no racionalización)**: seed manual de `media/music` — el dir no existe (`init-data-dirs` solo crea `torrents/{incomplete,complete}` + `media`; kubelet lo autocrea como subPath mount, pero vacío = escaneo vacío). Deploy una vez, con biblioteca.
- **Relevo LMS**: reevaluar solo si un cliente exige navegación por obra y Navidrome sigue sin exponer `works`/`movements` (vigilar merge de #5659).

## Fuentes primarias

- `navidrome.org/docs/usage/configuration/options`, `/docs/installation/docker`, `/docs/usage/admin/security`
- `github.com/navidrome/navidrome` (PR #2601, #5659, #2821, #5258; issues #531, #1975), `github.com/navidrome/website` (#427, fbc7585)
- `github.com/epoupon/lms` (`SUBSONIC.md`), `github.com/sentriz/gonic` (commits atom), `github.com/IrosTheBeggar/mStream` (`upstream:docs/subsonic-deprecation.md`), lista oficial `opensubsonic.netlify.app/docs`
- Comparativa terceros (solo para el número Funkwhale, tratado como no-fuente): `selfhosting.sh/compare/funkwhale-vs-navidrome`
