# forgejo-server-17 — ODD feature document

Objective: subir el server Forgejo 15.0.5-rootless → 17.x y refinar el `gt` harness contra el server nuevo, en un ODD separado del Renovate (blast radius stateful distinto).

Problem: chart OCI ya en `17.1.5` (`apps/forgejo/base/repository-oci.yaml`) pero `image.tag` sigue en `15.0.5-rootless` (`apps/forgejo/base/helm-release.yaml:81`). Chart y server divergen; la matriz `gt-check-scopes` está medida contra server 15 y varias writes sin probar. Precedentes: #250 (postrender label, chart 17.3.2 mencionado vs ref 17.1.5 — drift a reconciliar), #254 (permissions muertos que Forgejo 17 advierte), T5 forgejo-17 cerrada con claims de permisos superseded.

Why: T1 del ODD `renovate-bot-integration` ("repo-restriction a verificar en server 15.0.5") se re-verifica contra el server nuevo; sin este ODD esa verificación quedaría huérfana. Además el harness `gt` (skills + `gt-forgejo.sh` + `gt-check-scopes.manifest`) debe re-medirse contra API v17.

Scope: `odd/tasks/forgejo-server-17.md`, bump `image.tag` + values del chart que 17.x exija, re-probe de la matriz de scopes, updates a `gt-core`/`gt-pr-workflow` donde la API haya cambiado, skill de ceremonia de tokens (ver T3). Nada en `main` directo; todo en `feat/forgejo-server-17` contra `forgejo/main`.

Non-goals (límite con el ODD paralelo): la referencia `forgejo-token-operations.md` la crea T8 de `renovate-bot-integration`; este ODD la consume, no la duplica. El PAT `renovate-bot` se mintea en el ODD Renovate, no acá.

Constraints:
- Stateful: PVC 50Gi `Retain` (`helm.sh/resource-policy: keep`), DB, strategy Recreate, downtime real — ventana de bajo tráfico, backup previo, rollback = revert + reconcile.
- Never print/read secret MATERIAL; `gt auth token` prohibido.
- forgejo/main como base; base integrity + ADR-lint antes de push.
- Un writer a la vez en el cluster; pre-merge solo `k3d-local-dev` para lo validable sin estado.

Authorized scope: este documento + espejo Engram `odd/forgejo-server-17/tasks`. Cada T cierra con work-unit commit en el feature branch, Conventional Commits.

Acceptance criteria:
- Server corre imagen 17.x con chart compatible; `doctor` verde; PRs y checks listables por `gt`.
- `gt-check-scopes.manifest` re-medido contra server 17 (writes probadas por operación real + fecha, o marcadas sin probar).
- Skills `gt-core`/`gt-pr-workflow` actualizados donde la API 17 cambió (p.ej. S3 `gitea/cli#53` si se resolvió); registry de skills refrescado.
- Skill de ceremonia de tokens creada según `skill-creator` (contrato runtime, no docs humanas).
- Re-verificación `repositories` restriction anotada para T1 de Renovate.

Checks: `scripts/gt-forgejo.sh doctor`, `mise run gt:check-scopes`, L2 render + L3 schema del pr-gate, `check-base-integrity.sh --base forgejo/main --all`, `check-adr.sh` si toca `docs/adr/`, smoke post-merge (login, push, PR, checks).

TDD: off (infra/GitOps). Ordinary functional checks + verify-by-effect en cada T.

Delivery strategy: ask-on-risks. Slices por T; T1 (server) va solo por ser alto riesgo.

Route declaration: coordinator planea (decisiones de producto y secuenciación son del parent); workers ejecutan. T0 es explore delegado con evidencia `file:line` antes de tocar el server.

## Tasks

- [ ] T0 — Explore acotado (delegado, read-only): diff values chart 15→17 (`helm show values` ambas versiones), changelog upstream con breaking changes, reconciliar drift 17.1.5 vs mención 17.3.2, matriz de scopes/endpoints a re-probar en 17, estado S3 `gitea/cli#53`. Evidencia `file:line`, sin writes. Route: delegated-direct (mapping trigger: 4+ áreas).
- [ ] T1 — Bump server 15.0.5 → 17.x: `image.tag` + values requeridos por schema 17.x, backup previo, ventana de bajo tráfico, smoke post-merge. Alto riesgo → commit aislado.
- [ ] T2 — Harness refine: re-probe matriz contra server 17, actualizar `gt-core`/`gt-pr-workflow`/`gt-forgejo.sh` donde cambie la API, refrescar registry de skills.
- [ ] T3 — Skill de ceremonia de tokens (nueva, `forgejo-token-ceremony` o extensión donde corresponda sin duplicar): Activation (mintear/rotar PAT de bot persistente), Hard Rules (humano mintea, agente plomero, nunca imprimir/persistir), Decision Gates (path (a) vs (b) por matriz de scopes), Execution Steps (coreografía ordenada 1–7 con gates: check-scopes → ceremonia humana → converge → ESO Ready → verify-by-effect → audit → anotar), Output Contract, References. Budget 180–450 tokens + `assets/` para plantillas + `references/` para rationale. Norma: `skill-creator` + `skill-style-guide.md`.

## Log

- L1 (2026-11-01, sesión renovate): el usuario pide ODD paralelo para "update de forgejo server 15 → 17 & refine gt-harness" si hay info suficiente, y que el coordinador decida si planear directo o producir un prompt para que un agente planee. Decisión del coordinador: planear directo (las decisiones de producto y secuenciación son del parent; delegar el planeamiento pierde contexto y suma un round-trip). Lo desconocido va a T0 delegado, no bloquea la creación del plan.
- L2: analogía "coreografía = SKILL.md" aceptada con matiz del estándar: SKILL.md es contrato runtime imperativo y conciso (cómo, ordenado, con gates); `docs/conventions/*.md` y ADRs son estándar declarativo (qué se permite). La excepción del PAT vive en lifecycle-doc/ADR; la coreografía ordenada vive en la skill. No duplicar entre ambas.

## Progress

- 2026-11-01: worktree `feat/forgejo-server-17` creado sobre `forgejo/main`. Doc creado; commit del plan pendiente en este mismo turno (autorizado por el usuario).

## Next step

Commitear este plan (commit #1) y ejecutar T0 delegado en el worktree nuevo. Avisar a T1 de `renovate-bot-integration` cuando el server cambie, para su re-verificación.
