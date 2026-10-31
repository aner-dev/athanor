# fix-ci-consolidation — centralizar el CI pendiente en `fix/ci-runner-cnp-fqdn`

Rama: `fix/ci-runner-cnp-fqdn` (base `forgejo/main`). Todo el trabajo pendiente de CI
(pr-gate L2 + decisión CNP) se implementa acá, en slices. El cleanup Tier-1 lo ejecuta
el humano (el agente nunca corre `wt remove`).

## Specs

- S1 — L2 render GATE ("SIEMPRe falla 'L2 gate', es el unico CI job que hace
  algunos worktrees que siempre falla y que no hemos resuelto"). Causas C1-C5 de
  `odd/tasks/known-red-baseline.md` (keda re-landed, system comment-only, CRs Flux
  con nombre `cert-manager-crds`, velero base sin kustomization, `infrastructure/`
  con `sources/`/`storage/`/`gateway-api/` inexistentes). Referencia: rama local-only
  `fix/ci-baseline` (3 commits 22-oct, 683 behind / 3 ahead de `main`): cherry-pick
  conceptual, nunca merge — re-medir sobre `main` actual y reconciliar sus 2 desvíos
  (`--load-restrictor=None` contra la nota del script; `-skip Secret` en vez del strip
  del envelope `sops:`).
- S2 — Centralización ("me gustaria centralizar TODO el trabajo pendiente de CI en
  este worktree, para asi poder hacer un 'wt remove' command chain de todos los otros
  'fix/ci' worktrees y centralizar el codigo" + "crear plan ODD y fixear TODO lo de CI
  en este worktree? especialmente el L2 error que falla en todos los PR"). Alcance
  cerrado: Slice 1 L2 C1-C5 + Slice 2 CNP. Fuera: `save-extract` (src-build-verify,
  otro workflow) y `blindspots` (SIGNAL, 33 líneas) como follow-ups; `src-pipeline-audit`
  queda en su lane (S4).
- S3 — Decisión CNP ("entre a-b-c creo que C es la mejor" → adoptado "C como
  hipótesis gated"): `c856ac4d` NO se mergea hasta T0. T0 = evidencia viva
  human-executed (cilium endpoint get del pod vivo, `cilium policy get` completo,
  Hubble FORWARDED vs DROPPED de un POST fresco) → recién ahí (a)/(b)/(c).
  Default: (b) dropear si el path pasa por mecanismo legítimo documentado. El watcher
  del lane madre ya cubre la recurrencia en cualquier caso.
- S4 — Boundary audit (custom: "lee src-pipeline-audit, ya que la sesion esta ahora
  mismo en working, y nose si cerrarla y que hagas todo vos o si eso puede ser
  contraproducente. Que hacemos?"): NO cerrarla. Sesión `feat-src-pipeline-audit`
  con estado 3/4 done, worktree limpio, T0/T1 en `c85e5fee`, T2 pendiente de ceremonia
  humana (keypair cosign + org secrets) y T5 en progreso. Superficies disjuntas con
  este doc (src-build-verify/docs-src vs pr-gate-L2/CNP-runner). Este doc no toca
  `src/*`, `src-build-verify.yaml` ni `docs/conventions/src-image-pipeline.md`.
- S5 — Modo: TDD off (infra/CI: verify by effect + corridas locales de
  `scripts/validate-kustomize.sh`; sin cluster, sin L6). Delivery por slices en esta
  rama, commits unidad-revisable (~400 líneas), Conventional Commits. Sin push/PR/merge
  sin orden explícita.

## Tasks

- T1 (P0) — Re-medir L2 sobre `main` actual (`validate-kustomize.sh`), reconciliar
  C1-C5 contra la referencia `fix/ci-baseline` y resolver sus 2 desvíos. S1. Route:
  inline (el verifier rechazó: sin high-risk item, T1 va inline). Done 2026-10-31:
  rama verificada privada (sin upstream, sin ref remoto en forgejo), rebase limpio
  sobre `forgejo/main` (`359addb3`, PR #235); L2 medido: `PASS: 166 | FAIL: 0 |
  SKIP (empty): 4`, EXIT 0. C1/C3/C5 ya resueltos upstream (keda ausente, CRs Flux
  ausentes, `infrastructure/kustomization.yaml` ausente); C2 comentado = SKIP por
  parking semántico; C4 vela con su kustomization y rinde verde.
- T2 (P0) — SIN OBJETO 2026-10-31: L2 verde en base actual (ver T1/L4). Si un PR
  futuro lo pone rojo, reabrir con nueva medición antes de tocar nada. S1.
- T3 (P1) — T0 evidencia viva (humano) → decisión CNP (a)/(b)/(c) → commit separado
  en esta rama. S3. Route: inline (1 archivo CNP + doc). Commit: _pending_
  (`c856ac4d` ya existe como hipótesis, no mergear).
- T4 (P2) — Coordinar follow-ups `save-extract` y `blindspots` (fuera de esta rama).
  S2. Route: inline. Commit: n/a (docs de coordinación).
- T5 (P1) — Close-out: veredictos por S#, failed/skipped/pending, refresh del mirror
  Engram. S1-S5. Route: inline. Commit: _pending_.

## Log

- L1 — Pedido original (verbatim): "lée y analiza odd/tasks/fix-ci-runner-cnp-fqdn.md
  para el trabajo de este worktree. 2: SIEMPRe falla 'L2 gate', es el unico CI job que
  hace algunos worktrees que siempre falla y que no hemos resuelto. lee los 'fix/ci'
  worktrees con 'wt list', y decime si alguno intenta o intentó resolverlo, y aq estoy
  confundido entre tantos y creo que necesito hacer 'wt remove' de muchos o todos para
  cleanup".
- L2 — Consolidación (verbatim): "me gustaria centralizar TODO el trabajo pendiente de
  CI en este worktree, para asi poder hacer un 'wt remove' command chain de todos los
  otros 'fix/ci' worktrees y centralizar el codigo. 2: entre a-b-c creo que C es la
  mejor, aunque deberiamos analizarlo segun el sesgo anterior; fixear toda la CI de la
  forma mas optima posible. asi que, podes traer todo el codigo y/o leer los cambios de
  esos 'ci' worktrees y traer los planes aca -> crear el 'wt remove' command chain para
  ellos (y las remotas) -> racionalizar y tomar decisiones -> crear plan ODD y fixear
  TODO lo de CI en este worktree? especialmente el L2 error que falla en todos los PR".
  Decisiones: CNP "C como hipótesis gated"; cleanup "Dale con Tier-1" (ejecuta el
  humano); alcance custom audit → S4 (lane separada, no cerrar).
- L3 — Handoff CNP restaurado al índice (estaba borrado en staged; `git restore`,
  verificado limpio). `c856ac4d` + handoff conviven con este doc sin pisarse.
- L4 — T1 ejecutado 2026-10-31: rebase privado limpio sobre `359addb3`; L2 =
  `PASS: 166 | FAIL: 0`, EXIT 0. El gate que fallaba en todos los PR está verde en
  base actual; el enrojecimiento conocido murió con el tree viejo (keda, CRs Flux,
  fósil `infrastructure/`). Premisa S1 queda histórica: vale para el período
  pre-#233/#234/#235, no para `main` actual.
