# ODD Foundation: ci-agnostic-design (docs/ci-agnostic-design)

Status: Active
Lane: ~/workspaces/homelab.docs-ci-agnostic-design — branch docs/ci-agnostic-design off forgejo/main (14ccb2884)
Operator request 2026-11-30: T10 — redesign CI provider-agnostic; create `interview-*.md` stack + ADR with the strategy.

## Specs

S1 — "crea 'CI-interview-explanation.md', con recomendaciones en ingles de explicacion sobre CI, y debe haber toda una 'interview-*.md' stack, ya que explicare muchas cosas en interview" + "para mejorar mi rationale y entendimiento progresivamente con el tiempo".
S2 — "escribamos el ADR con la estrategia" de CI agnóstica.
S3 — "hace un analisis de la CI pipeline en si, deberiamos añadir una layer extra?" → respuesta: sí, L0.5 check-manifest (registry), no una nueva capa de ejecución.
S4 — mentoría: veredicto sobre la explicación CI del operador + versión mejorada en inglés (tool → property → risk, ratchet zero-NEW-failures, authority vs signal).
S5 — why-not-agnostic: VMware/Forgejo coupling exacto = checkout action vendorizado, `github.base_ref`/`forgejo/main` hardcodeado, runner `debian-slim` con toolchain bakeada + `ATHANOR_CI_GATE`. Todo parametrizable.

Constraints: docs-only lane. No tocar workflows/scripts todavía (T11+). ADR sigue ADR-053/055 lifecycle + INDEX atómico. Artefactos en inglés (technical artifacts).

## Tasks

- T1 [ ] Lane + tracker commit #1
- T2 [ ] `docs/guides/interview/INDEX.md` + `ci-interview-explanation.md` (+ stubs de stack con trigger/template)
- T3 [x] ADR-162 Provider-Agnostic CI (Proposed) + INDEX row + check-adr.sh
- T4 [x] T12 — `.github/workflows/signal.yaml` (thin L1 renderer, ADR-162): 3 jobs (render+schema, adr+doc-links, mirror base-integrity). `actions/checkout` pinned to v4.2.2 SHA `11bd7190…` (verified via gh api), `ATHANOR_CI_GATE=1`, scoped `mise install --locked`. doc-links wired `continue-on-error` for parity with pr-gate SIGNAL tier (verified exit 1 on known baseline debt — would have been red day-1 otherwise). Every step executed locally: yamllint 0, kustomize 297 PASS, kubeconform 297 PASS, secrets PASS, coverage NEW 0, check-adr --base origin/main PASS, base-integrity ancestry+tree-drift PASS, doc-links exit 1 (signal). NOT yet run on GitHub — needs push to a repo with Actions enabled.
- T6 [x] T13 — `.forgejo/workflows/signal.yaml` (Codeberg renderer, ADR-162): same 3-job contract; `if: github.server_url == 'https://codeberg.org'` guard so the LOCAL Forgejo (which already runs pr-gate) skips it — one contract, two renderers, no duplicate runs. Hosted-runner constraints wired: `codeberg-small` for render, `codeberg-tiny` for the two light jobs, mise installed pinned at `v2026.11.16` (verified via gh api — first draft had an invented tag, caught and fixed before commit). Hosted Actions are public-FOSS-only: workflow is inert until repo is public (jobs queue, never fail). First real run may surface host-image differences — measure then adjust, never in scripts/.
- T7 [x] T12 proof-run iterations (GitHub, PR #4 + workflow_dispatch, never merged): run1 `mise: command not found` (GitHub runners ship none, local Forgejo runner does) → install pinned mise; run2 trio: yamllint needs locked `uv@0.12.22` (in mise.lock, missing from scoped list) + `git` is not a mise tool (runner ships it) + empty `origin/` base_ref on dispatch → uv added, git dropped, `base_ref || 'main'` fallback; run3: render ✅ + base-integrity ✅, check-adr failed on the SAME empty base_ref at its second site → fallback applied to every `github.base_ref` site in BOTH renderers (GitHub + Codeberg). Finding for ADR-162: host-toolchain parity is measurable only by running, never by reading YAML — three of four defects were runner-image differences.
- T8 [x] T12 proof-run VERDICT: run 46472916315 COMPLETED SUCCESS — all 3 jobs green on GitHub (render+schema, base-integrity mirror-view, adr+doc-links). PR #4 closed unmerged (measurement only). T12 proven by effect.
- T9 [ ] Gates + mirror + resumen final
- T5 [x] T11 — parametrize base ref: `scripts/check-base-integrity.sh` honors `CI_BASE_REF` between `--base` and the legacy fallback (forgejo/main, origin/main, main). Differential vs previous revision: (A) no env, same input → STDOUT-IDENTICAL, exit 0=0; (B) `CI_BASE_REF=origin/main` resolves it; (C) explicit `--base` wins over env; (D) invalid env → clear error, exit 2; (E) no env/no flag → legacy order intact. `bash -n` OK.

## Log

L1 — user 2026-11-30 verbatim: "'CI-interview-explanation.md', creala con recomendaciones en ingles de explicacion sobre CI, y debe haber toda una 'interview-*.md' stack, ya que explicare muchas cosas en interview. y tambien para mejorar mi rationale y entendimiento progresivamente con el tiempo. 2: dale, escribamos el ADR con la estrategia. pero, hace un analisis de la CI pipeline en si, deberiamos añadir una layer extra? o no?"
L2 — 2026-11-30: análisis medido: `pr-gate.yaml` 1070 líneas / 19 jobs / ~10 `continue-on-error: true` (SIGNAL). Coupling a Forgejo = 3 puntos (checkout vendorizado `forgejo_admin/athanor/.forgejo/actions/checkout@main`; `github.base_ref` + `forgejo/main`; runner `debian-slim` + `ATHANOR_CI_GATE`). Decisión: añadir L0.5 check-manifest, NO nueva capa de ejecución.
