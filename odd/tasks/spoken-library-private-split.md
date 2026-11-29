# spoken-library-private-split — sacar P0/P1 sensible del repo público sin romper integración

Status: Active. Lane `refine/spoken-library-privacy` @ `~/workspaces/homelab.refine-spoken-library-privacy`, base `forgejo/main`.
Delivery: chained-pr (slice 1: feature doc; slice 2: split + overrides; slice 3: docs/tests). Test runner: `python3 -m unittest discover -s tests/scripts` + `mise run audiobookshelf:metadata-enrichment --check` offline.

## Specs

- **S1** — "no se si es buena idea tener esto en mi codigo publico de homelab/, es decir, data que pueda señalar que piraté algo": ningún `title.json` real, `cover.jpg` de thumbnail ajeno, URL/sha de yt-dlp ni description copiada del video queda en el árbol público. Check: `git grep` no encuentra `youtube.com/watch` ni `AMA Audiolibros` fuera del fixture sintético.
- **S2** — "podemos hacer un refactor entonces, para moverlo a un lugar fuera del homelab/ publico pero matnener toda la integration optima y funcioonal al maximo sin perder nada de funciionalidad? analiza deeply, lee todo el host": el split mantiene `--check/--dry-run/--apply`, bridge, ingest y tests funcionando vía override. Check: scripts aceptan root privado con fallback al fixture público; suite verde.
- **S3** — "sysadmin no es el mejor quizas? y combinado con pkm?": P0/P1 vive en `~/sysadmin/data/spoken-library/titles/` (privado, versionado), P3/P4 sigue en `/home/aner/pkm/001 - captura/spoken-library/` vía bridge. Check: docs usan puntero neutro `upstream:sysadmin/...`, nunca `~/sysadmin/...` absoluto.
- **S4** — "si, hacelo. Pero tambien hay algo de 'ROM migration', que básicamente fue la conclusión de que no vale la pena tener rom desplegado en kibernetis como pod ya que también me expone públicamente a que probablemente adquiero videojuegos de forma no legal y que no era una información conveniente para mostrar públicamente así que deberías incluirlo en este plan de refactor?": ROM no se duplica en este lane; se coordina con `odd/tasks/romm-retirement.md` (T2/T3 hechos, T1/T4/T5/T6 pendientes). Check: este diff no toca `apps/media/romm/`, `apps/media/games/`, contratos ni CNPs.

## Tasks

- T1 [ ] S1-S4 — feature doc + worktree + base integrity. Route: inline. Commit: TBD.
- T2 [ ] S1,S2,S3 — split datos: mover 14 titles reales a sysadmin, dejar 1 fixture sintético, `SPOKEN_LIBRARY_ROOT` en enrich/discover/bridge/ingest + `resolve_cover` fuera del repo. Route: worker. Commit: TBD.
- T3 [ ] S2,S3 — mise tasks, tests (fixture + tmp_path override), docs y baseline doc-links. Route: worker. Commit: TBD.
- T4 [ ] S4 — coordinación ROM: verificar estado de `romm-retirement`, no tocar workloads en este lane. Route: inline. Commit: n/a.
- T5 [ ] S1-S4 — validación: unittest + `--check/--dry-run` offline + `check-base-integrity.sh --base forgejo/main --all`. Route: inline. Commit: n/a.
- T6 [ ] S1-S4 — PR, fresh review, merge, `limpia`. Route: inline. Commit: TBD.

## Log

- L1 (user, verbatim): "explicame todo el sentido de ese dir. no se si es buena idea tener esto en mi codigo publico de homelab/, es decir, data que pueda señalar que piraté algo"
- L2 (user, verbatim): "podemos hacer un refactor entonces, para moverlo a un lugar fuera del homelab/ publico pero matnener toda la integration optima y funcioonal al maximo sin perder nada de funciionalidad? analiza deeply, lee todo el host"
- L3 (user, verbatim): "sysadmin no es el mejor quizas? y combinado con pkm?"
- L4 (user, verbatim): "si, hacelo. Pero tambien hay algo de 'ROM migration', que básicamente fue la conclusión de que no vale la pena tener rom desplegado en kibernetis como pod ya que también me expone públicamente a que probablemente adquiero videojuegos de forma no legal y que no era una información conveniente para mostrar públicamente así que deberías incluirlo en este plan de refactor?"
- L5 (decision): destino combinado `sysadmin (P0/P1) + pkm (P3/P4)`; homelab público conserva schema, scripts, tasks, docs redactadas y 1 fixture sintético. ROM se coordina con `odd/tasks/romm-retirement.md`, sin duplicar su T4.
