# Refine mise tasks (dedicated track)

**Route:** gentle-orchestrator in a dedicated worktree (branch `refine/mise-tasks`, base = current `main` HEAD at launch). Parallel-safe with the `mise-runner-seed-hygiene` track: owns ONLY `mise/tasks/cluster/{check-cilium-deps,schemas-sync,rotate-unseal}` + verification. Zero overlap — `bao-seed-all` belongs to the seed track.
**Authorized by:** user 2026-10-10 ("si" — create track for the refine/mise-tasks worktree).

## Objective
Pulir `mise/tasks/cluster/` sin cambiar comportamiento: 3 refactors chicos + 1 verificación, con prueba de no-regresión por task.

## Problem
- `check-cilium-deps:1-3`: TODO autodeclarado y shebang en línea 3 (después de comentarios) que nunca toma efecto en ejecución directa.
- `schemas-sync:7-8`: output `.yamlls.json` relativo al CWD y dependencia absoluta de `$HOME/.config/nvim/...`; sus hermanos (`scaffold-kustomize:8`, `setup-kubeconfig-env:8`) anclan a `MISE_CONFIG_ROOT`.
- `rotate-unseal:31`: ruta de salida `infrastructure/configs/security/openbao/...` que no existe en el layout del repo — stale o dir faltante, sin confirmar.
- Precedente: memoria #58 (higiene anterior en 3 commits) + headers ya pineados en el resto.

## Why
Directorio chico (7 archivos, 424 líneas) pero con bugs reales y una inconsistencia de anclaje; pulirlo ahora evita que el worktree de seed herede fricción de tooling.

## Scope
- `mise/tasks/cluster/check-cilium-deps` (rewrite: shebang primero, fuera TODOs, mismo comportamiento)
- `mise/tasks/cluster/schemas-sync` (anclar output a `MISE_CONFIG_ROOT`, override por env para la ruta de nvim)
- `mise/tasks/cluster/rotate-unseal` (solo verificar ruta; fix únicamente si la evidencia lo confirma)
- Explícitamente FUERA: `bao-seed-all` (vive en `odd/tasks/mise-runner-seed-hygiene.md`, otro worktree lo ejecuta — tocarlo acá es colisión), cualquier task que maneje tokens (handoff solo-humano), nuevos tasks.

## Constraints
- Sin cambios de comportamiento: mismos efectos observables, solo higiene.
- Prohibido `wt switch/merge/remove` y `git worktree`: el humano provee el worktree.
- Cero valores de secretos en chat, archivos, commits y memoria.

## Delegation mandate
Coordinador sintetiza, scouts exploran. Coordinador escribe CERO ediciones antes de que los scouts devuelvan evidencia file:line (shebang, anclaje CWD vs MISE_CONFIG_ROOT, existencia real de la ruta de rotate-unseal). Scouts devuelven evidencia solamente. Sin subagentes, ejecutar inline en orden y registrar el fallback.

## Actionable Checklist
- [x] R1 reescribir `check-cilium-deps` (shebang línea 1, fuera TODOs, idéntico comportamiento)
- [x] R2 anclar `schemas-sync` a `MISE_CONFIG_ROOT` + override por env de la ruta nvim
- [x] R3 verificar ruta de salida de `rotate-unseal` (existe o stale; fix solo con evidencia)
- [x] R4 pasada de verificación: `bash -n` en todo lo tocado + dry-run de cada task + `git diff` solo higiene

## Authorized Scope
Usuario autorizó este track dedicado para el worktree `refine/mise-tasks` (base `main` salvo que se indique stacking). Sin expansiones a seeds, secrets ni rediseño OpenBao.

## Acceptance Criteria
- R1-R3 con evidencia file:line y prueba de equivalencia de comportamiento.
- `bash -n` verde en todo lo tocado; dry-runs sin WARN nuevos.
- Diff solo higiene; `mise.toml` intacto salvo que un header lo exija (justificado).

## Applicable Checks
- `bash -n <task>` por archivo tocado.
- `mise run --dry-run` o ejecución real donde sea seguro (login excluded si toca red).
- `git status`/`diff` acotado a `mise/tasks/cluster/`.

## Progress
- R1 (32cc126): `bash -n` OK; old-HEAD vs new ejecución directa → salida idéntica, exit 1 en ambos (este container no tiene montes bpf/cgroup; `findmnt -q` tampoco existe aquí — quirk ambiental, no regresión). Diff: solo líneas 1-4 (shebang→línea 1, fuera TODOs).
- R2 (2aff413): `bash -n` OK; old vs new desde repo root → salida idéntica, exit 1 en ambos (nvim `-l` no resuelve `config.schemas` en este env — pre-existente, idéntico). Override verificado (`SCHEMA_MODULE_PATH=/tmp/nope-...` → error la nombra). Anclaje verificado desde CWD=/tmp → `OUTPUT_FILE=$MISE_CONFIG_ROOT/.yamlls.json` absoluto. `.yamlls.json` intacto (mismo sha256).
- R3 (verify-only, sin commit de fuente): `rotate-unseal:31` apunta a `infrastructure/configs/security/openbao/base/security/secret-unseal-key.yaml`; `infrastructure/configs/security/` NO existe (solo networking, observability, storage). Árbol real: `infrastructure/controllers/core/security/openbao/{base,production}` (ref. `core/kustomization.yaml:7`), sin subdir `security/` ni `secret-unseal-key.yaml` existente, sin referencia en kustomizations. Sin evidencia del reemplazo correcto → NO se adivina ruta (sería cambio de comportamiento). Follow-up: humano decide ruta destino. Ejecución excluida (maneja keys + placeholder FLUX_KEY → handoff solo-humano).
- R4 (pasada final, ver abajo).
- R4 (esta pasada): `bash -n` verde en los 3 (incl. `rotate-unseal` intacto); `git diff main...HEAD --name-only` = solo `check-cilium-deps`, `schemas-sync`, track; `bao-seed-all` 0 líneas; `mise.toml` intacto. Checks no disponibles: `mise tasks ls` (trust global fuera de scope) → sustituido por ejecución directa; dry-run n/a (file-tasks sin runner determinista) → sustituido por runs reales acotados R1/R2.
