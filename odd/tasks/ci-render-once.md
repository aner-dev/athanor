# ci-render-once — un solo render compartido para L2+L3 (perf, ROI dominante)

Objective: eliminar ~2/3 del CPU de renders CI (660 → 222 kustomize builds por run) fusionando `render`+`schema`+`schema-coverage` en un job de una pasada, sin debilitar ningún GATE. Branch: `perf/ci-render-once` from `forgejo/main`. Delivery: single PR. TDD off para YAML (precedente); paridad de veredictos por diff contra baseline (doctrina del fix de taxonomía).
Parent track: odd/tasks/ci-cache.md (PR #499 merged; capacity 3→2 live; este slice ataca el costo #1 rankeado por el explorer).

## Specs

- S1 (pedido verbatim): "entonces, deberiamos quiza refinar el harness para que los agentes hagan menos push? o que? es ROI positivo ese slice del render? si es así, hagamoslo!"
- S2 (ROI): per run hoy ~222 overlays x3 renders (validate-kustomize.sh, validate-kubeconform.sh, check-schema-coverage.sh) ≈ 660 builds + 3 checkouts + 3 toolchains; fusionado ≈ 222 builds + 1 checkout + 1 toolchain. Ahorro ~2/3 CPU render + 2 slots de jobs (13→11).
- S3 (restricción): veredictos byte-idénticos al baseline por job fusionado (FAIL/PASS iguales, mismos overlays reportados); sin `actions/upload-artifact` (no vendored — doctrina ci-perf-cache D2); un solo job que renderiza una vez y pasa el bundle en memoria/stream a kubeconform + scan.
- S4 (harness): `[skip ci]` en commits solo-docs/tracker (verificar que Forgejo lo honra con un push barato; si sí, norma en conventions) + local-gates-before-push explícito + bookkeeping bacheado (menos synchronizes por PR).
- S5 (alcance): no tocar reglas de validación (solo plumbing de ejecución), no tocar capacity, no tocar cache.

## Tasks

- [ ] T1 (S1, route: direct-inline): worktree + este doc, commit #1.
- [x] T2 (S3, route: explore-inline — gentle-ai-explore rate_limit, fallback previsto): walker, fases y semántica. (a) Walkers difieren: kustomize `is_parked` semántico + Flux-CR check; kubeconform `[ ! -s ]` size + SKIP-build; coverage `[ -s ] || continue` silencioso. (b) kubeconform YA hace render-once a bundle en disco + fase 2 per-overlay solo en falla. (c) Coverage PROHÍBE bundle-en-memoria (OOM 27G 2026-10-12): el merge stremea por overlay a 3 consumidores (veredicto, bundle en disco, pairs a archivo). (d) Semántica exit: kustomize/kubeconform exit 1 = GATE; coverage corre con `|| true` en workflow (SIGNAL) — el merge multiplexa adentro (gaps → WARN sin fallar). Diseño en L3.
- [x] T3 (S2-S3, route: direct-inline): `scripts/validate-render-once.sh` nuevo (1 walker, 1 build/overlay, triple consumo en streaming; bundle/pairs en disco, nunca bundle en memoria); jobs render+schema+schema-coverage → 1 job `render` (13→11 jobs, setups 12→10); scripts viejos intactos (contract + fixture-tests los exigen). Paridad 2026-11-14: unión de veredictos idéntica, summaries byte-idénticos (L2 219/0/4, kubeconform 2135/1928/0/0/207 + 219/1/3, coverage 45/42/3-aceptados/0-huérfanos, rc 0 los 4); fixture-tests ALL PASSED x2. Commit: `3955e752`.
- [x] T4 (S4, route: direct-inline): TIL `2026-11-14-render-once-parity.md` + push-discipline en ci-workflow-standard.md (skip-ci propuesto-con-protocolo, no verificado).
- [ ] T5 (S5, route: direct-inline): base-integrity + push + PR único (merge humano).

## Log

- L1 (2026-11-14, request verbatim): "entonces, deberiamos quiza refinar el harness para que los agentes hagan menos push? o que? es ROI positivo ese slice del render? si es así, hagamoslo!"
- L3 (2026-11-14, diseño): `validate-render-once.sh`: un walker (semántica is_parked + Flux-CR check de kustomize), por overlay UN `kustomize build`: veredicto capa 2 + append stripped al bundle en disco + scan de pairs a archivo; al final un kubeconform sobre bundle + fase 2 atribución en falla + scan coverage con WARN-no-fail. Jobs render+schema+schema-coverage → 1 job GATE (13→11 jobs, 3 setups→1). Tests que invocan scripts viejos se actualizan en el mismo slice.
