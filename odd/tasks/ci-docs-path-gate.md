# ci-docs-path-gate — fast lane para PRs docs-only

Status: Active
Parent track: `odd/tasks/ci-throughput-plan.md` (T2 y T5). Lane: `perf/ci-docs-path-gate` off `forgejo/main@6989aa926`. Worktree: `~/workspaces/homelab.perf-ci-docs-path-gate`.
Objetivo: en PRs cuyo diff es solo documentación inerte, evitar los 16 jobs del gate sin dejar checks en `Pending` y sin aflojar ningún GATE para PRs de código. Segunda parte: dejar registrado el hallazgo de concurrencia de T5 sin agregar configuración redundante.

## Specs

- S1: "dale, autorizo T2, ejecutala toda. Y si podes seguir con T5 directamente, hacelo, ejecuta todo" (autorización explícita del operador).
- S2: `pr-gate.yaml` tiene 16 jobs; cada PR paga checkout + toolchain por job aunque el cambio sea solo docs. `src-build-verify.yaml` también dispara en `pull_request`.
- S3: Forgejo 17.0.1. Un `if:` de job no lee `steps.*.outputs`; sí puede leer `needs.<job>.outputs.<name>`. Un skip de workflow deja checks pendientes; un job con `if:` falso se reporta como skipped, no pendiente.
- S4: Forgejo ya cancela automáticamente runs suplantados por `push`/`pull_request(synchronize)` cuando no hay bloque `concurrency:` (reference oficial). No se agrega configuración nueva.

## Tasks

- [x] T0 (S1, route: inline): lane + este doc como commit #1. Commit: pendiente.
- [ ] T1 (S2/S3, route: inline): verificar por efecto en un PR controlado si `[skip ci]` funciona en esta instancia. Si no funciona o no es accionable para PRs, seguir con T2. Commit: pendiente.
- [ ] T2 (S2/S3, route: inline): job `path-classify` con `outputs.docs_only` basado en `git diff origin/$BASE...HEAD`. Clasificar docs-only cuando **todos** los paths están bajo `docs/` y ninguno bajo `docs/adr/`, `docs/til/` ni `.forgejo/`. Aplicar `needs: path-classify` + `if: needs.path-classify.outputs.docs_only != 'true'` a los jobs pesados de `pr-gate.yaml` y a los jobs de PR de `src-build-verify.yaml`. Mantener siempre activos branch-name, base-integrity, doc-links, til-index y cluster-target-signal. Commit: pendiente.
- [ ] T3 (S2/S3, route: inline): prueba por efecto en PR controlado — (a) PR docs-only: jobs pesados skipped, jobs siempre-activos verdes, ningún check Pending; (b) PR con código: matriz completa idéntica a antes. Commit: pendiente.
- [ ] T4 (S4, route: inline): documentar en `docs/conventions/ci-workflow-standard.md` que el auto-cancel ya es default de Forgejo y que no se declare `concurrency:` sin evidencia de diferencia. Sin editar workflow por esto. Commit: pendiente.
- [ ] T5 (S1, route: inline — parcial): capacity 2→3 sigue bloqueada hasta 48 h de series; no se toca en esta lane. Quedaría para una ventana de medición propia. Commit: n/a.
- [ ] T6 (S1, route: inline): gates (`yq`, check-vmrules, validate-yaml, check-base-integrity), push, PR, CI verde, post-merge. No mergear sin token. Commit: pendiente.

## Non-goals

- No cambiar GATEs, ni quitar jobs de PRs con código.
- No silenciar doc-links ni til-index en PRs docs.
- No tocar runner values, bucket, secretos ni providers externos.

## Log

- L1 (request verbatim): "dale, autorizo T2, ejecutala toda. Y si podes seguir con T5 directamente, hacelo, ejecuta todo"
- L2 (2026-11-19, base): lane abierta desde `forgejo/main@6989aa926`; plan padre mergeado en PR #721 (`aedfb23a8`). Base integrity y estado de checks se verifican antes de cada push.
- L3 (2026-11-19, decisión de diseño): se prefiere gating por job con `needs.*.outputs` sobre path filters de workflow, porque un workflow filtrado deja checks en Pending y bloquea merge; un job skipped reporta estado explícito.
