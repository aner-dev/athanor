---
name: victoriametrics-ops
description: "Trigger: metrics, VictoriaMetrics, vmagent, vmsingle, vmalert, alertmanager, scrape, /targets, up{job}, cardinality, observability plane, 0/0 target, down rule, absent(). Read-only diagnosis of the homelab metrics plane: target census, rule contract, absence semantics, watchdog."
license: Apache-2.0
metadata:
  author: "aner"
  version: "1.0"
  status: active
  adr: "091, 092, 093"
  tags: "observability,victoriametrics,scrape,alerting"
---

# VictoriaMetrics Ops

## Activation Contract

Apply when diagnosing or reviewing the metrics plane: missing metrics, a
scrape that resolves nothing, an alert that never fires, cardinality
growth, backup freshness, or "is the plane healthy?". **Read-only.** This
skill never mutates the cluster and never writes a manifest; it reports.

Governing records: ADR-091 (one writer, four-layer target contract),
ADR-092 (absence semantics, watchdog), ADR-093 (data lifecycle).

## Hard Rules

- **Read-only.** `kubectl get`, `exec ... wget`, `port-forward`, read
  APIs. Never `apply`, `edit`, `patch`, `delete`, `scale`.
- **Never print a secret.** Name Secrets and keys; never dereference
  `.data`, never `custom-columns` a `.data` field. If a probe needs
  credentials, use the `VM_CURL_CONFIG` file pattern (a kubeconfig-style
  bearer file) - never inline a token in a command line.
- **`0/0` is a contract violation, not health.** It means the scrape
  resolved no target.
- **`up == 0` alone is a broken rule.** The absent arm
  (`absent(up{job="X"})`) is what sees a vanished target.
- **The inventory is the SSOT**
  (`tests/observability/expected-targets.yaml`): what must be scraped.
  The repo is NOT the source of truth for operator-generated objects -
  the cluster is.

## Plane map

| Piece | Where | Notes |
|---|---|---|
| Collector | `vmagent` (ns `victoriametrics`) | the ONLY collector; VMSingle does not scrape |
| TSDB | `vmsingle-athanor-metrics-db` (`:8428`) | retention 3M, 20Gi PVC |
| Rules | `vmalert-central-vmalert` (`:8080`) | loads only `athanor.io/rule: "true"` |
| Dispatch | `vmalertmanager-vmalertmanager` (`:9093`) | merges only `athanor.io/config: "true"` |
| Probe engine | `blackbox-exporter` (ns `blackbox-exporter`) | the synthetic lane |
| Host exporter | `node-exporter` (ns `node-exporter`, privileged PSS) | host metrics |
| Backup | CronJob `vm-backup-athanor` (03:00 daily) | → `s3://athanor-backups/victoriametrics/` |

Three namespaces, one `observability` zone (ADR-094). Engine namespace PSS
is `baseline`, the probe engine is `restricted`, the host exporter is
`privileged` - do not propose moving them into one.

## Probes (read-only)

```bash
# components
kubectl -n victoriametrics get pods
kubectl -n victoriametrics get vmsingle,vmagent,vmalert,vmalertmanager -o wide

# what the operator generated (repo is not the source of truth)
kubectl get vmservicescrape,vmpodscrape,vmnodescrape,vmprobe -A

# target census: every job, its state, its endpoint
kubectl -n victoriametrics exec vmagent-vmagent-0 -c vmagent -- \
  wget -qO- http://127.0.0.1:8429/targets

# loaded rules and their state
kubectl -n victoriametrics exec vmalert-central-vmalert-0 -c vmalert -- \
  wget -qO- http://127.0.0.1:8080/api/v1/rules

# active alerts in the dispatcher
kubectl -n victoriametrics exec vmalertmanager-vmalertmanager-0 -c vmalertmanager -- \
  wget -qO- http://127.0.0.1:9093/api/v2/alerts

# TSDB counters (active series, ingestion, queue)
kubectl -n victoriametrics exec vmsingle-athanor-metrics-db-0 -c vmsingle -- \
  wget -qO- 'http://127.0.0.1:8428/api/v1/query?query=vm_active_series'

# the whole contract, offline
./scripts/check-scrape-labels.sh
./scripts/check-vmrules.sh
./scripts/check-vm-heartbeat.sh
```

Read the counters, never the payload: `vm_active_series`,
`vm_persistentqueue_bytes_pending`, `vm_deduplicated_samples_total`.

## Diagnosis: the four layers

A target resolves only when all four agree. Check them in this order.

1. **Workload** - is the pod there? `kubectl get pods -n <ns>`. A pod that
   is not running produces no endpoint and no series.
2. **Service** - does the Service exist and does it carry the selector
   the workload has? `kubectl -n <ns> get svc -o wide`.
3. **Selector** - does the scrape's `spec.selector` match the Service's
   labels? Mismatch = zero targets, silently.
4. **Port name** - does the scrape name the port the chart PUBLISHES?
   Read the LIVE Service: `kubectl -n <ns> get svc <name> -o
   jsonpath='{.spec.ports[*].name}'`. A chart-owned port name is never
   renamed to fit a scrape - the scrape moves.

Then the absence question: is the job missing from `/targets` entirely
(`absent`), or present and failing (`up == 0`)? The two need different
answers: a missing job is a discovery/selector problem, a failing job is
a workload problem.

## Output Contract

Report, in this order:

1. **Verdict** per symptom: `OK | FAIL | UNKNOWN | N/A` (the vocabulary
   of `docs/conventions/scrape-contract.md`). UNKNOWN is not a softer OK.
2. **Evidence**: the command and its output, one line each, `file:line`
   or live output - never an assertion.
3. **The layer** that failed (workload / Service / selector / port name /
   rule / pipeline), with the fix location (`file:line`).
4. **What was NOT proven**: the blind spot of the probe you ran.

Never propose a rule change without naming the inventory job it covers,
and never call the plane green while a required job is at `0/0`.

## References

- `docs/conventions/scrape-contract.md` - the four layers, the verdict
  vocabulary, the UNKNOWN allowlist rule.
- `docs/conventions/verifier-registry.md` - what each checker can and
  cannot prove.
- `docs/conventions/metrics-cardinality.md` - the series budget and the
  drop procedure.
- `docs/guides/observability-stack.md` - the plane, the routing table, the
  restore drill.
- `docs/guides/alerts-pipeline.md` - the absence model, the watchdog, the
  witness.
- `docs/til/2026-10-21-zero-of-zero-reads-as-health.md` - why `0/0` lies.
