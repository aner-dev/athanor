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
- [ ] T2 (S3, route: explore): walker compartido, orden de fases, tests que invocan los 3 scripts, paridad de veredictos.
- [ ] T3 (S2-S3, route: bounded writer o inline según explore): fusionar scripts + jobs, actualizar tests, `yq`+`kustomize`+paridad local.
- [ ] T4 (S4, route: direct-inline): TIL + norma harness (skip-ci verificado o registrado como follow-up).
- [ ] T5 (S5, route: direct-inline): base-integrity + push + PR único (merge humano).

## Log

- L1 (2026-11-14, request verbatim): "entonces, deberiamos quiza refinar el harness para que los agentes hagan menos push? o que? es ROI positivo ese slice del render? si es así, hagamoslo!"
- L2 (2026-11-14, ROI): explorer rankeó triple-render como costo #1; kubeconform ya usa schemas/ locales (nada que cachear); setup es resolving-bound (TIL 2026-11-01). El ahorro real es no repetir trabajo, no cachearlo.
