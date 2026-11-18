---
name: arr-games
description: >
  Trigger: romm, emulación, emulator, retroarch, ES-DE, ROM, DAT, redump,
  no-intro, RPCS3/PS3, shadPS4/PS4, media/games, gamepad/DualShock.
  L3c del arr-stack: gestor DAT escribe, RomM lee, cinco capas, techo real
  del host. Sin MATERIAL secreto.
license: Apache-2.0
---

# Games (L3c — gestor DAT + RomM)

Scope: homelab repo only. La pata es el **molde música, no el de películas**: el gestor basado en DAT es el único writer de `media/games`, RomM es consumer RO y dueño de P0+P1 como caché regenerable. El *para qué* vive en `docs/guides/arr-stack-intent.md`.

## Invariants
- **Cinco capas, no una**: core ≠ frontend ≠ library manager ≠ adquisición ≠ save/sync. Decir "usemos RetroArch" elige la capa 2 y deja la 1 sin decidir: **RetroArch es un frontend que hospeda cores, no un emulador**. Y DuckStation (el mejor core de PS1) se relicenció CC-BY-NC-ND y **prohíbe el empaquetado**, así que "todo por RetroArch" ya perdió PS1. Catálogo por plataforma: `docs/research/videogames-lane.md` §2.
- **Split de dueñidad**: el gestor DAT escribe, **RomM nunca escribe** en `media/games` (solo `readOnly` sobre su `subPath`); `/config` de RomM —DB, save-states, BIOS— es el único lugar irreemplazable de la pata. Mismo molde que `arr-music` (Beets escribe, Lidarr no, Navidrome lee).
- **`games` es un kind de media, no una jerarquía**: `roms/`, `isos/`, `emu/`, `retro/` están prohibidos como directorio. Profundidad 3 = `games/<platform>/`, y el slug lo fija el reader (`snes`, `psx`, `ps2`, `gba`): el path es una clave, no una etiqueta — cambiar el slug rompe el catálogo, cambiar el nombre no.
- **Un solo PVC, un solo filesystem**: el writer monta el volumen entero **sin `subPath`**; el consumer RO por `subPath`. La regla y su probe son de `arr-stack-standards.md` L0 y del skill `storage` (pieza 0) — no se re-deciden acá.
- **BIOS y firmware no son media**: viven con el reader, se nombran, nunca se versionan ni se copian al catálogo.
- **Nada de Batocera ni Lakka**: son *appliance OS* que asumen dueñidad de la máquina, no recursos reconciliables; su scraper además duplica la dueñidad de metadata de RomM.

## Admisión de fuentes
- **Dos clases de adquisición, y el PC va primero.** *Clase A*: hay versión de PC (medido: 90,3 % de los notables de PS4, 57,4 % de PS3) → corre por **Proton**, que es capa de compatibilidad y no emulador: no hay nada que emular, y **no toca la lane DAT**. *Clase B*: exclusivo de plataforma (el residual 9,7 % / 42,6 %) → DAT verificado, emulador, port nativo o recompilación estática. La emulación es el **fallback del residual, nunca el plan**. SSOT: `docs/guides/arr-stack-acquisition-classes.md`.
- **DAT-first, dentro de Clase B.** Un DAT (No-Intro cartucho, Redump óptico, MAME/FBNeo arcade) es un manifiesto nombre+tamaño+checksum por archivo, verificable por CRC32+tamaño: determinista ⇒ forma de CronJob, no de humano. Un repack de scene no trae manifiesto, y ese es justo el ruido que un corpus de estudio excluye.
- **Firewall de trackers.** Sin `indexer-definition` en `Prowlarr/Indexers` no hay admisión (G1): GGn, Pleasuredome y Underground-Gamer no la tienen ⇒ cerrado, por bueno que sea el catálogo; bitgamer y pixelcove sí. Los cinco gates, el scoring y el binding son del skill `torrent-plane` y de `docs/guides/torrent-provider-criteria.md`.
- **Prowlarr no tiene tipo de aplicación de juegos** (PR #2725 abierto) ⇒ no hay Sync aguas abajo: un indexer de juegos se busca a mano. Y no se escribe un manager de juegos: la lane DAT no busca nada.
- **La completitud no se admite.** El canon cabe; la generación no, ni en 400 GB ni en 2 TB, y el intent tampoco la quiere.

## Lo que rompe en silencio
- **El mapeo de categorías es arbitrario por definición**: `blueroms.yml` manda SNES y N64 a `Console/NDS` y PS1/PS2 a `Console/PS3`. No hay categoría ROM en Newznab ⇒ filtrar ROMs por categoría es no fiable por construcción.
- **Importar por copia cuesta 2× y está permitido solo porque el seed sobrevive**: el fallback tracker cae en `torrents/complete` y desde ahí se importa a `games/`. La copia silenciosa que deja el seed huérfano es el defecto que L0 prohíbe, no una optimización.
- **Save-states y BIOS son irreemplazables.** Nunca los razones como re-descargables: ADR-047 ("re-descargable, sin offsite") sumó una cuarta clase el 2026-11-17 — *irreemplazable*: Retain + snapshots **y** lane S3. Aplicarle la regla vieja a un save-state borra algo que no vuelve.
- **RomM cambia rápido**: su DB se re-deriva de IGDB/ScreenScraper y exporta `gamelist.xml`, así que es caché. Meter un activo (P3/P4) ahí invierte R2. Planos y reglas: `docs/conventions/metadata-enrichment.md`; ningún library manager guarda crítica.

## El hardware es doctrina, no contexto
Host de hoy: Ryzen 5 5600GT con **iGPU Vega 7, sin dGPU**. La iGPU tiene el **93 % del FP32** de una PS4 y el **29 % de su ancho de banda** (déficit 3,4×): el techo lo pone la memoria, no los shaders. Verificación previa, gratis y más útil que una GPU: dual channel real y carve-out UMA en 2 GB, no 4.

- **PS3 y PS4 no son jugables acá.** RPCS3 pide GPU desde RX 5600 XT; shadPS4 es experimental y por título (~18 % "playable"), no una plataforma de biblioteca.
- **Nunca prometas PS4 sobre RDR2**: el issue #920 de shadPS4 está abierto (`status-menus`) y ninguna GPU arregla una instrucción no implementada. La respuesta honesta es la build **nativa de PC** — de los cuatro títulos que el intent nombra, tres la tienen; solo Bloodborne es PS4-exclusivo. La pregunta correcta es "¿cuál es la puerta más barata por título?", no "¿corre el emulador?".
- Veredicto por título y tier: `docs/research/games-hardware-viability.md`. GPU futura: `docs/research/gpu-16gb-pilot.md`.

## Procedimiento
1. **Corpus antes que reader.** Es la única pata con el orden invertido (`docs/guides/arr-stack-standards.md`, "Orden de slices"): RomM antes de biblioteca verificada da catálogo vacío con metadata rica, que es lo que el intent prohíbe.
2. Refrescar DATs y verificar por hash (CronJob, idempotente) → importar a `games/<platform>/` → RomM escanea su subárbol RO.
3. RecurringJob por grupo `games`, nunca selector class-wide; `media/games` Retain + snapshots, `/config` de RomM Retain + snapshots + S3 (`docs/conventions/longhorn-recurring-jobs.md`).
4. RomM es app web con OIDC y entra a la namespace `media` con PSS `enforce: privileged` (ADR-117): `securityContext` con `drop: [ALL]` explícito y sin capabilities — el nivel de PSS es un techo, no un grant.

## Referencias (por path, nunca re-copiadas)
- Lane, engines y adquisición: `docs/research/videogames-lane.md`
- Estándar L3c y topología: `docs/guides/arr-stack-standards.md` §L3c, `docs/guides/arr-stack-topology.md` §Pata videojuegos
- Presupuesto: `docs/research/videogames-storage-budget.md`
- Intent y compuerta de ROI: `docs/guides/arr-stack-intent.md`
- Planos P0–P4: `docs/conventions/metadata-enrichment.md`
- Familia: skills `arr-music`, `arr-movies-series`, `torrent-plane`, `storage`

## Referencias canónicas

Antes de ejecutar cualquier paso de este lane, leer la reference que corresponda (no re-investigar de cero):

- **Motores por plataforma y casos duros** (PS3/PS4/PS5, licencias): `docs/research/videogames-lane.md`
- **Techo del hardware actual** (Vega 7, qué corre y qué no): `docs/research/games-hardware-viability.md`
- **BIOS y preparación de medios** (quién pide BIOS, verificación por CLI, CHD/RVZ/CSO, `.m3u` multi-disco): `docs/research/emulator-bios-and-media-prep.md`
- **Stutter de shaders y tuning** (diagnóstico en 7 pasos): `docs/research/emulator-shader-pipeline-cache.md` + skill `.agents/skills/emulator-perf-tuning/SKILL.md`
- **Juegos de PC** (Proton/umu/Heroic/Bottles, límite DAT/RomM): `docs/research/linux-gaming-wine.md`
- **Input y mandos** (compatibilidad SDL2/XInput, Hall vs TMR): `docs/research/videogames-controllers.md`, `docs/research/joystick-sensors-hall-tmr.md`
- **Fuentes de datos con compuerta R7**: `docs/research/videogames-sources-index.md`
- **Runbook de GPU futura** (diferido, con trigger): `docs/research/gpu-post-operations.md`
