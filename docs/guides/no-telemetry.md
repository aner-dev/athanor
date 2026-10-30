# No Telemetry — Unified Troubleshooting Page

- **Scope:** logs, metrics, and traces not arriving in Grafana / VL / VT.
- **Agent checklist:** [`.agents/skills/observability/SKILL.md`](../../.agents/skills/observability/SKILL.md)
  — agents follow the skill, humans follow this page. Same pipeline order.
- **Redaction rule** ([secret-management §6](homelab-secret-management.md#6-operating-rule-never-dereference-a-live-secret)):
  name Secrets, never dereference `.data`. Every command below is value-safe.

## Pipeline order (prove hop-by-hop, never skip ahead)

1. **Edge (app):** pod Running? stdout flowing? (`kubectl -n <ns> get pods`,
   `kubectl -n <ns> logs <pod> --tail=5` — log *content* is workload data,
   not secret material; stop if the log itself prints credentials and rotate).
2. **Collector agent:** DaemonSet pod Ready on that node?
   `kubectl -n otel-collector get pods -o wide`. Config hopeless? Compare
   against git (`apps/observability/otel-collector/base/`), never edit live.
3. **Backends:** VL `:9428`, VMSingle `:8428`, VT `:10428` reachable?
   Start with the per-engine `Down` / `ProbeFailed` alerts (see
   [key-metrics catalog](key-metrics-catalog.md)) — if the engine is down,
   the pipeline question answers itself.
4. **Grafana:** datasource healthy? (VM default, VL, VT-Jaeger primary,
   VT-Tempo trial — `apps/observability/grafana/base/helm-release.yaml:71-110`).
   Wrong or empty panel ≠ missing data: check the datasource first.

## Per-signal hop tables

### Logs (app → filelog → VL → Grafana VL datasource)

| Hop | Prove it | Common break |
|---|---|---|
| App stdout | `kubectl logs` shows lines | pod CrashLoop (not a pipeline bug) |
| filelog receiver | collector pod on same node Ready | node without collector (DaemonSet gap) |
| VL `:9428` | `VictoriaLogsDown` alert silent | VL PVC pressure (10Gi cap) |
| Grafana VL datasource | Explore → LogsQL `*` returns rows | plugin missing (PR #151 wired it) |

### Metrics (scrape → vmagent → VMSingle → Grafana)

| Hop | Prove it | Common break |
|---|---|---|
| Scrape target | `up{job="<job>"}` == 1 | missing `athanor.io/scrape-target` label |
| vmagent queue | `vmagent_remotewrite_queue_*` (see catalog) | DB restart backlog (2Gi queue) |
| VMSingle | `VmSingleDown`-class self-rule silent | 20Gi / 3M retention pressure |
| Grafana default datasource | any `count(up)` answers | datasource UID drift |

### Traces (SDK → OTLP → sampler → VT → Grafana Jaeger/Tempo)

| Hop | Prove it | Common break |
|---|---|---|
| SDK export | app emits OTLP to `:4317`/`:4318` | SDK missing (traces are **opt-in** — absence may be by design, see convention) |
| 10% sampler | 1-in-10 spans in VT | low-traffic service looks empty (override exists for debug) |
| VT `:10428` | `VictoriaTracesDown` silent + `rate(vt_rows_dropped_total[5m])==0` | soak-gated engine (verdict 2026-11-02) |
| Grafana Jaeger primary | Jaeger datasource answers | Tempo-trial confusion (trial ≠ primary until soak passes) |

## When to stop and ask

- Any hop needs a **live edit** (not git-first): stop, record, ask (ask-on-risk).
- A `Secret` / `ExternalSecret` looks involved: check `Ready` /
  `SecretSynced` conditions only — never print values.
- The engine itself is down: fix the engine (its alerts-rules file owns the
  procedure), not the pipeline.
- RustFS OTLP: integration **deferred** to its own ODD (prior ODD L8/L9) —
  absence there is decided, not broken.
