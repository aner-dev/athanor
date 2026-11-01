# renovate-bot-integration — ODD feature document

Objective: integrar Renovate self-hosted contra Forgejo de forma robusta y a largo plazo (sin piloto apurado), con runtime GitOps-nativo, excepción de token persistente documentada, auto-merge policy, recursos registrados, guía humana y harness agéntico.

Problem: `renovate.json` en 0 bytes; decisión tomada (`docs/guides/ci/renovate-bot-rationale.md`, 2026-10-14) pero sin runtime, sin secreto, sin policy de merge, sin registro de recursos, sin guías operables. Pin surfaces reales: 26–32 HelmReleases, OCI tags, 30+ tools `mise.lock`, tofu providers, Actions pins.

Why: cerrar el drift silencioso third-party. Flux image-automation cubre first-party (`registry.athanor.local`, p.ej. portfolio-site); Renovate cubre el resto. No se pisan — se deduplican por `ignorePaths`/managers.

Scope: `odd/tasks/renovate-bot-integration.md`, ns `renovate` (CronJob + ESO + CNP + observabilidad), enmienda al lifecycle-doc o ADR, `renovate.json` real, docs humanas + skill agéntico + referencia de operaciones de token. Nada en `main` directo; todo en `feat/renovate-bot` contra `forgejo/main`.

Constraints:
- Stay inside repo + new worktree; read-only fuera de `feat/renovate-bot` salvo autorización.
- Never print/read secret MATERIAL; `gt auth token` prohibido; FORMA names-only.
- forgejo canonical; nunca push a github/origin mirrors ni PRs contra ellos.
- forgejo/main como base (main local es espejo). Base integrity antes de push.
- Un writer a la vez en el cluster post-merge; pre-merge solo `k3d-local-dev`.

Authorized scope: este documento + espejo Engram `odd/renovate-bot-integration/tasks`. Cada T cierra con work-unit commit en el feature branch, tests/docs alongside, Conventional Commits.

Acceptance criteria:
- CronJob Renovate corre hourly en ns `renovate`, secreto vía ESO desde OpenBao `secret/k8s/renovate/renovate`, CNP explícita revisada, probe/scrape/alerts como todo controller.
- Excepción de PAT persistente documentada (cuenta `renovate-bot`, scopes mínimos, rotación 90d, `bao:audit --live` verde).
- Auto-merge policy con branchPrefix compatible con gate `branch-name`, grouping, patch/minor/major, required checks, merge-order.
- Recursos registrados (fila en inventario + veredicto capacity-analyst).
- Guía humana operadora + skill `renovate-*` + referencia `forgejo-token-operations.md` existen y responden las 5 preguntas (beneficios, worth-it, recursos, operación humana, harness agéntico).
- `renovate.json` real + D (image-automation) en paralelo sin duplicar managers.

Checks: `mise run bao:audit` (live), L2 render + L3 schema del pr-gate sobre cada PR de Renovate, `scripts/check-base-integrity.sh --base forgejo/main --all`, `scripts/check-adr.sh` si toca `docs/adr/`.

TDD: off (infra/GitOps, sin test runner aplicable). Ordinary functional checks: readback + verify-by-effect (Renovate autentica, ESO `Ready=True`, PRs fluyen por pr-gate).

Delivery strategy: ask-on-risks. Forecast >400 líneas acumuladas → slices por T; cada T su propio commit para review nativo aislado.

Route declaration:
- Scouts previos (read-only, 4× `gentle-ai-explore`): runtime, auto-merge, recursos/docs, token excepción. Evidencia file:line en sesión.
- T1–T8: un bounded writer por T cuando toque escribir (Allowed edit surfaces disjuntas); hasta entonces inline/doc-only.

## Tasks

- [ ] T1 — Excepción token persistente: cuenta `renovate-bot` (no-admin), scopes mínimos, repo-restriction a verificar en server 15.0.5, contract-proposal, enmienda lifecycle-doc o ADR. (Dep: re-verificar si server sube a 17 — ver ODD forgejo-server-17.)
- [ ] T2 — Runtime B (DECIDIDA): ns `renovate` + CronJob pineado por digest + ExternalSecret (`refreshInterval: 1h`) + CNP egress (`forgejo:3000` + `github.com/api.github.com`) + probe/scrape/alerts. (Recomendación final de scouts.)
- [ ] T3 — Auto-merge policy: `branchPrefix` `<type>/<slug>`, grouping helm/OCI/actions/mise/tofu, patch automerge-elegible / minor manual+release-notes+sync-crds / major nunca, required checks L2+L3+contracts, merge-order rule, rollback `revert`+reconcile. Rationale propio.
- [ ] T4 — Recursos: `resources:` + comentario hardware-limits en manifiesto, fila en inventario, veredicto capacity-analyst vs headroom, ventana nocturna si el scan pesa.
- [ ] T5 — Guía humana operadora: instala, configura, schedule, rotación PAT, triage PRs, rollback, pin `flux2/action@main`.
- [ ] T6 — Harness agéntico: skill `renovate-*` (review-PR, grouping-approval, coupling L2/L3, guardrails de ruido, boundary credenciales C1a/C2, never-mint-token).
- [ ] T7 — `renovate.json` real + D en paralelo: image-automation para digests, Renovate para el resto, `ignorePaths` anti-duplicación.
- [ ] T8 — Referencia `forgejo-token-operations.md`: matriz login×scope medida, qué path usa cada operación, changelog `tea`→`gt`. (Nace del punto 4 de esta sesión.)

## Log

- L1 (2026-11-01, sesión renovate): "renovate-bot fue elegido over dependa-bot y otras alternativas, CI infra ya esta bastante avanzado. Tira un explore y ODD analysis para el deployment de renovate-bot. Que es fundamental y relevante, robusto, y demandandante en robustes, docs y estandares. es el momento para integrarlo y desplegarlo? esa es la pregunta que tiene que responder esta sesión"
- L2: cuatro scouts read-only (runtime / auto-merge / recursos+docs / token) con evidencia file:line; veredicto "no rollout, sí piloto diseñado" → usuario redirige a integración robusta largo plazo, sin apuro.
- L3: runtime B elegida por el usuario; plan T1–T7 aceptado; T8 añadida (token-operations reference).
- L4: Forgejo chart 17.1.5 (`repository-oci.yaml`) pero server image 15.0.5-rootless (`helm-release.yaml:81`) — update a 17 es chart-level; server pendiente → posible ODD separado `forgejo-server-17` (ver Next step).

## Progress

- 2026-11-01: worktree `feat/renovate-bot` creado sobre `forgejo/main` (3c845f6f). Doc creado, sin commits (revisión del usuario antes del commit #1).
- 2026-11-01 T1: lifecycle exception (`ee093258`), contract payload `renovate/renovate` aplicado por humano + converge reportado (`24307917`), status server-17 registrado (`a57e2847`). Verify-by-effect vs 17 pendiente humano.
- 2026-11-01 T2: runtime B en `apps/renovate/` (ns, CronJob `ghcr.io/renovatebot/renovate:44.199.0@sha256:76e0…`, ESO 1h, CNP egress-only, VMRule staleness) + registro comentado (`980e1074`); L2 render 5 recursos OK, L3 repo-way PASS 10/10. No adoptado.
- 2026-11-01 T3: `docs/guides/ci/renovate-automerge-policy.md` (`8d3df8da`): `chore/renovate-` prefix, grouping por manager, patch/minor/major lanes, checks = jobs del pr-gate, merge-order, rollback revert.
- 2026-11-01 T4 (veredicto capacity, fila de inventario): CronJob `renovate` Pequeño (requests 200m/256Mi, limits 500m/512Mi) vs headroom VM-plane 6900m/26Gi (~3% CPU / ~1% mem) → **fits**; excluido de steady-state por schedule (precedente vmbackup); ventana nocturna **no** (acceptance T2 es hourly). Snapshot `capacity-vm-plane.md` intocado (generado, VM-only, `--check` in sync); sin inventario apps-plane — esta fila es el registro.

## Next step

Usuario revisa este documento; commit #1 en el feature branch; luego T1 (desbloquea T2). Decidir si se abre ODD separado `forgejo-server-17 + gt-harness-refine` antes de verificar la repo-restriction de T1 en server nuevo.
