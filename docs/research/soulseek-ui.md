# Soulseek UI — ¿es Nicotine+ lo mejor? (curado)

Status: research, 2026-11-13. Verdict: **Nicotine+ sí es la mejor UI desktop; slskd es la mejor UI server/web. No hay un "mejor que ambos" — son categorías distintas.**
Question: ¿es Nicotine+ el mejor UI Soulseek posible, o hay alternativas mejores?

## TL;DR

- **Desktop interactivo (Linux/Windows/macOS): Nicotine+ gana.** Es el cliente más mantenido, más rápido y más usable. El cliente oficial SoulseekQt funciona pero va detrás en features y estabilidad. Soulseek NS (2001) está muerto — no usar.
- **Servidor/headless/Docker/Web UI: slskd gana por lejos.** Nicotine+ no tiene web UI real (solo `--headless` mínimo + plugin HTTP de terceros). slskd es daemon + web + API + reverse-proxy friendly, pensado para self-host.
- **Android: Seeker.** Único relevante.
- **Todo lo demás (Museek+, SoulseeX, etc.): muerto o nicho.** No evaluar.
- **Fork a mirar: slskdN** (fork 2025 de slskd, foco discovery/fidelity). Inmaduro (104 stars), no adoptar todavía, solo trackear.
- Para este homelab (arr-stack, k8s, GitOps): la respuesta es **ambos** — Nicotine+ para curaduría manual, slskd para automatización/server. No son excluyentes.

## Tabla comparativa (red Soulseek, 2026)

| Cliente | Tipo | Plataformas | Estado 2026 | Mejor uso | Licencia | Repo |
| --- | --- | --- | --- | --- | --- | --- |
| **Nicotine+ 3.3.x** | GUI desktop (GTK, Python) | Linux, Windows, macOS, BSD | Activo (release 3.3.0 feb-2024, 3.3.5+, dev 3.3.x) | Uso diario desktop: buscar, chatear, compartir, wishlist, plugins | GPL-3.0+ | <https://github.com/nicotine-plus/nicotine-plus> |
| **SoulseekQt** | GUI oficial | Windows, macOS, Linux | Activo pero lento, cerrado | "Vanilla", si querés el cliente del dueño de la red | Propietario, gratis | <https://soulseek-qt.github.io/> |
| **Soulseek NS (2001)** | GUI oficial vieja | Windows | **Muerto (último update 2009), sin UTF-8, inseguro** | Ninguno — no usar | Propietario | — |
| **slskd** | Daemon + Web UI + API | Docker, Win/Linux/macOS | Muy activo | Servidor 24/7, Docker, exponer vía browser, API para *arr | MIT (ver repo) | <https://github.com/slskd/slskd> |
| **slskdN** | Fork de slskd | Docker | Nacido 2025-12, 104 stars, inmaduro | Solo trackear: promete mejor discovery/fidelity/community | AGPL-3.0 | <https://github.com/snapetech/slskdN> |
| **Seeker (Android)** | Móvil | Android | Activo, comunidad chica | Buscar/descargar desde el teléfono | OSS (ver repo) | <https://github.com/jackBonadies/SeekerAndroid> |
| **Museek+** | Daemon + Qt | Linux | **Discontinuado (el propio README manda a slskd/Nicotine+)** | Ninguno | — | <https://github.com/eLvErDe/museek-plus> |
| nicotineplus-proper (Docker) | Wrapper no oficial | Docker | Comunitario | Correr Nicotine+ en server con VNC/browser cuando necesitás la GUI sí o sí | — | <https://github.com/sirjmann92/nicotineplus-proper> |

Fuera de la red Soulseek (si la pregunta era "compartir música rara con comunidad"): Direct Connect (AirDC++), eMule/aMule, RetroShare. No son Soulseek, no entran al veredicto.

## Por qué Nicotine+ gana en desktop

- Consenso r/Soulseek 2025-2026: "superior client, better looking, better features, doesn't crash like vanilla QT", "faster at uploads, cleaner overall". Refs: <https://www.reddit.com/r/Soulseek/comments/1ibefnx/whats_the_point_of_nicotineplus/>, <https://www.reddit.com/r/Soulseek/comments/1nasj8w/what_is_the_best_client_to_use/>.
- 3.3.0 trajo lo que la gente pedía: filtros por tipo (audio/imagen/video/texto/archivo/ejecutable), filtro por duración de audio, búsqueda exacta con comillas, historial de chats privados, bit depth / sample rate en resultados, GTK4 por defecto. Ref: <https://github.com/nicotine-plus/nicotine-plus/releases/tag/3.3.0>, <https://www.reddit.com/r/Soulseek/comments/1ahg6ry/nicotine_330_released/>.
- Punto débil conocido: wishlist. Los resultados no se pueden descartar como en SoulseekQt; al reiniciar reaparecen. Issue abierto y discutido: <https://www.reddit.com/r/Soulseek/comments/1onhfnz/nicotine_soulseek_client_is_amazing_however_its/>. Si tu flujo es 90% wishlist, probá SoulseekQt en paralelo antes de casarte.
- Búsqueda con miles de resultados: filtros nuevos ayudan pero varios usuarios la siguen viendo floja vs Qt. Misma recomendación: si tu caso es "miles de files, filtrado fino", compará los dos una tarde.

## Por qué slskd gana en server (y Nicotine+ no compite ahí)

- slskd = daemon + web UI accesible desde cualquier browser + API + token + reverse-proxy friendly. Diseñado para exponerse a internet. Ref: <https://slskd.com/>, <https://github.com/slskd/slskd>.
- Consenso selfhost 2025: "¿Dockerized Nicotine or something?" → respuesta: slskd. Ref: <https://www.reddit.com/r/Soulseek/comments/1oobi04/convenient_way_to_run_soulseeknicotine_on_a_server/>.
- El propio maintainer de Nicotine+ lo dice: para headless con web UI y features cliente-agente, slskd es más adecuado; el `--headless` de Nicotine+ 3.3.0.dev5 es CLI básica (uploads/bans), sin search/download completos. Ref: <https://github.com/nicotine-plus/nicotine-plus/discussions/2312>, <https://github.com/nicotine-plus/nicotine-plus/discussions/2432>.
- Comparativa directa 2026-03: usuarios usan Nicotine+ por wishlist/plugins/GUI y slskd cuando necesitan copiar/pegar al browser o correr 24/7. Ref: <https://www.reddit.com/r/Soulseek/comments/1s4qhhg/slskd_vs_nicotine/>.
- Integración *arr: Lidarr/Sonarr/Radarr pueden usar **slskd o Nicotine+ (con plugin API separado)**. El plugin es `nicotineplus-plugins/api` (HTTP local sobre tu sesión Nicotine+, sin instalar otro cliente). Ref: <https://gitea.sickgaming.net/sickprodigy/nicotineplus-plugins/src/branch/main/api/README.md>. Hay gateway en staging (`arrrequests`, solo lookup, no descarga). Ref: commit `ab49f95425` en arr-scripts.
- slskdN: fork "feature-forward" de slskd (fidelity/discovery/community first-class). 104 stars, 3 issues, creado 2025-12. Veredicto: trackear, no desplegar. Ref: <https://github.com/snapetech/slskdN>.

## No usar / no evaluar

- **Soulseek NS:** el maintainer de Nicotine+ pide explícitamente no usarlo: sin mantenimiento desde 2009, sin UTF-8 (nombres con no-latinos se rompen), problemas de compatibilidad. Ref: <https://www.reddit.com/r/Soulseek/comments/zru4iu/please_dont_use_soulseek_ns_the_original_client/>.
- **Museek+:** README oficial dice "No longer maintained, use slskd / Nicotine+ / Seeker". Ref: <https://github.com/eLvErDe/museek-plus>.
- **SoulseeX (macOS) y clones viejos:** sin actividad relevante en 2025-2026; nicho muerto.

## Veredicto para este stack (homelab)

- **Curaduría manual / descubrimiento / chatear con coleccionistas: Nicotine+ en desktop.** Nada lo supera hoy como UI interactiva.
- **Descarga 24/7 / acceso remoto / automatización *arr: slskd en cluster** (Deployment + Service + Ingress/HTTPRoute + Secret vía ESO + CNP + egress por VPN/Gluetun como qBit — el DHT/torrente toca swarms públicos). Stock UI primero; slskdN solo si el pilot pide discovery.
- **Híbrido pragmático:** ambos conviven (uno para manos, otro para máquina). El wrapper `nicotineplus-proper` solo si necesitás la GUI de Nicotine+ en server (VNC/browser) — segundo orden, no primer despliegue.
- **Móvil:** Seeker si el operador lo pide; no es parte del lane server.

## Gaps (no verificado en este pass)

- Versión exacta latest de Nicotine+ al 2026-11 (3.3.x serie vista: 3.3.0–3.3.5 + dev; no se fijó `releases/latest`).
- Filtros de búsqueda Qt vs Nicotine+ lado a lado con mismo query (solo reporte de usuarios).
- slskd auth/API shape contra ESO + CNP del repo (requiere explore de manifests, no hecho acá).
- SoulseeX y clientes macOS chicos no relevados a fondo (se asume muertos por falta de señal 2025-2026).

## Sources

- <https://nicotine-plus.org/> · <https://github.com/nicotine-plus/nicotine-plus> · <https://github.com/nicotine-plus/nicotine-plus/releases/tag/3.3.0> · <https://github.com/nicotine-plus/nicotine-plus/releases/tag/3.3.5> · <https://github.com/nicotine-plus/nicotine-plus/discussions/2312> · <https://github.com/nicotine-plus/nicotine-plus/discussions/2432> · <https://github.com/nicotine-plus/nicotine-plus/issues/2840>
- <https://slskd.com/> · <https://github.com/slskd/slskd> · <https://github.com/snapetech/slskdN>
- <https://soulseek-qt.github.io/> · <https://github.com/jackBonadies/SeekerAndroid> · <https://github.com/eLvErDe/museek-plus> · <https://github.com/sirjmann92/nicotineplus-proper>
- <https://www.reddit.com/r/Soulseek/comments/1ibefnx/whats_the_point_of_nicotineplus/> · <https://www.reddit.com/r/Soulseek/comments/1nasj8w/what_is_the_best_client_to_use/> · <https://www.reddit.com/r/Soulseek/comments/1oobi04/convenient_way_to_run_soulseeknicotine_on_a_server/> · <https://www.reddit.com/r/Soulseek/comments/1s4qhhg/slskd_vs_nicotine/> · <https://www.reddit.com/r/Soulseek/comments/1onhfnz/nicotine_soulseek_client_is_amazing_however_its/> · <https://www.reddit.com/r/Soulseek/comments/zru4iu/please_dont_use_soulseek_ns_the_original_client/> · <https://www.reddit.com/r/Soulseek/comments/1ahg6ry/nicotine_330_released/>
- <https://murad.gg/research/clientes-soulseek-e-alternativas-ativas-2026> · <https://linux-alternative.com/nicotine-linux-alternative-to-soulseek-on-windows> · <https://hysenlabs.com/projects/nicotine-plus-nicotine-plus> · <https://www.youtube.com/watch?v=UWKuhpOvLuM>
- <https://gitea.sickgaming.net/sickprodigy/nicotineplus-plugins/src/branch/main/api/README.md> · <https://gitea.sickgaming.net/sickprodigy/nicotineplus-plugins/src/branch/main/arrrequests>
