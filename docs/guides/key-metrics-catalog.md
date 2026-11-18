# Key-Metrics Catalog (Recorded Alerts & Rules Inventory)

- **Status:** inventory 2026-10-29 (ODD `odd/tasks/observability-rationale.md` T2).
- **Honesty rule:** this catalog lists what EXISTS. **SLOs are ABSENT** —
  no burn-rate, error-budget, or SLO content exists anywhere in-repo (only a
  p99 mention inside the sampling rationale,
  `docs/guides/logging-tracing-convention.md:107-108`). Do not read this
  catalog as an SLO statement.

## Metrics plane (self-monitoring)

| File | Alerts | Watches |
|---|---|---|
| `infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/victoriametrics-self-rule.yaml` | 7 | DB down, queue drops, engine down (each layer watches the one below) |
| `infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/synthetic-probe-rule.yaml` | 18 | blackbox probe failures per target |
| `infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/platform-substrate-rule.yaml` | 11 | node/kubelet/substrate health |
| `infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/plane-coverage-rule.yaml` | 7 | scrape-coverage gaps (absent-target arms) |
| `infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/llm-usage-rules.yaml` | 5 | model/API spend guardrails |
| `infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/heartbeat-watchdog-rule.yaml` | 1 | deadman switch (absence semantics) |

## Logs (VictoriaLogs)

| File | Alerts | Watches |
|---|---|---|
| `apps/observability/victorialogs/base/observability/alerts-rules.yaml` | 2 (`VictoriaLogsDown`, `VictoriaLogsProbeFailed`) | reachability (absent-arm) + blackbox probe |

## Traces (VictoriaTraces)

| File | Alerts | Watches |
|---|---|---|
| `apps/observability/victoriatraces/base/observability/alerts-rules.yaml` | 2 (`VictoriaTracesDown`, `VictoriaTracesProbeFailed`) | reachability (absent-arm) + blackbox probe |

## Soak judges (not yet rules — verdict 2026-11-02)

- `rate(vt_rows_dropped_total[5m])==0` sustained; RSS + disk sized from 48h
  measurement; TraceQL checklist; Grafana dual-datasource compare. If the
  verdict keeps VT, the drops-rate judge SHOULD become a permanent rule —
  tracked as a T3 gap owner item, not done here.

## Explicitly NOT in this catalog

- **SLOs / error budgets / burn rates:** ABSENT (no owner yet — T3).
- **Per-workload golden signals:** ABSENT by design today (convention makes
  dashboards author-owned; no provisioned per-workload dashboards exist).
- **OTel collector pipeline metrics** (`otelcol_*`, `vmagent_remotewrite_queue_*`):
  referenced in `no-telemetry.md` but NOT inventoried here — no recorded
  threshold exists; inventing one would violate the honesty rule.
