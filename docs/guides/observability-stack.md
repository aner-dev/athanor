# Observability stack — the metrics and alert pipeline that actually runs

Central VictoriaMetrics pipeline on the `athanor` cluster: every workload and
control-plane component is scraped by a single `VMAgent`, stored in `VMSingle`,
evaluated by `VMAlert`, routed through `VMAlertmanager`, and delivered to your
phone via `ntfy`. This guide documents what is deployed — not generic
VictoriaMetrics theory (for that, see [VictoriaMetrics notes](victoriametrics-deployment.md)).

Log/trace conventions (retention, JSON preference, sampling, onboarding
checklist) live in the companion [logging and tracing
convention](logging-tracing-convention.md); this file tracks the deployed
stack state.

## Quick path

1. List the central engine: `kubectl get vmsingle,vmagent,vmalert,vmalertmanager -n victoriametrics`
2. Confirm collection is flowing: port-forward `vmsingle-athanor-metrics-db` on
   `:8428` and query `up{job="vmagent"}`. Grafana is deployed (see
   [Visualization](#visualization-grafana) for the live datasources).
3. Trace one alert end to end: `VMRule` (`athanor.io/rule: "true"`) →
   `central-vmalert` → `vmalertmanager` → ntfy topic (`athanor-critical`,
   `athanor-system`, `athanor-services`).

## How to verify the plane (do this before believing it)

```bash
# 1. the four components, and their real sizes
kubectl -n victoriametrics get pods
kubectl -n victoriametrics get vmsingle,vmagent,vmalert,vmalertmanager -o wide

# 2. the scrape objects that ACTUALLY exist (the operator generates some)
kubectl get vmservicescrape,vmpodscrape,vmnodescrape,vmprobe -A

# 3. every target and its state - "0/0" is a CONTRACT VIOLATION, not health
kubectl -n victoriametrics exec vmagent-vmagent-0 -c vmagent -- \
  wget -qO- http://127.0.0.1:8429/targets

# 4. the rules the engine actually loaded (selection is explicit)
kubectl -n victoriametrics exec vmalert-central-vmalert-0 -c vmalert -- \
  wget -qO- http://127.0.0.1:8080/api/v1/rules

# 5. the contracts, offline
./scripts/check-scrape-labels.sh    # discovery + inner binding
./scripts/check-vmrules.sh          # alerting contract

# 6. the watchdog - the pipeline asserting itself
./scripts/check-vm-heartbeat.sh
```

`0/0` means the scrape resolved **no** target: a wrong port name, or a
selector that matches nothing. It looks exactly like health and it is the
single most expensive misreading in this stack
([TIL](../til/2026-10-21-zero-of-zero-reads-as-health.md)). The inventory
of what must be scraped is
[`tests/observability/expected-targets.yaml`](../../tests/observability/expected-targets.yaml).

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
    NTFY[ntfy: critical / system / services / flux]
    FLUX[flux notification-controller<br/>GitOps lane]
    S3[(s3://athanor-backups/victoriametrics<br/>daily 03:00)]

    targets -->|pull 30s, label athanor.io/scrape-target| VMAGENT
    VMAGENT -->|remoteWrite| VMSINGLE
    VMALERT -->|query| VMSINGLE
    VMALERT -->|notify| VMAM
    VMAM -->|webhook| NTFY
    FLUX -->|generic Provider, direct POST| NTFY
    VMSINGLE -.->|vmbackup snapshot| S3
```

### Central engine

| Component | Manifest | Decision |
|---|---|---|
| Operator | `infrastructure/controllers/extended/observability/victoriametrics/base/helm-release.yaml` | OCI chart `victoria-metrics-k8s-stack`, **operator-only**: every sub-chart (vmsingle, vmagent, vmalert, alertmanager, grafana, exporters, kube-* targets) is disabled and each piece is managed as a manual CRD. Deliberate: the chart never owns what GitOps owns. |
| Storage `VMSingle` | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/databases/metrics-db-vmsingle.yaml` | `athanor-metrics-db`, image `v1.139.0` pinned, `20Gi` on `longhorn-strict-local`, `retentionPeriod: 3M`, `tier-1`. See storage rationale in [victoriametrics README](../../infrastructure/controllers/extended/observability/victoriametrics/README.md). |
| Collector `VMAgent` | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml` | Stateful with 2Gi persistent queue (survives DB restarts), `scrapeInterval: 30s`, discovery by label `athanor.io/scrape-target: {service,pod,node}`, `externalLabels: {cluster: athanor, datacenter: homelab}`. Single replica on purpose: on one node, 2+ replicas duplicate every sample (same rule as the operator's own `replicaCount: 1`). |
| Rules engine `VMAlert` | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-engine-vmalert.yaml` | Evaluates every 20s, picks up any `VMRule` labeled `athanor.io/rule: "true"` cluster-wide. Self-monitoring rules live in `infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/victoriametrics-self-rule.yaml` (DB down, queue drops, engine down — each layer watches the one below). |
| Router `VMAlertmanager` | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager.yaml` | Cluster-scoped hub, `selectAllByDefault`, 120h retention. Routing in `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml`. |
| Backup | `infrastructure/controllers/extended/observability/victoriametrics/base/storage/metrics-backup.yaml` | `CronJob` daily `0 3 * * *`: snapshot → `vmbackup` → `s3://athanor-backups/victoriametrics/` on RustFS. |

### Backup and the restore drill

The backup is a daily CronJob (`infrastructure/controllers/extended/observability/victoriametrics/base/storage/metrics-backup.yaml`) at 03:00:
it asks VMSingle for an instant snapshot, uploads it with `vmbackup` to
`s3://athanor-backups/victoriametrics/` and deletes the local snapshot
afterwards. The S3 credentials arrive as an opaque **config file**
(`victoriametrics-backup` / `RUSTFS_S3_CONFIG`), mounted into the pod and
passed with `-s3.configFile` - never as environment variables and never on
the command line. The pod carries `athanor.io/requires-s3: "true"`, the
pod-level half of the RustFS S3 contract, or the zero-trust baseline drops
the upload.

A backup is only a backup if it can be restored, so the drill is part of the
lifecycle ([ADR-093](../adr/093-metrics-data-lifecycle.md) §6):

```bash
# 1. the newest snapshot in the bucket (names only - never the content)
kubectl -n victoriametrics exec vm-backup-athanor-<job> -- \
  ls -1 /backup 2>/dev/null || mc ls athanor-backups/victoriametrics/

# 2. restore it into a SCRATCH path - never into the live data dir
kubectl -n victoriametrics run vmrestore-drill --rm -it --restart=Never \
  --image=victoriametrics/vmrestore:v1.139.0 -- \
  vmrestore -storageDataPath=/scratch/victoriametrics-restore \
            -snapshot=http://rustfs.rustfs.svc.cluster.local:9000/athanor-backups/victoriametrics/<snapshot>

# 3. verify the restored data answers a query
kubectl -n victoriametrics port-forward svc/vmsingle-athanor-metrics-db 8428:8428 &
curl -s 'http://127.0.0.1:8428/api/v1/query?query=count(up)'
```

**Measured RTO: PENDING.** The drill needs a snapshot to restore, and the
only snapshots that ever existed were made by a CronJob that could not
start (`CreateContainerConfigError`). The live plane must also be green -
the restore reads from the same TSDB the drill restores. Until the branch
lands on `main` and the CronJob completes once, the RTO is unmeasured and
this section stays a procedure, not a claim. The recorded RTO goes here,
with the date and the measured duration, the first time the drill runs.

### Alert routing (phone-worthy in seconds)

| Receiver | ntfy topic | Priority | Fires when |
|---|---|---|---|
| `ntfy-critical` | `athanor-critical` | 5 | `severity = critical` (engine down, queue dropping) |
| `ntfy-system` | `athanor-system` | 3 | `alertgroup =~ "infrastructure\|security\|networking\|storage"` |
| `ntfy-services` | `athanor-services` | 2 | `alertgroup = apps` (forgejo, linkding, …) |
| Flux Provider `ntfy` | `athanor-flux` | n/a (per-event) | Flux reconcile errors (independent lane) |

Grouping is `alertname, namespace, job` with `group_wait: 30s`,
`group_interval: 5m`, `repeat_interval: 12h` — pages once, then silence.

Readers of the four alert topics: the phone app (`phone`, `ro`) and the attended
agent lane (`agent-reader`, `ro`, report-only) — recipe and output contract in
[agent ntfy reader](agent-ntfy-reader.md).

### Flux GitOps alerts (independent lane)

The Flux `notification-controller` POSTs reconciliation errors straight to
`ntfy` through a `generic` Provider with a SOPS-provided Bearer header
(`infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/flux-ntfy-alerts.yaml:8-10`).
It does **not** go through VMAlertmanager: a Flux alert about a failed deploy
must survive a metrics-stack outage. One topic, `athanor-flux`, one error
Alert — the former `flux-info-alerts` was deleted because `eventSeverity:
info` forwards errors too and duplicated every error. The full rationale,
failure modes and troubleshooting order live in
[alerts pipeline](alerts-pipeline.md); topic/credential rules in
[ntfy topics and auth](../conventions/ntfy-topics-and-auth.md).

### Phone command intake (non-alert lane, T4)

| Topic | Producer (`wo`) | Subscriber (`ro`) | Purpose |
|---|---|---|---|
| `athanor-commands` | `phone-cmd` (phone ntfy app) | `zeroclaw-sub` (host) | phone→host commands; no alert flow, no Priority |

Not an alert receiver: nothing here fires from VMAlertmanager or Flux.
Reachability from tailnet (serve vehicle) is proven in T5; until then the
topic exists but the phone cannot publish to it.

### What is scraped

| Layer | Manifests | Decision |
|---|---|---|
| Control plane | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/scrapes/control-plane/cluster-services-scrape.yaml` | K3s bundles apiserver/scheduler/controller-manager in one process, so one aggregate scrape on `:6443` — per-component scrapes are omitted to avoid duplication. The file carries a `MIGRATION-TARGET: TALOS` note for the split. |
| Kubelets | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/scrapes/node/kubelet-scrapes.yaml` | Four `VMNodeScrape`s (`/metrics`, `/metrics/cadvisor`, `/metrics/resource`, `/metrics/probes`) with cardinality pruning (`rest_client_*`, `uid`, `id`, `name` dropped). |
| Self | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/scrapes/victoriametrics-self-service-scrape.yaml`, `.../observability/probes/*` | The stack scrapes and blackbox-probes itself via `blackbox-exporter` (`http_2xx`). |
| Per workload | `<app>/base/observability/` (`service-scrape.yaml`, `probe.yaml`, `rule.yaml`/`alerts-rules.yaml`) | Contract: any app opts in by dropping these three files with the `athanor.io/*` labels (see [label taxonomy](labels-taxonomy.md)). Live examples: `apps/forgejo`, `apps/linkding`, `apps/atuin`, `apps/coder`, `apps/observability/ntfy`. |

Scrape-kind hierarchy (`VMServiceScrape` by default, `VMProbe` for blackbox,
`VMNodeScrape` for hosts, `VMScrapeConfig` as escape hatch) is documented in
the [victoriametrics README](../../infrastructure/controllers/extended/observability/victoriametrics/README.md).

### Visualization (Grafana)

Grafana is deployed (adopted into Flux via PR #141, `apps/observability/grafana/`,
contract-backed `VMUser` credential via PR #149). Live datasources:

| Datasource | Backend | Status |
|---|---|---|
| VictoriaMetrics | `vmsingle-athanor-metrics-db:8428` | metrics default |
| VictoriaLogs | VL `:9428` (LogsQL + LogQL converter, plugin provisioned) | live |
| VictoriaTraces-Jaeger | VT `/select/jaeger` | **primary** (PR #152) |
| VictoriaTraces-Tempo | VT `/select/tempo` | **trial** pending the soak verdict |

### Logs + traces engines (live 2026-10-26)

| Component | Version | Decision |
|---|---|---|
| VictoriaLogs | chart `victoria-logs-single` **0.13.9** | Single-node, `longhorn-strict-local` 10Gi, retention 7d. No S3 hot path (PR #151). |
| OTel Collector agent | chart **0.177.0** / app **0.163.2** (vanilla contrib, not Alloy) | DaemonSet: `filelog` (container stdout, `app`/`namespace` attributes mandatory) → VL `:9428`; OTLP metrics → `vmsingle:8428`; traces → VT `:10428` (PRs #151/#152). |
| VictoriaTraces | chart `victoria-traces-single` **0.1.12** | Single-node, 10Gi, `-retentionPeriod=7d` + `-retention.maxDiskSpaceUsageBytes=10GiB`, OTLP `:10428`, **10% head sampling** from day one (PR #152). |

PSS outcomes: VL/VT run restricted (seccomp via values, `RuntimeDefault` —
PR #154); the otel-collector namespace went restricted → baseline (PR #154)
→ **privileged** (PR #156): hostPath log mounts (`/var/log/pods`) have no
chart values-key, baseline was proven insufficient live (`FailedCreate`:
hostPath volumes rejected under baseline), and node-exporter (same
host-reading class) sets the privileged precedent.

Soak: day-0 **2026-10-26** (merge `b4959e38`), verdict **2026-11-02** —
`sustained rate(vt_rows_dropped_total[5m])==0`, RSS/disk measured at 48h,
TraceQL checklist passes; any trigger falls back to Jaeger v2, then Tempo
([ADR-096](../adr/096-observability-logs-traces-victoria-stack.md), soak tracked in
`odd/tasks/victoriatraces.md` T5).

Explicitly OUT (post-live, not this slice): **Loki OFF** (rejected on
RAM/cardinality cost per ADR-096); central **gateway deferred** (agent-direct
+ head sampling; tail-sampling is a scope-proposal with evidence); VL/VT
**backup deferred with tracking** (`odd/tasks/victorialogs-backup-lane.md` —
upstream VL has no vmbackup path); trace→metrics/logs **correlations post-soak**
(verified-with-gaps, UNKNOWNs tracked).

### Per-app logs/traces pattern (live now)

What a workload does today to be observable beyond metrics
([ADR-096](../adr/096-observability-logs-traces-victoria-stack.md)):

- **Stdout only** — the vanilla-contrib OTel Collector agent (DaemonSet)
  tails container logs via `filelog`; no sidecars, no Promtail/Alloy.
- **Mandatory attributes** — every log record carries `app` and `namespace`
  (same label discipline as Loki needed, without Loki).
- **OTLP endpoints** — agents speak `:4317`/`:4318`; backends listen on
  `:9428` (VictoriaLogs), `:8428` (VMSingle), `:10428` (VictoriaTraces).
- **Traces sampled 10% head-based from day one** — chatty-span discipline
  is mandatory; no tail-sampling without a gateway proposal.
- **Grafana reads** — Jaeger datasource against `/select/jaeger` is primary;
  Tempo datasource is trial pending the soak verdict. Trace→metrics/logs
  correlation is verified-with-gaps (UNKNOWNs tracked, never silent).

Explicitly OUT (post-live, not this slice):

- Measured RSS/disk sizing (recorded at 48h post-merge, not before).
- TraceQL verdict (soak checklist decides Jaeger-primary vs Tempo-trial).
- `athanor.io/log-format` reserved→enforced flip (stays reserved-pending;
  zero live readers depend on it yet).
- RecurringJob backup design for VL/VT (per-day-partition copy documented
  as detach/attach flow; no CronJob exists yet).

### Architectural anchors

| Topic | Decision |
|---|---|
| Centralized namespace | [ADR-024](../adr/024-switching-to-centralized-observability-namespace.md) — one `victoriametrics` namespace for the whole pipeline. |
| Scrape switching | [ADR-016](../adr/016-observability-scrape-switching-strategy.md), refined by [ADR-060](../adr/060-observability-scrape-refinement.md). |
| Alerting path secrets | [ADR-029](../adr/029-sops-over-eso-openbao-for-alerting-path-observability.md) — why the alerting path uses SOPS. |
| CNPG monitoring | [ADR-051](../adr/051-monitoring-architecture-standardization-for-cloudnativepg-databases.md). |
| Logs + traces engines | [ADR-096](../adr/096-observability-logs-traces-victoria-stack.md) — VictoriaLogs + VictoriaTraces; partially supersedes ADR-062 §logs, Grafana half stays live. |

### Past drift — fixed in `be0de65` (history, not action)

Two stale service-DNS references survived the ADR-024 namespace rename
(`*.observability.svc` instead of `*.victoriametrics.svc`, plus a
`rustfs-service.rustfs-namespace.svc` endpoint instead of
`rustfs.rustfs.svc:9000`). Both were corrected by commit `be0de65` in
`alerts-engine-vmalert.yaml` and `infrastructure/controllers/extended/observability/victoriametrics/base/storage/metrics-backup.yaml`.

Current rule: the pipeline namespace is `victoriametrics`, and the RustFS
service is `rustfs.rustfs.svc:9000`. If you see `*.observability.svc` in a
manifest today, treat it as a new bug, not known drift.

## Checklist

- [ ] You can name the four central CRs and the namespace they live in.
- [ ] You can trace an alert from a `VMRule` to the ntfy topic on your phone.
- [ ] You know which three files a new app needs to opt into monitoring.
- [ ] You know which commit fixed the ADR-024 DNS drift and what the correct service DNS looks like today.
- [ ] You can name the live logs/traces versions and the soak verdict date (2026-11-02).

## Next step

Soak verdict **2026-11-02** decides VictoriaTraces (Jaeger-primary) vs the
Tempo-trial fallback (`odd/tasks/victoriatraces.md` T5); after the verdict,
capture 2–3 dashboard screenshots into `docs/media/` and link them from the
root README.
