# Grafana Dashboards — Agentic Guide

- **Status:** decided 2026-11-10 (follows
  [new-workload-observability-standard](new-workload-observability-standard.md)
  lane 12 + Appendix A).
- **Vehicle (SSOT):** Appendix A of the standard — chart file-provisioning in
  `apps/observability/grafana/base/helm-release.yaml`, provider `default`
  serving `/var/lib/grafana/dashboards/default`. This file adds the
  authoring rules; it never duplicates the YAML.

## Where dashboards live

New dashboard = new key under `dashboards.default.<key>` in the Grafana
HelmRelease values, authored by the workload owner, in the same PR as the
workload. `uid` mandatory inside the JSON (stable, filename-safe — kiosk
URLs and the screenshot pipeline key off it). Panels reference the
datasource via `"datasource": {"type": "prometheus", "uid": "${datasource}"}`
— Grafana resolves `${datasource}` by datasource **name**. Never invent a
datasource UID.

## Panel authoring rules

1. One question per panel. If you cannot state it in one sentence, split it.
2. `legendFormat` carries identity labels (`task {{ci_task_id}}`), never raw
   internal series names alone.
3. Units match the signal: `short` for counts/cores gauges, `bytes` for
   memory, `s` for integrated CPU-time. A cores gauge and its integral are
   different panels — instantaneous vs honest total for short-lived jobs.
4. Time window default `now-6h` for job-scoped dashboards (jobs are
   short-lived; `now-24h` buries them).
5. No thresholds on panels without a measured baseline (a red line nobody
   earned is decoration that trains people to ignore red).

## Validation without a cluster

```bash
mise exec -- bash scripts/validate-kustomize.sh apps/observability/grafana
mise exec -- bash scripts/validate-kubeconform.sh apps/observability/grafana
bash scripts/validate-kubelinter.sh apps/observability/grafana
```

Render + schema + lint, all offline. A green lane here proves the objects;
only live queries prove the data (see mechanics doc for the L6 split).

## Worked example: ci-jobs (`uid: ci-jobs`)

Title "CI jobs — per-job CPU and memory", 5 panels:

| Panel | Expr | Answers |
|---|---|---|
| Jobs sampled now | `sum(forgejo_ci_sampler_jobs)` | jobs running right now (0 in idle = healthy) |
| Sampler heartbeat | `sum(forgejo_ci_sampler_heartbeat)` | is the sidecar alive (green = 1) |
| CPU cores per job (top 10) | `topk(10, forgejo_ci_job_cpu_cores)` | instantaneous cores; >1 = multi-core burn |
| Memory working set (top 10) | `topk(10, forgejo_ci_job_memory_working_set_bytes)` | cgroup usage minus inactive file cache |
| CPU-seconds per job (10m) | `sum by (ci_task_id) (integrate(forgejo_ci_job_cpu_cores[10m]))` | honest CPU-time of short-lived jobs |

## What NOT to do

- No UI-created dashboards (they drift from GitOps on the next reconcile).
- No ConfigMaps for dashboards (rejected vehicle — no consumer system).
- No datasource UID invention (use `${datasource}` by name).
- No alert-threshold lines on panels before the baseline exists (see the
  ci-job-metrics pilot: report-only first, thresholds only from measured p95).
