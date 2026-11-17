# ODD: youtube-vendor — prompt único vendorea URLs a Jellyfin + PKM

Status: Active — slice `feat/youtube-vendor`, base `forgejo/main@58292cba3`. DECIDED 2026-11-17: writer `/data/media/youtube/` nuevo (no `media/tv/`), backend one-shot `ytdl-sub dl`.
Scope: skill agéntica repo-only + preset mínimo + fail-closed Jellyfin (L4 unstarted). Sin daemons nuevos, sin tocar checkout principal.

## Specs

- S1: `La idea es que el YT guión DLP sea una Genic Workflow con una Gentic Skill o incluso varias muy óptimas y completas, no diría largas, pero no cortas.`
- S2: `Para que yo simplemente busque una URL, ya sea en tu sync, en videous o YouTube, actually, el real youtube.`
- S3: `Vendoreame e integra estos tres vídeos de YouTube al pipeline de Shellyfin. Y simplemente le paso los tres links y hace todo toda la mecánica under the hur que estamos planeando para toda esta integración PKM y demás.`
- S4: `Porque no voy a ser YTDLP comandos show.`
- S5: `Tenés que asegurarte de crear todo ese harness bien optimizado.`
- S6: `Para que un simple prompt con una o más URLs. Sea integrado. Y tenga ya mi Shellfin en algunos minutos. Con la data y videos vendoreos listos para ver.`
- S7: `creo que es mejor poner YouTube directamente. Así que vendorear en data media YouTube.`
- S8: `Y ejecutar todas las operaciones necesarias para implementarlo de forma clean y no tener interferencias o errores con otros agentes activos o estándares del repo. Ejecutá de punto a punta.`
- S9 (restricción heredada): Jellyfin L4 unstarted — cero manifests en `apps/media/`; el paso scan debe ser fail-closed, nunca fingir éxito.

## Tasks

- T1 (S8): abrir lane `feat/youtube-vendor` con `wt switch --create feat/youtube-vendor --base forgejo/main`, sin tocar el checkout principal. Route: infra/worktree. Commit: n/a (plumbing).
- T2 (S8): este documento como commit #1 del branch. Route: inline. Commit: este commit.
- T3 (S1,S2,S3,S4,S5,S6,S7): autorear `.agents/skills/youtube-vendor/SKILL.md` (trigger/input/output/invariants/procedimiento, backend `ytdl-sub dl --preset`, naming+NFO Jellyfin, nota PKM inbox, fail-closed scan) + `references/ytdl-sub-preset.md` (preset mínimo + ejemplos `dl`/`view`). Route: inline. Commit: `6d5333455`.
- T4 (S5,S8,S9): validar gates repo (vocabulary, kustomize/build si aplica, base-integrity) y dejar scan PKM/Jellyfin como pendiente explícito post-L4. Route: inline. Commit: este commit (tracker-only).

## Evidencia de cierre

- Vocabulary: `bash scripts/check-vocabulary.sh` → clean, 0 NEW (207 unqualified-pipeline info-only).
- Base integrity: `bash scripts/check-base-integrity.sh --base forgejo/main --all` → PASS (ancestry + tree-drift, 0 behind).
- `check-odd-plan.sh` sobre este doc: FAIL de forma (pide `Branch`, `Date`, `Lane`, `- **S1**`), idéntico FAIL en `manga-comics-reader.md` ya mergeado → checker desalineado con la convención vigente de `odd/tasks/`, INFORMATIONAL.
- Sin manifests: no aplica kustomize/kubeconform/CNP preflight (cero cambios en `apps/`).
- Pendientes fuera del slice: registrar `media/youtube/` en topology + ADR-114; scan Jellyfin real al desplegar L4.

## Log

- L1: usuario 2026-11-17 `La idea es que el YT guión DLP sea una Genic Workflow con una Gentic Skill o incluso varias muy óptimas y completas, no diría largas, pero no cortas. Para que yo simplemente busque una URL, ya sea en tu sync, en videous o YouTube, actually, el real youtube. Y le pega a la gente en un prompt de Gentle Show. Vendoreame e integra estos tres vídeos de YouTube al pipeline de Shellyfin. Y simplemente le paso los tres links y hace todo toda la mecánica under the hur que estamos planeando para toda esta integración PKM y demás. Porque no voy a ser YTDLP comandos show. Tenés que asegurarte de crear todo ese harness bien optimizado. Para que un simple prompt con una o más URLs. Sea integrado. Y tenga ya mi Shellfin en algunos minutos. Con la data y videos vendoreos listos para ver.`
- L2: usuario 2026-11-17 `No tiene sentido poner data media TV. Además, quizá descargue algunos TV shows más clásicos de los años 80, 90, etc. Aunque sería algo raro, creo que es mejor poner YouTube directamente. Así que vendorear en data media YouTube. Y ejecutar todas las operaciones necesarias para implementarlo de forma clean y no tener interferencias o errores con otros agentes activos o estándares del repo. Ejecutá de punto a punta.` → DECIDED: writer `/data/media/youtube/` nuevo, ejecución end-to-end en lane propio `feat/youtube-vendor` desde `forgejo/main@58292cba3`.
