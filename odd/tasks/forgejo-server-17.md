# forgejo-server-17 — ODD feature document

Objective: subir el server Forgejo 15.0.5-rootless → 17.x y refinar el `gt` harness contra el server nuevo, en un ODD separado del Renovate (blast radius stateful distinto).

Problem (RECONCILIADO T0 2026-11-01): el premise original (chart 17.1.5 + image 15.0.5-rootless) está stale. Vivo: chart `17.3.2` (`repository-oci.yaml:10`) + `image.tag "17.0.1-rootless"` (`helm-release.yaml:81`) — bump hecho por `forgejo-17-upgrade.md:88-90` el 2026-10-31, live `17.0.1+gitea-1.22.0` (`doctor`). No hay segundo bump; queda verificar + auditar breaking + re-probar harness. La matriz `gt-check-scopes` sigue medida contra server 15 y varias writes sin probar. Precedentes: #250 (postrender label, reconciliado en 17.3.2), #254 (permissions removidos en b9b4d1cc; Forgejo 16/17 solo warnea), T5 forgejo-17 cerrada con claims de permisos superseded.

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

- [x] T0 — Explore acotado (delegado, read-only): COMPLETO 2026-11-01, 3 scouts. Hallazgo clave: bump ya hecho en `forgejo-17-upgrade.md` (chart 17.3.2 + image 17.0.1-rootless vivo); doc original stale. Breaking 15→17: REVERSE_PROXY_TRUSTED_PROXIES, mirror SSRF, EXIF, hooks centralizados, permissions warn, /-links, durations estrictas, webhook action-run→workflow-run, JWT unificado. S3 `gitea/cli#53` UNVERIFIED (auth wall + Exa 429). Route: delegated-direct (mapping trigger: 4+ áreas).
- [x] T1 — RE-SCOPED (bump ya hecho, VERIFICADO 2026-11-01 `d6634fc1`): server 17 vivo (`doctor` verde `17.0.1+gitea-1.22.0`), drift reconciliado (17.3.2/17.0.1-rootless), breaking auditados (REVERSE_PROXY ✅, JWT ✅, durations ✅, permissions ✅ #254) contra `helm-release.yaml`, smoke post-merge pendiente.
- [x] T2 — Harness refine (COMPLETO 2026-11-01 `bf1e1356`): matriz re-medida vs 17 (reads OK, writes sin probar), S3 REPRODUCE en 17 + fallback `gt api` documentado, `gt-core`/`gt-forgejo.sh`/manifest actualizados; `gt-pr-workflow` sin cambio.
- [x] T3 — Skill de ceremonia de tokens (COMPLETO 2026-11-01: `.agents/skills/forgejo-token-ceremony/` nueva — SKILL.md ~380 tokens + `assets/mint-request.md` + `references/rationale.md`; `skill-style-guide.md` ausente en repo, seguida solo norma `skill-creator`; registry refresh pendiente del parent): Activation (mintear/rotar PAT de bot persistente), Hard Rules (humano mintea, agente plomero, nunca imprimir/persistir), Decision Gates (path (a) vs (b) por matriz de scopes), Execution Steps (coreografía ordenada 1–7 con gates: check-scopes → ceremonia humana → converge → ESO Ready → verify-by-effect → audit → anotar), Output Contract, References. Budget 180–450 tokens + `assets/` para plantillas + `references/` para rationale. Norma: `skill-creator` + `skill-style-guide.md`.

## Log

- L1 (2026-11-01, sesión renovate): el usuario pide ODD paralelo para "update de forgejo server 15 → 17 & refine gt-harness" si hay info suficiente, y que el coordinador decida si planear directo o producir un prompt para que un agente planee. Decisión del coordinador: planear directo (las decisiones de producto y secuenciación son del parent; delegar el planeamiento pierde contexto y suma un round-trip). Lo desconocido va a T0 delegado, no bloquea la creación del plan.
- L2: analogía "coreografía = SKILL.md" aceptada con matiz del estándar: SKILL.md es contrato runtime imperativo y conciso (cómo, ordenado, con gates); `docs/conventions/*.md` y ADRs son estándar declarativo (qué se permite). La excepción del PAT vive en lifecycle-doc/ADR; la coreografía ordenada vive en la skill. No duplicar entre ambas.
- L3 (2026-11-01, T0 cierre): scouts A/B/C devuelven evidencia `file:line`. A confirma vivo `repository-oci.yaml:10 tag 17.3.2` + `helm-release.yaml:81 tag 17.0.1-rootless` — el premise 15.0.5 del doc está stale; el bump lo hizo `forgejo-17-upgrade.md:88-90` el 2026-10-31 (k3d probe `/api/v1/version: 17.0.1+gitea-1.22.0`). B aporta 10 breaking (ver síntesis en Progress). C mapea harness + matriz scopes vs 15 + S3 UNVERIFIED. Decisión parent: T1 pasa de "bump" a "verificar + reconciliar"; sin segundo bump.

## Progress

- 2026-11-01: worktree `feat/forgejo-server-17` creado sobre `forgejo/main`. Doc creado; commit #1 `ae6d51ef`.
- 2026-11-01 T0 cierre: A=`repository-oci.yaml:10` 17.3.2 + `helm-release.yaml:81` 17.0.1-rootless; B=10 breaking 15→17 (REVERSE_PROXY_TRUSTED_PROXIES #12782, mirror SSRF #13129, EXIF #13105, hooks #10397/#12335, permissions warn #13164, /-links #12939, durations #10273, webhook action-run→workflow-run #14351/#14356, JWT unificado #11194/#12307, DB auto-migrate + `flush-queues`/`doctor check --all`); C=harness `gt-forgejo.sh:1-14/75-122`, `gt-check-scopes.manifest:11-14`, skills `gt-core:18-32`/`gt-pr-workflow:20-31`, S3 UNVERIFIED. T1 re-scoped a verificación.
- 2026-11-01 T2 probe (read-only, live 17.0.1+gitea-1.22.0, `doctor` verde): S3 REPRODUCE en 17 (`gt run list`, `gt workflow list` → `repository ... not found`; `.../actions/workflows` 404s) — no fixed en gt 0.2.0. Nuevo en 17: `gt api` corre para runs/jobs (`actions/runs`, `runs/{id}`, `runs/{id}/jobs`, `actions/tasks` OK). Scopes re-medidos vs 17: read:user/read:repository/read:issue/read:package OK; writes sin probar. Edits: `gt-forgejo.sh` S3 note, `gt-check-scopes.manifest` fecha, `gt-core` S3 bullet + fallback; `gt-pr-workflow` sin cambio (no menciona S3). Commit `bf1e1356`.
- 2026-11-01 T3 cierre: skill `forgejo-token-ceremony` creada (SKILL.md 334 palabras ≈380 tokens + `assets/mint-request.md` + `references/rationale.md`; `skill-style-guide.md` ausente, solo `skill-creator`). Commit `09f69b82`. ODD completo: T0✅ T1✅ T2✅ T3✅.

## Next step

Refresh del registry de skills (follow-up de T2/T3), `check-base-integrity.sh --base forgejo/main --all` + `check-adr.sh` si aplica antes de push, luego PR contra `forgejo/main` (decisión del humano). Avisar a T1 de `renovate-bot-integration`: server confirmado en 17.0.1 — re-verificar repo-restriction.
