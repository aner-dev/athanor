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
- T3 (P1) — T0 evidencia viva (humano + agente autorizado solo-reads) → decisión CNP:
  **(a) MERGEAR el FQDN como hardening explícito.** Evidencia 2026-10-31: endpoint 574
  ident 108009 ready (estable ~24h, misma ident post-restart 30-oct); realized egress =
  baseline + runner-cnp(:3000 a pods forgejo + :443 solo FQDNs públicas) + dns(:53);
  la regla :443 NO contiene forgejo.athanor.local (handoff confirmado). Hubble via
  relay: `FetchTask H2 → forgejo-pod:3000 FORWARDED` — el destino en wire es :3000
  del backend (DNAT de la VIP .241 pre/post-evaluación), cubierto por la regla :3000
  existente. Mecanismo Q1 resuelto: no hay hueco latente, el path pasa por DNAT→:3000
  permitido. (c) rechazado: DNS funciona en todos lados, nada que enmendar.
  (b) descartado a favor de (a): el allow es no-op observable hoy pero documenta
  intención + future-proof ante cambio de datapath. Anotar en doc madre: NO evita
  recurrencia por churn de identidad (lo cubre el watcher). S3. Route: inline.
  Commit: `e33f19fe` ya en rama (hipótesis confirmada, no enmendar).
- T4 (P2) — Coordinar follow-ups `save-extract` y `blindspots` (fuera de esta rama).
  Done 2026-10-31: boundary fijado — `save-extract` coordina con lane audit (ambos
  tocan `src-build-verify.yaml`); `blindspots` independiente (SIGNAL, 33 líneas).
  S2. Route: inline.
- T5 (P1) — Close-out: veredictos S1 verde-en-main (sin objeto), S2 slices L2+CNP
  (audit fuera), S3 (a) con evidencia, S4 boundary audit, S5 modo. Checks: L2 local
  PASS 166/FAIL 0; Hubble FORWARDED fresco; Tier-1 4/4 removido + remota borrada;
  wt-refine aplicado y verificado. Skipped: L3 kubeconform (sin medir), H1 desde pod
  (innecesario: H2 daemon alcanza). Done 2026-10-31.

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
- L5 — T0 ejecutado 2026-10-31 (humano: pods wide, endpoint list, CiliumEndpoint CR;
  agente autorizado solo-reads: `endpoint get 574` 448 líneas, realized egress,
  Hubble via relay port-forward): ident 108009 estable, regla :443 sin FQDN interno,
  FetchTask fresco FORWARDED a pod:3000. Veredicto: (a) mergear FQDN.
- L6 — Close-out 2026-10-31: rama con `e33f19fe` (regla), `24b33279` (handoff),
  consolidación, refine wt, marker-hygiene. Push/PR/merge = decisión del operador.
  Sugerencia: un PR chico con todo (coherente) o partir AGENTS.md en PR propio.
