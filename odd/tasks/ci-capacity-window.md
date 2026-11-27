# ci-capacity-window — medición de 48 h para capacity y cierre de Instrumentación

Status: Active
Parent track: `odd/tasks/ci-throughput-plan.md` (T1, T5). Lane: `perf/ci-capacity-window` off `forgejo/main@626653ea5`. Worktree: `~/workspaces/homelab.perf-ci-capacity-window`.
Objetivo: instrumentar la ventana de 48 h que hoy bloquea `capacity: 2 → 3`, con criterio de verdict explicitado antes de medir, y retomar el watcher de costo + timings de API una vez definido el destino/credencial.

## Specs

- S1: "limpiá, y segui despues con 2 y 3" (autorización para continuar con la ventana de medición de capacity y con la instrumentación de costo/timings).
- S2: `capacity: 2` tras `d22f5ac6f` (load 24/12 con 3). El plan exige 48 h de series antes de volver a intentarlo.
- S3: el watcher `scripts/check-ci-job-cost.sh` existe pero no tiene cron, su state quedó en `COST-SPIKE` del 16/11 y el topic del repo es placeholder `REPLACE-WITH-MINTED-TOPIC`.
- S4: los timings de API queue/setup/step siguen en T2 de `odd/tasks/ci-job-metrics.md`, bloqueados por auth humana.

## Tasks

- [x] T0 (S1, route: inline): lane + este doc como commit #1. Commit: `cbf3757cc`.
- [x] T1 (S2, route: inline): `scripts/ci-capacity-sample.sh --sample` report-only, con state JSONL local y seams de test. Toma load de `/proc/loadavg`, cores de `nproc`, swap de `/proc/vmstat` y series vmui `forgejo_ci_job_cpu_cores` / `forgejo_ci_sampler_jobs`. Commit: head de esta rama (`git log -1`), GPG `G` + `Signed-off-by`.
- [x] T2 (S2, route: inline): modo `--verdict` con umbral fijado antes de medir: INCOMPLETE (<48 muestras o <48 h), NO-GO (p95 load1 ≥10, max >12 o swap en 2+ intervalos), GO si no. 5 tests sintéticos. Commit: pendiente.
- [x] T3 (S2, route: inline): cron local `*/15 * * * *` instalado y primera muestra real tomada: `load1=23.20`, `cores=12`, `job_cores=30.79`, `jobs=1`, swap counters presentes. El veredicto final no se emite en esta sesión: <48 h de datos. Commit: n/a (fuera de repo).
- [ ] T4 (S3/S4, route: inline — BLOCKED): watcher de costo con topic ntfy minted y limpieza del baseline stale; timings de API queue/setup/step. Nuevo hallazgo: `mise run gt:agent -- run jobs 1231` devuelve `Gitea returned an invalid JSON response` y `run list` dio 503 de gateway — el bloqueo no es solo auth, también es endpoint. Requiere decisión de destino/credencial para el watcher. Commit: pendiente.
- [ ] T5 (S1, route: inline): gates locales, PR con el sampler y sus tests. No mergear sin token fresco. Commit: pendiente.

## Criterio de no-regresión

- No se toca `apps/forgejo-runner/base/helm-release.yaml` hasta que el veredicto sea `GO`.
- El sampler es report-only: no escribe en cluster, no manda a ntfy, no modifica el estado del watcher de costo.
- Ninguna credencial nueva, ningún bucket, ningún proveedor externo sin autorización explícita.

## Log

- L1 (request verbatim): "limpiá, y segui despues con 2 y 3"
- L2 (2026-11-19, limpieza previa): lane `perf/ci-docs-path-gate` retirada con `wt remove --foreground` (guard confirmó merge), marker clear sin marker. Fast lane de docs ya en `main` vía PR #726.
- L3 (2026-11-19, decisión): se instrumenta primero y se fija el criterio de verdict antes de observar; subir capacity sin esa ventana sería repetir `d22f5ac6f`. El item 3 queda bloqueado por destino/credencial, no por falta de código.
- L4 (2026-11-19, evidencia): RED observado con 5 tests falliendo por script ausente; GREEN con 5/5 tras implementar. Cron instalado en el crontab de `aner` (`*/15`), backup automático en `~/.cache/crontab/crontab.bak`. Primera muestra real `load1=23.20` sobre 12 cores — consistente con el revert previo y con el SIGNO de que hoy no hay headroom para capacity 3. `gt run jobs 1231 -R forgejo_admin/athanor` → `Gitea returned an invalid JSON response`; `run list` → 503 de gateway; no se insiste: el bloqueo de timings es de endpoint/auth, no de voluntad.
