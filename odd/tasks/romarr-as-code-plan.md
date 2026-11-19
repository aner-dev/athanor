# ROMarr as-code + Magnet/Torrenting Data Sources + authorized selector — plan

Status: Planned, **full scope restored**. Lane: `docs/romarr-as-code-plan` (created from `forgejo/main@c2034293`; current main at rewrite time `74cfea20`). Delivery: `ask-on-risk`. Runner for future implementation lanes: `python3 -m unittest discover -s tests/scripts -v` + `scripts/check-doc-links.sh`. This branch carries ONLY the plan; implementation lanes open separately from `forgejo/main` in a fresh session.

## Specs

- **S1** — Usuario (verbatim): «Planear ese ODD como un Work Tree separado Y comité al ODD así compacto El contexto de esta sesión y recién ahí ejecutamos en la próxima request No quiero que ejecutes ahora con casi 50% de la ventana de contexto Entonces con todos esos lanes Ya tendríamos a un clic o una selección de Resident Evil 1 por ejemplo Las Data Sources de Magnet o Torrenting Sources? Quiero llegar a ese ideal point»
- **S2** — Usuario (verbatim): «¿Qué dice la documentación? ¿Cómo lo hago? Planear esa integración.»
- **S3** — Usuario (verbatim, corrección de alcance): «La ventana de contexto que ya hice yo ahora. Si compactaste y redujiste el scope del ODD, reescribilo, ya que no quiero que hagas eso. Y avísame cuando está el ODD listo y todo el contexto salvado y en one save para empezar una sesión fresca porque quiero eso, no quiero ejecutar más en esta sesión, ya que cambié el channel profile.»
- **S4** — **Alcance completo, sin reducción**: el ODD incluye explícitamente una lane de research e integración funcional de **Data Sources de Magnet/Torrenting** en ROMarr: indexers (Prowlarr/Torznab/Newznab/RSS torrent), download clients (qBittorrent/Transmission/Deluge/etc.), ROM Hub plugins y storefront connectors. El selector por título debe poder representar esa clase de fuente. Lo que NO hace el agente es elegir o recomendar un tracker concreto para bajar Resident Evil 1 comercial: eso queda gobernado por la política de fuentes que decide el operador.
- **S5** — La restricción de S4 es una **propiedad del sistema**, no una poda del ODD: el mecanismo genérico se implementa y documenta; la habilitación de una fuente concreta es una decisión del operador registrada en política. Un magnet no se auto-admite por existir en ROMarr.
- **S6** — Documentación oficial (`docs/PLUGINS.md`, `docs/GETTING-STARTED.md`, README de ROMarr): ROM Hub es plugin host; instalar ROMarr e instalar un plugin son pasos separados; un plugin agrega source o capability; metadata-only no es game search; los resultados entran por download client → import → verificación DAT; código de terceros corre con los permisos del proceso (seccomp en Linux; `ROMARR_ALLOW_UNSANDBOXED_PLUGINS=1` corre sin confinamiento y queda prohibido en producción); credenciales de plugins viven en ROM Hub; un login no abre archivos restringidos por sus dueños; cada upstream puede cambiar, caer o restringir archivos individuales.
- **S7** — API medida en sandbox: `/api/health` público con `library_path:"/roms"`; `/api/roms` paginado; `/api/queue`; `/api/search` exige URL http(s); `/api/manual-import`, `/api/plugins`, `/api/settings`, `/api/sources`, `/api/system/status` → 404; sin `openapi.json`. Manual Import es flujo de UI (`/downloads` → scan → revisar plataforma y DAT → import → History/destino), no endpoint medido. `ROMARR_API_KEY` habilita la API con header `X-Api-Key`; `ROMARR_PASSWORD` no.
- **S8** — Fronteras arquitecturales inmutables: ADR-129 (un solo writer de `media/games`), RomM como frontend de biblioteca, DAT/checksum como identidad, procedencia registrada (PR #697: ya no se exige pero sí se registra), firmware/keys fuera del corpus, secretos por OpenBao/ExternalSecret nunca en git.
- **S9** — Ideal point: selector por título —con RE1 como fixture— donde aparecen las clases de fuente, incluida **Magnet/Torrenting**, y el operador elige cuál queda habilitada. El pipeline produce bytes verificados en `verified/`; el consumer es DuckStation para `own_media` o Proton para `purchase`. La salida observable del ideal point es la selección, no la existencia de un tracker.

## Tasks (para ejecutar en lanes futuras, NO en esta sesión)

- **T0** — S4, S5, S6 · lane `docs/romarr-torrent-sources-research` · research funcional de Magnet/Torrenting Data Sources en ROMarr: taxonomía indexers/download clients/plugins/storefronts, flujo oficial de alta, modelo de credenciales, qué significa "source" en ROMarr y qué no, sección RE1 explicando por qué un magnet público no se auto-admite · commit pendiente.
- **T1** — S7 · lane docs · completar `docs/research/romarr-evaluation.md` con resultados medidos del sandbox (boot offline, cero writes, API surface, Manual Import UI-only) · commit pendiente.
- **T2** — S6, S8 · lane `feat/romarr-as-code` · perfil declarativo + applier idempotente sobre `/config/romarr.json`, backup, `--check`, readback, secretos fuera de git, staging `/downloads/rom-hub` · commit pendiente.
- **T3** — S7, S8 · lane `feat/sdrl-romarr-bridge` · adaptador de staging: archivos admitidos por ROMarr entran a `sdrl_dats.py` + `Engine.promote`; sin cambio de writer de `media/games` · commit pendiente.
- **T4** — S4, S5, S6 · lane docs/policy · catálogo de fuentes permitidas con clase (`own_media`, `purchase`, `author_license`, `public_domain`, `magnet`, `torrent`, `usenet`, plugin-id), `repo@ref` o endpoint, capability y motivo; seccomp obligatorio; FlareSolverr como decisión separada; la política, no el agente, habilita cada fuente · commit pendiente.
- **T5** — S4, S9 · lane `feat/bytes-source-selector` · selector/CLI por título con RE1 como fixture; Must incluir la clase Magnet/Torrenting en el modelo de datos; las opciones habilitadas salen de T4; ningún tracker queda precargado por el agente · commit pendiente.
- **T6** — S1-S9 · parent · PRs separados, review fresca, CI, post-merge y cierre del ideal point · commit pendiente.

## Decisiones de lane

1. Este branch (`docs/romarr-as-code-plan`) es **sólo el plan**; se reescribe y se deja como handoff. No se ejecuta T0-T6 en esta sesión.
2. Cada T se abre en su propio worktree desde `forgejo/main` en la sesión fresca.
3. **No hay reducción de scope**: la research y el modelo de integración de Magnet/Torrenting Sources son parte del ODD (T0, T4, T5). La decisión de qué fuente concreta se habilita para un título es del operador, no del agente.
4. El ideal point se mide por efecto: el usuario elige título (RE1) y ve clases de fuente, incluida Magnet/Torrenting; la política decide cuáles están activas; el pipeline verifica DAT y publica en `verified/`; el consumer abre el juego. Para RE1 comercial, las fuentes habilitadas por defecto siguen siendo `own_media` y `purchase` salvo decisión explícita del operador.
5. Este documento es el único SSOT del plan. El espejo Engram y el resumen de sesión se actualizan a este mismo contenido antes de cerrar.

## Log

**L1** — 2026-11-19, usuario (verbatim): «Planear ese ODD como un Work Tree separado Y comité al ODD así compacto El contexto de esta sesión y recién ahí ejecutamos en la próxima request No quiero que ejecutes ahora con casi 50% de la ventana de contexto Entonces con todos esos lanes Ya tendríamos a un clic o una selección de Resident Evil 1 por ejemplo Las Data Sources de Magnet o Torrenting Sources? Quiero llegar a ese ideal point»

**L2** — Lane abierta `wt switch --create --base forgejo/main --no-cd docs/romarr-as-code-plan`; base `c2034293`; marker `📋 ODD ROMarr plan`. Sin ejecución de T en esa request, por decisión explícita del operador.

**L3** — Contexto previo compactado: series mergeadas (#678,#680,#682,#684,#685,#689,#697,#701,#703) con 223 tests post-merge; host con OpenBIOS VERIFIED + config as-code aplicada + smoke 3/3; ROMarr evaluado en sandbox (boot offline limpio, cero writes ajenos, API smaller, Manual Import UI-only); gap OpenBao resultó falso diagnóstico (el token de `bao:auth` es el hijo por diseño); RomM queda como frontend.

**L4** — El primer borrador redujo el alcance al excluir Magnet/Torrenting Sources del selector. El operador lo rechazó (verbatim en S3). **Se reescribe el ODD restaurando ese alcance**: T0 de research, T4 de política con clases `magnet`/`torrent`, y T5 con la clase en el modelo del selector. La restricción restante es operativa y propiedad del sistema, no una poda del ODD.

**L5** — Segunda corrección del operador: «no quiero ejecutar más en esta sesión, ya que cambié el channel profile». Se deja todo listo para sesión fresca: ODD reescrito, commit único del plan enmendado, espejo Engram y resumen de sesión sincronizados. Ninguna lane T0-T6 se ejecuta aquí.

**L6** — Próxima request (sesión fresca): leer este documento + el espejo Engram `odd/romarr-as-code-plan/tasks` + el resumen canónico de sesión; ejecutar T0 y T1 primero, luego T2/T3/T4/T5 desde `forgejo/main`. No re-leer esta sesión completa.

**L7** — 2026-11-19, ejecución de T0 y T1 (entrada `#1939`): lanes `docs/romarr-torrent-sources-research` (base `ee4e4d2f`, head `d45c13edf`, tracker `odd/tasks/romarr-torrent-sources-research.md`) y `docs/romarr-sandbox-eval` (base `ee4e4d2f`, head `cc04e7b68`, tracker `odd/tasks/romarr-sandbox-eval.md`). T0 entrega `docs/research/romarr-torrent-sources.md` + INDEX (S4-S6); T1 rellena `docs/research/romarr-evaluation.md` + INDEX/README/acquisition-sdrl (S7), con la retractación del import por API y la salvedad `/api/v1/` pendiente de medir. Ambos con 3 commits GPG-signed, 223 tests OK, `check-doc-links` sin findings en archivos tocados (6 preexistentes) y `check-base-integrity --all` PASS; main avanzó a `8a79249c4` sin solapamiento. PRs/review/merge siguen en T6.
