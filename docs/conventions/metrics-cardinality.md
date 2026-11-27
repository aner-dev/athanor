# Metrics cardinality — budget, drop procedure, approval

**Status:** normative. Implements [ADR-093](../adr/093-metrics-data-lifecycle.md)
(§2 and §3) for the VictoriaMetrics plane.

**Applies to:** every scrape object that feeds the plane
(`infrastructure/controllers/extended/observability/victoriametrics/**`
and the per-workload scrape objects under `apps/**` and
`infrastructure/controllers/**`).

## 1. The budget

| Budget | Value | Where it lives | Who enforces it |
|---|---|---|---|
| Active series ceiling | **50 000** | `vm_active_series` on VMSingle | `MetricsCardinalityCeiling` rule (warning, 15m) |
| Retention | **3 months** | `retentionPeriod` on the VMSingle | the VMSingle itself |
| Storage | 20Gi PVC, alert at **85%** | the VMSingle PVC | `MetricsStorageNearFull` rule (warning, 10m) |
| Backup | daily 03:00, RPO **24h**, alert at **25h** | the `vm-backup-athanor` CronJob | `MetricsBackupNeverSucceeded` / `MetricsBackupStale` / `MetricsBackupCronJobMissing` rules (critical, 15m) |

The series ceiling is a **memory** budget, not a vanity metric: VMSingle
keeps its index in RAM, and a 128Mi limit already OOM-killed it once
(2026-10-10). More series means a bigger index means a shorter time to the
next kill. 50 000 is the number this cluster can hold inside the budget
the VMSingle manifest requests (1536Mi request / 3Gi limit).

## 2. Where the number comes from

```bash
# current active series
kubectl -n victoriametrics exec vmsingle-athanor-metrics-db-0 -c vmsingle -- \
  wget -qO- 'http://127.0.0.1:8428/api/v1/query?query=vm_active_series'

# the ten worst offenders (label-heavy series)
kubectl -n victoriametrics exec vmsingle-athanor-metrics-db-0 -c vmsingle -- \
  wget -qO- 'http://127.0.0.1:8428/api/v1/query?query=topk(10,count by(__name__)({__name__!=""}))'
```

The second query is the one that finds the offender: a metric that carries
a high-cardinality label (`pod_uid`, `request_id`, `trace_id`, a full
path with an id in it) multiplies the series count by the number of values
that label takes.

## 3. The drop procedure

A drop is a **reviewed change**, in this order:

1. **Find the offender.** The query above. Write down the metric name, the
   scrape object that produces it and the label that multiplies it.
2. **Prefer dropping at the source.** Add a `metricRelabelConfigs` drop to
   the scrape object that carries the series, matching the exact metric
   name and, if the metric is useful in part, only the offending label:
   ```yaml
   metricRelabelConfigs:
     - action: labeldrop
       regex: "request_id"
     - action: drop
       sourceLabels: [__name__]
       regex: "some_expensive_metric"
   ```
   `labeldrop` before `drop`: dropping a label is cheaper for the operator
   than dropping the metric, and it keeps the signal.
3. **Never drop at the TSDB.** `vm_relabel_configs` on the VMSingle would
   hide the problem from the collector instead of fixing it, and the rule
   would keep reporting the series that no longer exist.
4. **Measure before and after.** Re-run the queries in §2 and record the
   delta in the pull request. A drop that does not measurably reduce
   `vm_active_series` is not the drop you meant to make.
5. **Approver.** The workload owner of the scrape object being changed
   approves. If the series comes from a third-party chart, the drop still
   goes in the scrape object - chart values are never patched (ADR-063,
   "chart-owned ports and labels are never renamed"; the same rule applies
   to chart-owned metric sets).
6. **Record it.** The PR body states: the metric, the series count before
   and after, the reason, and the approver.

## 4. What is NOT a drop

- **Do not raise the ceiling to make an alert go away.** The ceiling moves
  only with an ADR amendment and a sizing argument (memory budget, PVC
  size, node capacity).
- **Do not shorten retention to fix cardinality.** They are independent
  budgets; shortening retention deletes history, not series.
- **Do not add a second collector.** There is one writer (ADR-091); a
  second collector duplicates the series, not the truth.

## 5. The rules that watch the budget

| Rule | Expression | Severity | Source |
|---|---|---|---|
| `MetricsCardinalityCeiling` | `vm_active_series > 50000` | warning | `plane-coverage-rule.yaml` |
| `MetricsStorageNearFull` | `kubelet_volume_stats_used_bytes / kubelet_volume_stats_capacity_bytes > 0.85` | warning | `plane-coverage-rule.yaml` |
| `MetricsBackupNeverSucceeded` | `time() - kube_cronjob_created{...} > 90000` **unless** a `last_successful_time` series exists | critical | `plane-coverage-rule.yaml` |
| `MetricsBackupStale` | `time() - kube_cronjob_status_last_successful_time{...} > 90000` — **no `absent()` arm**: absence is the previous rule's job | critical | `plane-coverage-rule.yaml` |
| `MetricsBackupCronJobMissing` | `absent(kube_cronjob_created{...})` — deleting the CronJob must not mute the backup alerts | critical | `plane-coverage-rule.yaml` |
| `KubeStateMetricsDown` | `up{job="kube-state-metrics"} == 0 or absent(...)` | critical | `platform-substrate-rule.yaml` |

The storage and backup rules read kube-state-metrics series: while
`KubeStateMetricsDown` is firing, they are blind. That dependency is
deliberate and visible - the substrate rule is the one that says so.

## Related

- [ADR-093](../adr/093-metrics-data-lifecycle.md) — the decision this
  document implements.
- [ADR-092](../adr/092-absence-semantics-and-deadman-switch.md) — why the
  rules carry absent arms.
- [scrape-contract](scrape-contract.md) — the four layers a scrape object
  must satisfy.
- [verifier-registry](verifier-registry.md) — what each checker can and
  cannot prove about the budget.
