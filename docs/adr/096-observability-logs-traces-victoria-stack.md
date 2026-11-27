# ADR-096: Observability Logs and Traces on the Victoria Stack

- **Status:** Proposed
- **Date:** 2026-10-26
- **Deciders:** Aner
- **Technical Domain:** Observability
- **Supersedes:** ADR-062 §logs (Loki choice); ADR-062 Grafana half stays live

## Context

Logs and traces were the last greenfield legs of the observability plane. Metrics are settled (VictoriaMetrics single-node pipeline per ADR-016/024/051) and Grafana is deployed with a contract-backed VMUser credential (PR #149, `grafana-admin` + `grafana-metrics` ExternalSecrets). Merges #151 (VictoriaLogs + vanilla-contrib OTel Collector agent) and #152 (VictoriaTraces + traces pipeline, 10% head sampling) are in on `forgejo/main` (`b4959e38`). This ADR records the engine verdicts so the research does not get re-litigated at soak-verdict time.

Research summary (2026-10-26, verified, not re-researched here): logs go to VictoriaLogs — local-disk-first, same idioms as the settled VM plane, official Grafana plugin, LogsQL plus a LogQL converter. Traces go to VictoriaTraces — dual Jaeger + Tempo API, disk-cap retention, v0.12.x active, no corruption signal. The Collector agent is vanilla contrib (one collector, no Grafana coupling); a central gateway is deferred to traces-need. The Tempo trial datasource in Grafana is marked trial pending the soak verdict.

One line per discarded alternative, with reason:

- **Loki** (ADR-062 §logs choice): rejected on RAM/cardinality cost — label-cardinality discipline is load-bearing on one node, and the settled VM plane already proves the Victoria idioms.
- **GreptimeDB**: trigger open — revisit when its Grafana datasource maturity and Flux parity match; logs are second-class there today.
- **Quickwit**: rejected as anti-single-node (5 services + PostgreSQL metastore + S3, 8GB-minimum sizing guidance).
- **Jaeger v2**: fallback (not rejection) — v1 EOL 2025-12-31, chart experimental, Badger needs TTL discipline; takes over only if the 7-day soak triggers.
- **Tempo**: fallback-2 — official 4–8GB is a starting point, not a minimum; trial datasource judges it.
- **OpenObserve**: rejected — trace visualization lives outside Grafana, splitting the one-UI rule.
- **Zipkin**: rejected — persistent storage needs Cassandra or Elasticsearch, both out.
- **Alloy** (collector): rejected — one collector only, no Grafana coupling; vanilla contrib wins.
- **Central gateway now**: deferred — agent-direct with head-based sampling; gateway is a scope-proposal with evidence, not a default.

## Decision

1. **Logs: VictoriaLogs, single-node.** `longhorn-strict-local` PVC 10Gi, retention 7d. No S3 hot path; backup design stays post-live (RecurringJob lane, not a vmbackup mirror — upstream VL has no vmbackup path).
2. **Traces: VictoriaTraces, single-node.** Chart `victoria-traces-single` 0.1.12, retention BOTH `-retentionPeriod=7d` AND `-retention.maxDiskSpaceUsageBytes=10GiB` (mutually exclusive with any percent-cap; never set both caps).
3. **Shipper: vanilla-contrib OTel Collector agent, DaemonSet.** Receivers `filelog` (container stdout, `app`/`namespace` attributes mandatory) + `otlp` (`:4317`/`:4318`); exporters `otlphttp` logs → VL (`:9428`) and metrics → VMSingle (`:8428`), traces → VT (`:10428`).
4. **Sampling: aggressive head-based 10% from day one.** Chatty-span discipline is mandatory — the Jaeger-Badger >5GiB lesson applies to every backend. No tail-sampling without a gateway proposal.
5. **Grafana: Jaeger datasource against `/select/jaeger` as primary; Tempo datasource as trial.** Dashboard standard goes to whichever passes the soak checklist. Trace→metrics/logs correlation: verify, and record UNKNOWNs as gaps with tracking, not silently.
6. **Soak judges (falsifiable, 7 days post-merge):** `rate(vt_rows_dropped_total[5m])==0` sustained; RSS + disk measured at 48h; TraceQL checklist passes. Any trigger (sustained drops without cause, TraceQL gaps blocking dashboards, restarts/OOM) falls back to Jaeger v2, then Tempo. No trigger in 7 days = VT stays, Jaeger archived as decision.

## Consequences

### Positive

- **One idiom across three signals:** VL/VT reuse the settled VM operability (local disk, Longhorn, CNP lanes, scrape/probe/rule mold) instead of three foreign binaries.
- **Single-node honest:** 10Gi-class volumes and head sampling fit the host; no 8GB-minimum search tier.
- **One UI:** Jaeger-primary plus Tempo-trial both render inside Grafana; no second console to maintain.
- **Honest fallback:** Jaeger v2 and Tempo stay named fallbacks with triggers instead of becoming folklore.

### Negative / Trade-offs

- **Soak-gated verdict:** VT is Proposed until the 7-day soak passes; dashboards built on the Jaeger API may need re-pointing if the fallback triggers.
- **Backup deferred:** per-day-partition copy is documented (detach/attach flow) but no CronJob/RecurringJob exists yet — homelab non-critical data, tracked post-live.
- **Sizing unmeasured:** RSS/disk numbers are recorded at 48h post-merge, not before; the 10Gi caps are ceilings, not measurements.

## Amendment 2026-11-26 — the filelog leg needs group 0, and this namespace is not restricted

The decision above did not change: VictoriaLogs plus a vanilla-contrib collector remains the
stack. What follows corrects two premises the implementation leaned on, both measured against the
live cluster rather than the chart.

1. **"filelog only needs world-read bits on `/var/log/pods`" was false.** The node's
   `/var/log/pods` is `drwxr-x--- root root` (0750): there are no world bits. With the collector
   running as `uid/gid 65532` the `file_log` receiver could not even traverse the directory, so it
   produced no records — and because it produced nothing, the exporter never attempted a send.
   That is why VictoriaLogs recorded **zero** insert requests on every path and held 0 rows for
   days while answering `200` with an empty body: a pipeline that produces nothing is
   indistinguishable from a working one in every dashboard. (A second, independent defect on the
   same leg: the exporter endpoint carried the full `/insert/opentelemetry/v1/logs` path that
   `otlphttp` appends `/v1/logs` to. Fixed separately.)

2. **The namespace is not "PSS restricted (namespaces enforce)".** `kubectl get ns otel-collector`
   reports `pod-security.kubernetes.io/enforce: privileged`. The comment in
   `apps/observability/otel-collector/base/helm-release.yaml` asserted restricted enforcement, so
   `runAsNonRoot` was treated as mandatory on a namespace that does not mandate it.

**Decision.** The collector keeps `runAsNonRoot: true` and `runAsUser: 65532` and gains
`supplementalGroups: [0]`, inheriting group read on the root-owned pod-log tree. Measured on
2026-11-26 with two throwaway pods mounting `/var/log/pods` read-only under the two contexts: without
the supplemental group the container reports `TRAVERSE: denied`; with it, it traverses and prints a
real container log line.

**Rejected alternatives.** `runAsUser: 0`: unnecessary once group read suffices, and it would give up
the strictest posture the platform still allows here. Accepting no logs: contradicts the requirement
that the observability plane be complete, and leaves every panel that shows log volume lying.

**Consequences.** The collector process can read anything readable by group 0 under the hostPaths it
mounts — `/var/log/pods` and `/var/log/containers`, both read-only. That is the intended blast
radius, and it is narrower than running as root. Proof by effect (rows landing in VictoriaLogs) is
recorded in `odd/tasks/simplex-observability.md` when the change reconciles.

## Related ADRs

- **Partially supersedes:** [ADR-062](062-observability-logs-visualization-engines.md) §logs only (Loki choice replaced by VictoriaLogs). ADR-062 Context/Decision untouched; its Grafana half stays live.
- **Related:** [ADR-016](016-observability-scrape-switching-strategy.md) (distributed scrape model), [ADR-024](024-switching-to-centralized-observability-namespace.md) (centralized namespace), [ADR-051](051-monitoring-architecture-standardization-for-cloudnativepg-databases.md) (per-workload scrape kinds), [ADR-060](060-observability-scrape-refinement.md) (refinement verdict), [ADR-029](029-sops-over-eso-openbao-for-alerting-path-observability.md) (alerting path secrets).

## References

- VictoriaTraces single-node base manifests: `apps/observability/victoriatraces/` (chart 0.1.12, retention 7d + 10GiB cap, OTLP `:10428`).
- OTel Collector agent (vanilla contrib 0.163.2, chart 0.177.0, 10% head sampling): `apps/observability/otel-collector/`.
- Merges: PR #149 (grafana-admin-secret K1), PR #151 (VictoriaLogs + collector agent), PR #152 (VictoriaTraces + traces pipeline), all in `forgejo/main` at `b4959e38`.
- Soak plan and fallback triggers: `odd/tasks/victoriatraces.md` (T5/T6 open, soak pending).
