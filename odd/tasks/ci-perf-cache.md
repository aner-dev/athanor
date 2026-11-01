# ci-perf-cache — hermetic kubeconform + runner capacity

Optimización CI (no defecto): `pr-gate` 11 jobs verde consistente, feedback ~2:30 min. Slice mínimo: hacer kubeconform hermético (quitar fallback remoto datree) + `capacity: 2 → 3`. Sin `actions/cache` (no vendored), sin tocar gates L1→L4.

## Specs

- S1: "`pr-gate` 11 jobs, 150-158 s/run. Verde consistente."
- S2: "Setup por job ~10-12 s (checkout vendored + python/go/node install + schema download)"
- S3: "Cero `actions/cache` configurado"
- S4: "`kubeconform` baja schemas de GitHub crudo cada run (mirror HTTP existe en `mirrors/` sin usar)"
- S5: "Runner: 1 pod efímero por job, `max_jobs` default"
- S6: "`actions/cache` en RustFS (BSL `athanor-backups` o `athanor-public`) para `~/.cache/pip`, `~/.local/bin`, schemas kubeconform/flux → meta ~40-60 s/run"
- S7: "`kubeconform -schema-location` apuntando a `mirrors/` local → elimina latencia de red + rate limit"
- S8: "`actions/checkout` con `fetch-depth: 1` (ya) + `persist-credentials: false` (ya)"
- S9: "Runner `max_jobs` ↑ si el nodo aguanta (hoy 1 runner x N jobs = cola)"
- S10: "NO tocar: k3d-local-dev en workstation, paralelismo intra-job, gates L1→L4"
- S11: "Entregable: 3-4 archivos (`.forgejo/workflows/pr-gate.yaml`, `publish-crds.yaml`, `src-build-verify.yaml`; `apps/forgejo-runner/base/helm-release.yaml` values). PR único, <400 líneas."
- S12: "Risk: none (solo workflow YAML + runner values). TDD off para YAML (no runner local), pero cada cambio se prueba en PR real"

## Decisions

- D1 (S4/S7 corregido): `mirrors/` NO contiene schemas kubeconform — evidencia: `mirrors/configs/` solo tiene `keda-http-mirror.yaml` (OCI chart mirror, `mirror.plugin.fluxcd.io/v1beta1`). El local real es `schemas/` (14 grupos, CRDs vendored via `scripts/vendor-crd-schemas.sh`). El cambio apunta a `schemas/`, no a `mirrors/`.
- D2 (S6 diferido): `actions/cache` NO entra en este slice — evidencia: solo `checkout` está vendored en `.forgejo/actions/checkout` (doctrina: la acción debe vivir en ESTE repo por job-token scope, `docs/guides/ci-runner-images.md`); `actions/cache` no vendored → añadirlo es vendoring + auditoría, fuera de <400 líneas. Runner README además declara `No S3/RustFS backup` por diseño (cache `/tmp/actcache` efímero). Se registra como follow-up, no se finge ganancia.
- D3 (S8 verificado): checkout ya óptimo — `pr-gate.yaml` usa `fetch-depth: 1` + `persist-credentials: false` en 8/11 jobs; `fetch-depth: 0` en `base-integrity`, `adr-lint`, `toolchain-falsification` es requerido por ADR-087/diff (`origin/main...HEAD` sin sentido en shallow). Sin edición.
- D4 (S2/S10): `mise install --locked <lista>` ya es scoped (nunca bare) y el engine lo tiene baked (`apps/forgejo-runner/Containerfile`); no se toca por doctrina `ci-workflow-standard.md` (bloque Setup se repite verbatim, prohibido factorizar).
- D5 (S9): `capacity: 2 → 3` — matemática `hardware-limits.md`: daemon ~50-150m CPU, jobs corren en host via podman (fuera del cgroup del pod); 3 concurrentes ≈ 1500m bursty < 8000m disponibles. Dentro de límites absolutos. `capacity: 4` se difiere a métricas 48h.

## Tasks

- [ ] T1 (S4/S7/S10, route: direct-inline): QUITADO del slice — `check-schema-coverage.sh` local prueba 8 gaps inesperados (ReferenceGrant, ImagePolicy/Repository/Automation, RecurringJob, ScheduledBackup, VolumeSnapshot, Schedule) que hoy cubre el fallback remoto datree. Quitar el fallback sin vendorarlos debilita el GATE (pasarían a `-ignore-missing-schemas` silencioso). Vendorarlos son 8 JSONs grandes → rompe presupuesto <400 líneas (S11). Follow-up separado. `validate-kubeconform.sh` queda SIN cambios (revertido y verificado).
- [ ] T2 (S9/S10, route: direct-inline, evidencia: 1 área `apps/forgejo-runner/`, 1 archivo): `capacity: 2 → 3` en `apps/forgejo-runner/base/helm-release.yaml` + comentario hardware-limits. Implementado, `yq` + `kustomize build` OK. Commit: work-unit pendiente.
- [ ] T3 (S11/S12, route: direct-inline): `check-base-integrity.sh --base forgejo/main --all`, PR único contra `forgejo/main`, <400 líneas. Workflows (`pr-gate.yaml`, `publish-crds.yaml`, `src-build-verify.yaml`) SIN cambios: checkout ya óptimo (D3), Setup verbatim por doctrina (D4). Commit: doc close.

## Log

- L1 (2026-11-01, request verbatim): "## Contexto curado: ci-perf-cache (optimización, no defecto) | Repo: forgejo_admin/athanor (homelab, single-node k8s) | Estado actual: `pr-gate` 11 jobs, 150-158 s/run. Verde consistente. Auto-merge armed per PR. | Dolor: feedback loop ~2:30 min; host hace ruido durante k3d-local-dev (diseño correcto, ver abajo). | Evidencia medida (2026-10-31, runs 482, 484, 485, 486): 11 jobs × ~14 s promedio = 154 s; Setup por job ~10-12 s (checkout vendored + python/go/node install + schema download); Cero `actions/cache` configurado; `kubeconform` baja schemas de GitHub crudo cada run (mirror HTTP existe en `mirrors/` sin usar); Runner: 1 pod efímero por job, `max_jobs` default | Mejoras concretas, ordenadas por ROI: 1. `actions/cache` en RustFS (BSL `athanor-backups` o `athanor-public`) para `~/.cache/pip`, `~/.local/bin`, schemas kubeconform/flux → meta ~40-60 s/run; 2. `kubeconform -schema-location` apuntando a `mirrors/` local; 3. `actions/checkout` con `fetch-depth: 1` (ya) + `persist-credentials: false` (ya); 4. Runner `max_jobs` ↑ si el nodo aguanta | NO tocar: k3d-local-dev, paralelismo intra-job, gates L1→L4 | Risk: none. TDD off para YAML. Entregable: 3-4 archivos. PR único, <400 líneas."
- L2 (2026-11-01, explore): 11 jobs confirmados (`branch-name`, `base-integrity`, `render`, `schema`, `values-subset`, `adr-lint`, `lint-signal`, `schema-coverage`, `rule-contract`, `scrape-contract`, `toolchain-falsification`). Checkout óptimo. `mirrors/` ≠ schemas (D1). `actions/cache` no vendored (D2). Rama `feat/ci-perf-cache` privada (no upstream), base `forgejo/main` pendiente de verificar.
- L3 (2026-11-01, verify): `check-schema-coverage.sh` local → 8 gaps inesperados (ver T1); fallback datree los cubre hoy → T1 quitado del slice para no debilitar GATE. `yq` + `kustomize build apps/forgejo-runner/base` OK tras `capacity: 3`.
