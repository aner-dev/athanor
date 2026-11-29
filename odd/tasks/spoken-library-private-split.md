# spoken-library-private-split — sacar P0/P1 sensible del repo público sin romper integración

Status: Active. Lane `refine/spoken-library-privacy` @ `~/workspaces/homelab.refine-spoken-library-privacy`, base `forgejo/main`.
Delivery: chained-pr (slice 1: feature doc; slice 2: split + overrides; slice 3: docs/tests). Test runner: `python3 -m unittest discover -s tests/scripts` + `mise run audiobookshelf:metadata-enrichment --check` offline.

## Specs

- **S1** — "no se si es buena idea tener esto en mi codigo publico de homelab/, es decir, data que pueda señalar que piraté algo": ningún `title.json` real, `cover.jpg` de thumbnail ajeno, URL/sha de yt-dlp ni description copiada del video queda en `config/spoken-library/titles/`. Check: `git grep` sobre ese dir no encuentra `youtube.com/watch` ni `AMA Audiolibros` fuera del fixture sintético. Alcance honesto: docs/skills/ODD/historia (`odd/tasks/abs-*.md`, `.agents/skills/spoken-library/`, guías) aún nombran canales, videoIds y shas — redactarlos es un follow-up, no este slice.
- **S2** — "podemos hacer un refactor entonces, para moverlo a un lugar fuera del homelab/ publico pero matnener toda la integration optima y funcioonal al maximo sin perder nada de funciionalidad? analiza deeply, lee todo el host": el split mantiene `--check/--dry-run/--apply`, bridge, ingest y tests funcionando vía override. Check: scripts aceptan root privado con fallback al fixture público; suite verde.
- **S3** — "sysadmin no es el mejor quizas? y combinado con pkm?": P0/P1 vive en `~/sysadmin/data/spoken-library/titles/` (privado, versionado), P3/P4 sigue en `/home/aner/pkm/001 - captura/spoken-library/` vía bridge. Check: docs usan puntero neutro `upstream:sysadmin/...`, nunca `~/sysadmin/...` absoluto.
- **S4** — "si, hacelo. Pero tambien hay algo de 'ROM migration', que básicamente fue la conclusión de que no vale la pena tener rom desplegado en kibernetis como pod ya que también me expone públicamente a que probablemente adquiero videojuegos de forma no legal y que no era una información conveniente para mostrar públicamente así que deberías incluirlo en este plan de refactor?": ROM no se duplica en este lane; se coordina con `odd/tasks/romm-retirement.md` (T2/T3 hechos, T1/T4/T5/T6 pendientes). Check: este diff no toca `apps/media/romm/`, `apps/media/games/`, contratos ni CNPs.

## Tasks

- T1 [x] S1-S4 — feature doc + worktree + base integrity. Route: inline. Commit: 6fb2ef45a.
- T2 [x] S1,S2,S3 — split datos a sysadmin + fixture + SPOKEN_LIBRARY_ROOT. Route: inline. Commit: a4822875e.
- T3 [x] S2,S3 — mise tasks, tests, baseline doc-links. Route: inline. Commit: a4822875e.
- T4 [x] S4 — coordinación ROM: verificado `odd/tasks/romm-retirement.md` (T2/T3 hechos); este lane no toca workloads. Route: inline. Commit: n/a.
- T5 [x] S1-S4 — validación: 553 tests (2 fallos pre-existentes ajenos: test_pc_launch_apply vs guía retirada ADR-139, archivos intactos en este lane); `--check` público+privado, `--apply` sintético rechazado, bridge 14/1, doc-links 0 spoken-library, base-integrity PASS. Route: inline. Commit: 3efc6d64.
- T6 [ ] S1-S4 — PR, fresh review, merge, `limpia`. Route: inline. Commit: TBD.

## Log

- L1 (user, verbatim): "explicame todo el sentido de ese dir. no se si es buena idea tener esto en mi codigo publico de homelab/, es decir, data que pueda señalar que piraté algo"
- L2 (user, verbatim): "podemos hacer un refactor entonces, para moverlo a un lugar fuera del homelab/ publico pero matnener toda la integration optima y funcioonal al maximo sin perder nada de funciionalidad? analiza deeply, lee todo el host"
- L3 (user, verbatim): "sysadmin no es el mejor quizas? y combinado con pkm?"
- L4 (user, verbatim): "si, hacelo. Pero tambien hay algo de 'ROM migration', que básicamente fue la conclusión de que no vale la pena tener rom desplegado en kibernetis como pod ya que también me expone públicamente a que probablemente adquiero videojuegos de forma no legal y que no era una información conveniente para mostrar públicamente así que deberías incluirlo en este plan de refactor?"
- L5 (decision): destino combinado `sysadmin (P0/P1) + pkm (P3/P4)`; homelab público conserva schema, scripts, tasks, docs y 1 fixture sintético (docs/skills/ODD aún con nombres históricos: follow-up). ROM se coordina con `odd/tasks/romm-retirement.md`, sin duplicar su T4.
- L6 (review fix, 2026-11-29): blind review x2 encontró 2 bloqueadores (fixture aplicable + 9 tests rotos), 2 críticos (S1 falso fuera de titles/, url-ingest+enrich roto en privado) y 5 warnings. Fixes: `--apply` rechaza el fixture fail-closed, tests discover/podcast autocontenidos, `local_path` fuera del repo, tests de `titles_root`/`_map_private_cover`/fallback, containment, punteros `upstream:sysadmin`, S1 reescrito a titles-only, assertion `source-copy` alineada al SSOT.
- L7 (verificación, 2026-11-29): suite completa 553 tests con 2 fallos pre-existentes de otro lane (test_pc_launch_apply, guía retirada por ADR-139; este diff no toca esos archivos). `--apply` público rechazado, privado resuelve cover.jpg+colección, base-integrity PASS, doc-links sin hallazgos spoken-library.
