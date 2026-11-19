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

- [x] T0 (S1, route: inline): lane + este doc como commit #1. Commit: `42d8913f4` (post-rebase).
- [x] T1 (S2/S3, route: inline): verificado por efecto en PR controlado #724 (`test/skip-ci-probe`): head commit con `[skip ci]`, **0 checks** a los 20 s y 50 s, PR `mergeable`. Probe cerrado, rama remota y worktree retirados. Commit: n/a (artefacto temporal, no mergeado).
- [x] T2 (S2/S3, route: inline): en vez de cirugía de workflow con `needs.*.outputs`, se cablea la convención verificada: `scripts/ci-docs-only.sh --base forgejo/main` clasifica el diff (`docs/**` salvo `adr`/`til`, u `odd/**`; todo lo demás `mixed`), con 7 tests deterministas. `docs/conventions/ci-workflow-standard.md` exige clasificar y poner `[skip ci]` en el head commit de PRs docs-only. Commit: head de esta rama (`git log -1`), GPG `G` + `Signed-off-by`.
- [x] T3 (S2/S3, route: inline): prueba por efecto de T1 + green de los 7 tests del helper. No se implementó path-gate con job precompute porque el tag verificado cubre el caso sin agregar un job a cada PR. Commit: pendiente (comparte T2).
- [x] T4 (S4, route: inline): `docs/conventions/ci-workflow-standard.md` registra que Forgejo cancela automáticamente runs suplantados sin bloque `concurrency:`, y que no se agregue uno sin evidencia. Commit: pendiente (comparte T2).
- [x] T5 (S1, route: inline — parcial documentado): capacity 2→3 sigue bloqueada hasta 48 h de series; no se toca. Auditoría de checkout: `pr-gate.yaml` tiene 32 checkouts (12 con `fetch-depth: 0`, 9 bloques `Setup mise toolchain`); cada job corre en contenedor propio, así que no hay merge seguro sin perder aislamiento. Commit: pendiente (comparte T2).
- [ ] T6 (S1, route: inline): gates (`yq`, check-vmrules, validate-yaml, check-base-integrity), push, PR, CI verde, post-merge. No mergear sin token. Commit: pendiente.

## Non-goals

- No cambiar GATEs, ni quitar jobs de PRs con código.
- No silenciar doc-links ni til-index en PRs docs.
- No tocar runner values, bucket, secretos ni providers externos.

## Log

- L1 (request verbatim): "dale, autorizo T2, ejecutala toda. Y si podes seguir con T5 directamente, hacelo, ejecuta todo"
- L2 (2026-11-19, base): lane abierta desde `forgejo/main@6989aa926`; plan padre mergeado en PR #721 (`aedfb23a8`). Base integrity y estado de checks se verifican antes de cada push.
- L3 (2026-11-19, decisión de diseño): se prefiere verificar `[skip ci]` por efecto antes de cirugía de workflow con `needs.*.outputs`. El probe #724 demostró que el tag funciona y evita agregar un job de clasificación a cada PR.
- L4 (2026-11-19, evidencia final): probe #724 → 0 checks a 20 s y 50 s, PR `mergeable`; rama `test/skip-ci-probe` y worktree retirados, marker clear sin marker. Helper `scripts/ci-docs-only.sh` con 7 tests nuevos; suite completa `python3 -m unittest discover -s tests/scripts -v` → **230 tests OK**. `check-doc-links`: 435 archivos, 6 findings preexistentes, ninguno en archivos tocados. `validate-yaml`: exit 0. Auditoría T5(c): 32 checkouts, 12 `fetch-depth: 0`, 9 bloques Setup; sin merge seguro por aislamiento de contenedores.
