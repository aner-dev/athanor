# Feature: Navidrome música — superficie, portadas y featuras

Branch `feat/navidrome-music-surface`.
Status: Active. Date: 2026-11-24.
Lane: live.
Scope: config de superficie del servidor Navidrome (períodos, `.nsp`, portadas), convención de tags de clásica, config-as-code de clientes (Feishin primario, Supersonic fallback) y verificación por efecto.
Delivery: cambios de manifiesto con gates L1–L4 antes de live; sin secretos en Git; live verify con pod único writer.

## Specs

- **S1**: "2. T36: tags/períodos + .nsp en Navidrome como SSOT." — operador, 2026-11-24.
- **S2**: "3. T37: config-as-code de Feishin brown-coffee y fallback Supersonic." — operador, 2026-11-24.
- **S3**: "5. T39: un scrobble real → output listening → tema visible → entrada de diario." — operador, 2026-11-24.
- **S4**: "quise decir 'gruvbox material brown coffe theme' como una idea del approach del team nada más" — operador, 2026-11-24. Regla: el tema es idea de approach, no acceptance criterion; el gate es período y movimiento visibles.
- **S5**: "en la música clásica y obras de música clásica como obras contemporáneas donde ya hay portadas de discos, quiero tener todo con imágenes. Y no sé si deberíamos... O sea, esto se debería traducir en un config as code workflow to supersonic o sería mejor centralizarlo en Navidrome?" — operador, 2026-11-24. Decisión: las portadas se centralizan en Navidrome; el cliente no es dueño del arte.
- **S6**: "album = obra (una portada por obra)" — operador, 2026-11-24, elegido sobre "album = disco físico". Regla: en clásica el campo `album` lleva el título de la obra y `disc` lleva el volumen físico, de modo que `al-<albumId>` devuelva una sola portada por obra.
- **S7**: "features que quiero en el 'music player' de navidrome server: A: fuzzy finding de obras y vim-like integration / B: theme personalization / C: mejores features y featurability que un music player puede proveer en su más óptima implementación playlists organization etc etc y obviamente el metadata enrichment part del pkm tracking y demás detalles granulares." — operador, 2026-11-24.
- **S8**: "independientemente del orden, implementemos TODO" — operador, 2026-11-24. Regla: el orden lo decide el agente por desbloqueo (superficie → tags → portadas → clientes → featuras), pero ninguna spec S1–S7 queda fuera.
- **S9**: "Ya simplemente queda rellenar el PVC de Navitrom con Flack Files de música o no aún?" — operador, 2026-11-24. Respuesta registrada: no alcanza con llenar el PVC; la superficie (S1), la convención de tags (S6) y la verificación (S3) son prerrequisitos, no consecuencias.

## Tasks

- [ ] T1 [S1,S5] Config de superficie por env var `ND_*` + ConfigMap de smart playlists montado en `/playlists`, con `ND_PLAYLISTSPATH` y `ND_COVERARTPRIORITY` declarados. Route: worktree + live verify. Commit: pendiente.
- [ ] T2 [S6] Convención `album` = obra, `disc` = volumen físico, documentada para beets/Picard; aplicada a los FLACs existentes y reflejada en `media_file.album`. Route: worktree + live verify. Commit: pendiente.
- [ ] T3 [S5] Catálogo de `.nsp` filtrable por los campos que Navidrome expone (períodos por `genre`), verificado con `/rest/getPlaylists`. Route: worktree + live verify. Commit: pendiente.
- [ ] T4 [S2] Config-as-code de Feishin (tema file-backed, servidor, filtros) y fallback Supersonic sin secretos en template. Route: worktree. Commit: pendiente.
- [ ] T5 [S2] Corregir docs stale de cliente: `apps/media/navidrome/base/README.md`, `docs/guides/supersonic-desktop-config.md`, `docs/guides/music-player-intent.md`, `odd/tasks/navidrome.md`. Route: worktree. Commit: pendiente.
- [ ] T6 [S7] Veredicto documentado de fuzzy finding y vim-like: qué ofrece Navidrome UI, qué ofrece Feishin, por qué rmpc queda diferido. Route: worktree. Commit: pendiente.
- [ ] T7 [S7] Featuras B/C: organización de playlists y enrichment granular (works/movements, período, playcount) con su límite explícito. Route: worktree. Commit: pendiente.
- [ ] T8 [S3,S9] Verificación por efecto con pista tagueada: scan, `works`/`movements`, período visible, scrobble real y salida `listening`. Route: worktree + live verify. Commit: pendiente.

## Log

- L1 (pedido original, verbatim): "me equivoqué ese contexto era para otra sesión así que olvídate de eso y volvamos al anterior request de los dos ovd que se dio del phishing a primario
 1. T35: sync del design system y definir si Group Box Material Brown Coffee es starter nuevo.                  ▎
 2. T36: tags/períodos + .nsp en Navidrome como SSOT.
 3. T37: config-as-code de Feishin brown-coffee y fallback Supersonic.                                          ▎
 4. T38: Adapter A leyendo scrobbles + período Pansofia.                                                        ▎ ▾ AGENTS                             1 done
 5. T39: un scrobble real → output listening → tema visible → entrada de diario.

quise decir 'gruvbox material brown coffe theme' como una idea del approach del team nada más así que volvamos a todo lo de phasing nadie de lo mide más tenemos que empezar el odd de phasing deployment e incluso alguno otro en paralelo?"
- L2 (2026-11-24, evidencia de cliente): Feishin declara soporte para Navidrome, Jellyfin y OpenSubsonic; temas desktop JSON + CSS file-backed; editor de smart playlists de Navidrome confirmado; server setup sigue siendo UI/store persistido. Supersonic solo paleta/TOML. rmpc es cliente MPD y no aplica sin bridge, queda fuera de este ODD.
- L3 (2026-11-24, límite): Navidrome 0.64.2 expone `works`/`movements` por OpenSubsonic desde tags `WORK`, `MUSICBRAINZ_WORKID`, `MOVEMENTNAME`, `MOVEMENT`, `MOVEMENTTOTAL`. Tres FLACs de Musopen ya están tagueados. No se han declarado períodos ni `.nsp`; no hay cambio live ni commit en este turno.
- L4 (2026-11-24, pregunta de estado, verbatim): "Ok, cuál es el current state de este navitrom setup ya que es muy amplia la navidrome music arr stack integración? PKM integration, metadata enrichment, etc. Y encima también Tail Scale está muy avanzado, digo Headscale. Lo cual ya me permite acceder a mi Navitrom HTTPS server desde fuera de mi casa en un Wi-Fi ajeno. Through Pure IP LAN Connection. Ya simplemente queda rellenar el PVC de Navitrom con Flack Files de música o no aún?

2: rmpc (rusty music player) fue analizado? descartado? porque? esta documentado y/o en engram? 
3: Al final no vamos a usar SuperSonic como el cliente desktop, ¿cierto? O al final sí. Y Subtracks como el Mobile Integration, pero se necesita algo más para Mobile?

4: y los 'covers' o fotos de los albumes?"
- L5 (2026-11-24, hallazgo de estado real): el manifiesto en `forgejo/main` declara el contrato por env var `ND_*` y `ND_CONFIGFILE=/data/navidrome.toml` a propósito como default de imagen; ese archivo no existe en el PVC y las opciones viven en env vars, no en un `navidrome.toml`. En vivo: `media_file=3 album=1 artist=2 playlist=0 scrobbles=2`; `find /data /music -name '*.nsp'` vacío. Conclusión: el PR #889 mergeó docs y tests estáticos, pero la superficie (períodos, `.nsp`, portadas) nunca llegó al manifiesto. El CrashLoop previo se explica por montar dentro de `/music` (read-only): un mount nuevo en `/playlists` evita crear el punto de montaje bajo un filesystem de solo lectura.
- L6 (2026-11-24, decisión de alcance): el operador eligió `album = obra` (S6) y autorizó implementar todas las specs sin fijar el orden (S8). Esta lane absorbe las tareas abiertas de `odd/tasks/navidrome-surface-config.md` (T1–T4) y las extiende con portadas, tags a escala y featuras; el cierre PKM de Adapter A y diario sigue en `~/pkm/odd/tasks/music-surface-phasing.md`.
- L7 (2026-11-24, T1+T3 implementados en la lane): causa raíz verificada en vivo — `ND_CONFIGFILE=/etc/navidrome/navidrome.toml` coincide con el mount, el toml **sí** se lee, pero `PlaylistsPath = "playlists"` es relativo y resuelve a `/music/playlists`, que no existe y no puede crearse porque `/music` es un mount read-only del productor; el ConfigMap de `.nsp` existía y nunca se montaba, de ahí `playlist=0`. Cambio: mount del ConfigMap en `/playlists` de primer nivel (evita el `mkdirat EROFS` del mount anidado del incidente #889/#895), `PlaylistsPath = "/playlists"`, `CoverArtPriority` declarado, y las tres reglas `.nsp` filtran `genre` (campo de primera clase) en vez de la clave no probada `pansofiaperiod`. Evidencia: `test-navidrome-surface-config-static.sh` PASS (afirma el contrato nuevo), `kustomize build` 10 docs, `kubeconform` 4 válidos / 0 inválidos, `check-odd-plan` PASS, `check-base-integrity` PASS (2 adelante, 0 atrás tras rebase). Límite: sin verificación live porque el cluster es post-merge single-writer; T1/T3 quedan sin marcar hasta probarlo por efecto.
- L8 (2026-11-24, T5+T6+T7 implementados en la lane): T5 corrigió un dato **falso** que sobrevivía en los guides: `navidrome#279` ("Work/Movement import sigue abierto upstream") ya no aplica, porque 0.64.2 importa `work`/`musicbrainz_workid`/`movement*` en `media_file.tags` y los expone como `works`/`movements` — probado en vivo por el adapter, que devolvió `work_id=musicbrainz:work:1d51e560-…` y `movement_number=5` de `total=32`. T6+T7 quedaron como sección "Feature ceiling: fuzzy search, modal editing, theming (A/B/C)" en `docs/guides/music-player-intent.md`: qué es capacidad probada (temas Feishin file-backed JSON+CSS, Supersonic paleta-only, smart playlists portables vs playlists de UI solo en DB, `genre` como único período filtrable, works/movements importados) y qué es **ausencia declarada** (algoritmo de fuzzy ranking del servidor, modos vim en la UI de Navidrome, referencia de keybindings de Feishin no vendorizada) en vez de invento. `apps/media/navidrome/base/README.md` ganó la sección "Surface config" con la tabla de knobs, la prohibición del mount anidado y la convención `album` = obra. Evidencia: probe estático PASS; `check-doc-links` sin hallazgos nuevos atribuibles a estos archivos (el único NEW es `.agents/skills/headscale-operator/SKILL.md`, previo y ajeno). Límite: T5 no tocó `odd/tasks/navidrome.md` porque esa línea ya está marcada como stale-en-proceso en `docs/guides/navidrome-music-player-clients.md` "keep the stale line flagged, do not silently edit that task"; cambiar esa política es decisión aparte.
