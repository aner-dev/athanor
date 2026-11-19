# VM-plane capacity inventory (snapshot)

> GENERATED — do not hand-edit. Regenerate with `./scripts/capacity-vm-inventory.sh`
> (use `--check` in CI to fail on drift). Source of truth is the manifests
> listed in the last column; fix numbers there, then re-run.
>
> Method pilot (T3, VM-plane only — no cluster-wide big-bang): manifest→checked-in-md
> has NO exact precedent in this repo (novel — adjacent only: kube-capacity as the
> closest live-CLI fit table, kube-resource-report as the closest generated-doc
> precedent but runtime-scrape; OpenCost/Kubecost TOO HEAVY for single-node, so
> static budget from docs/conventions/hardware-limits.md + manifest totals suffice).

Node budget (docs/conventions/hardware-limits.md): **8000m CPU / 28Gi memory**
available for workloads (12 threads − 4 reserved; 32GB − 4GB reserved).
Absolute caps: total requests ≤ 7000m CPU / 24Gi memory.

| Component | Replicas | Requests cpu / mem | Limits cpu / mem | Storage | Source manifest |
|-----------|----------|--------------------|------------------|---------|-----------------|
| operator | 1 | 100m / 256Mi | 500m / 512Mi | — | infrastructure/controllers/extended/observability/victoriametrics/base/helm-release.yaml |
| vmagent | 1 | 300m / 384Mi | 1000m / 1Gi | 2Gi PVC | infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml |
| vmsingle | 1 | 500m / 1536Mi | 2000m / 3Gi | 20Gi PVC | infrastructure/controllers/extended/observability/victoriametrics/base/observability/databases/metrics-db-vmsingle.yaml |
| vmalert | 1 | 100m / 256Mi | 500m / 512Mi | — | infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-engine-vmalert.yaml |
| vmalertmanager | 1 | 100m / 128Mi | 500m / 512Mi | 2Gi PVC | infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager.yaml |
| vmbackup (CronJob, scheduled — excluded from steady-state totals) | 0/1 | 100m / 128Mi | 500m / 512Mi | — | infrastructure/controllers/extended/observability/victoriametrics/base/storage/metrics-backup.yaml |

## Steady-state totals (vmbackup excluded — runs on schedule only)

- Requests: **1100m CPU / 2560Mi (2.50Gi)**
- Limits: **4500m CPU / 5632Mi (5.50Gi)**
- Storage claimed: **24Gi** (vmagent 2Gi + vmsingle 20Gi + vmalertmanager 2Gi)
- Headroom vs workload budget: **6900m CPU / 26112Mi (25.50Gi)** free
- Headroom vs absolute request caps: **5900m CPU / 22016Mi** free

## Fit note (see capacity-analyst skill for the worked answer)

Runner `capacity: 2 → 3` adds one concurrent job slot. Jobs run on the host via
the podman socket (outside the runner pod cgroup), so the pod delta is one extra
poll loop only — the plane totals above do not move; judge the fit against the
headroom line, not against VM-plane limits.
