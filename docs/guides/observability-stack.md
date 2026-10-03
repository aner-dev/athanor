# Observability stack — the metrics and alert pipeline that actually runs

Central VictoriaMetrics pipeline on the `athanor` cluster: every workload and
control-plane component is scraped by a single `VMAgent`, stored in `VMSingle`,
evaluated by `VMAlert`, routed through `VMAlertmanager`, and delivered to your
phone via `ntfy`. This guide documents what is deployed — not generic
VictoriaMetrics theory (for that, see [VictoriaMetrics notes](victoriametrics-deployment.md)).

## Quick path

1. List the central engine: `kubectl get vmsingle,vmagent,vmalert,vmalertmanager -n victoriametrics`
2. Confirm collection is flowing: port-forward `vmsingle-athanor-metrics-db` on
   `:8428` and query `up{job="vmagent"}` (no Grafana is deployed yet — see
   [Next step](#next-step)).
3. Trace one alert end to end: `VMRule` (`athanor.io/rule: "true"`) →
   `central-vmalert` → `vmalertmanager` → ntfy topic (`athanor-critical`,
   `athanor-system`, `athanor-services`).

## Details

### Topology

```mermaid
flowchart LR
    subgraph targets[Scrape targets]
        APPS[apps: forgejo, linkding, atuin, coder, ntfy]
        CTRL[control plane: kube-apiserver, coredns, kubelet x4]
        EXP[exporters: node-exporter, blackbox-exporter]
    end
    VMAGENT[vmagent<br/>stateful, 2Gi queue]
    VMSINGLE[(vmsingle athanor-metrics-db<br/>20Gi, 3M retention)]
    VMALERT[central-vmalert<br/>eval 20s]
    VMAM[VMAlertmanager<br/>retention 120h]
    NTFY[ntfy: critical / system / services]
    S3[(s3://athanor-backups/victoriametrics<br/>daily 03:00)]

    targets -->|pull 30s, label athanor.io/scrape-target| VMAGENT
    VMAGENT -->|remoteWrite| VMSINGLE
    VMALERT -->|query| VMSINGLE
    VMALERT -->|notify| VMAM
    VMAM -->|webhook| NTFY
    VMSINGLE -.->|vmbackup snapshot| S3
```

### Central engine

| Component | Manifest | Decision |
|---|---|---|
| Operator | `infrastructure/controllers/extended/observability/victoriametrics/base/helm-release.yaml` | OCI chart `victoria-metrics-k8s-stack`, **operator-only**: every sub-chart (vmsingle, vmagent, vmalert, alertmanager, grafana, exporters, kube-* targets) is disabled and each piece is managed as a manual CRD. Deliberate: the chart never owns what GitOps owns. |
| Storage `VMSingle` | `.../observability/databases/metrics-db-vmsingle.yaml` | `athanor-metrics-db`, image `v1.139.0` pinned, `20Gi` on `longhorn-strict-local`, `retentionPeriod: 3M`, `tier-1`. See storage rationale in [victoriametrics README](../../infrastructure/controllers/extended/observability/victoriametrics/README.md). |
| Collector `VMAgent` | `.../observability/alerts/vmagent-metrics-collector.yaml` | Stateful with 2Gi persistent queue (survives DB restarts), `scrapeInterval: 30s`, discovery by label `athanor.io/scrape-target: {service,pod,node}`, `externalLabels: {cluster: athanor, datacenter: homelab}`. Single replica on purpose: on one node, 2+ replicas duplicate every sample (same rule as the operator's own `replicaCount: 1`). |
| Rules engine `VMAlert` | `.../observability/alerts/alerts-engine-vmalert.yaml` | Evaluates every 20s, picks up any `VMRule` labeled `athanor.io/rule: "true"` cluster-wide. Self-monitoring rules live in `.../observability/rules/victoriametrics-self-rule.yaml` (DB down, queue drops, engine down — each layer watches the one below). |
| Router `VMAlertmanager` | `.../observability/alerts/alerts-manager.yaml` | Cluster-scoped hub, `selectAllByDefault`, 120h retention. Routing in `.../observability/alerts/alerts-manager-ntfy.yaml`. |
| Backup | `.../storage/metrics-backup.yaml` | `CronJob` daily `0 3 * * *`: snapshot → `vmbackup` → `s3://athanor-backups/victoriametrics/` on RustFS. |

### Alert routing (phone-worthy in seconds)

| Receiver | ntfy topic | Priority | Fires when |
|---|---|---|---|
| `ntfy-critical` | `athanor-critical` | 5 | `severity = critical` (engine down, queue dropping) |
| `ntfy-system` | `athanor-system` | 3 | `alertgroup =~ "infrastructure\|security\|networking\|storage"` |
| `ntfy-services` | `athanor-services` | 2 | `alertgroup = apps` (forgejo, linkding, …) |

Grouping is `alertname, namespace, job` with `group_wait: 30s`,
`group_interval: 5m`, `repeat_interval: 12h` — pages once, then silence.

### What is scraped

| Layer | Manifests | Decision |
|---|---|---|
| Control plane | `.../observability/scrapes/control-plane/cluster-services-scrape.yaml` | K3s bundles apiserver/scheduler/controller-manager in one process, so one aggregate scrape on `:6443` — per-component scrapes are omitted to avoid duplication. The file carries a `MIGRATION-TARGET: TALOS` note for the split. |
| Kubelets | `.../observability/scrapes/node/kubelet-scrapes.yaml` | Four `VMNodeScrape`s (`/metrics`, `/metrics/cadvisor`, `/metrics/resource`, `/metrics/probes`) with cardinality pruning (`rest_client_*`, `uid`, `id`, `name` dropped). |
| Self | `.../observability/scrapes/victoriametrics-self-service-scrape.yaml`, `.../observability/probes/*` | The stack scrapes and blackbox-probes itself via `blackbox-exporter` (`http_2xx`). |
| Per workload | `<app>/base/observability/` (`service-scrape.yaml`, `probe.yaml`, `rule.yaml`/`alerts-rules.yaml`) | Contract: any app opts in by dropping these three files with the `athanor.io/*` labels (see [label taxonomy](labels-taxonomy.md)). Live examples: `apps/forgejo`, `apps/linkding`, `apps/atuin`, `apps/coder`, `apps/observability/ntfy`. |

Scrape-kind hierarchy (`VMServiceScrape` by default, `VMProbe` for blackbox,
`VMNodeScrape` for hosts, `VMScrapeConfig` as escape hatch) is documented in
the [victoriametrics README](../../infrastructure/controllers/extended/observability/victoriametrics/README.md).

### Architectural anchors

| Topic | Decision |
|---|---|
| Centralized namespace | [ADR-024](../adr/024-switching-to-centralized-observability-namespace.md) — one `victoriametrics` namespace for the whole pipeline. |
| Scrape switching | [ADR-016](../adr/016-observability-scrape-switching-strategy.md), refined by [ADR-060](../adr/060-observability-scrape-refinement.md). |
| Alerting path secrets | [ADR-029](../adr/029-sops-over-eso-openbao-for-alerting-path-observability.md) — why the alerting path uses SOPS. |
| CNPG monitoring | [ADR-051](../adr/051-monitoring-architecture-standardization-for-cloudnativepg-databases.md). |

### Known drift (verify before trusting)

Two stale service-DNS references survived the ADR-024 namespace rename. No
namespace named `observability` exists — the pipeline namespace is
`victoriametrics` — and the RustFS service is `rustfs.rustfs.svc` (as used by
`apps/observability/ntfy/base/server.yaml` and the bucket bootstrap job):

- `alerts-engine-vmalert.yaml`: datasource, `remoteWrite`, and notifier point
  at `*.observability.svc` (working reference: `vmagent-metrics-collector.yaml`
  uses `vmsingle-athanor-metrics-db.victoriametrics.svc:8428`).
- `storage/metrics-backup.yaml`: snapshot URLs use `*.observability.svc`, and
  the S3 endpoint uses `rustfs-service.rustfs-namespace.svc` instead of
  `rustfs.rustfs.svc:9000`.

Fix is queued for after the kube-linter worktree merges, so the correction is
linted together with everything else.

## Checklist

- [ ] You can name the four central CRs and the namespace they live in.
- [ ] You can trace an alert from a `VMRule` to the ntfy topic on your phone.
- [ ] You know which three files a new app needs to opt into monitoring.
- [ ] You know the two stale DNS references and why they are not fixed yet.

## Next step

Deploy Grafana (datasource already prepared as `VMUser` in
`infrastructure/configs/observability/grafana/`), capture 2–3 dashboard
screenshots into `docs/media/`, and link them from the root README.
