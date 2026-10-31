# ADR-105: Expose Embedded vmui, Defer vmanomaly

- **Status:** Accepted
- **Date:** 2026-10-30
- **Deciders:** Aner
- **Technical Domain:** Observability

## Context

One question — "are we lacking the VM UI?" — turned out to cover two different UIs with opposite ROI:

1. **vmui**, the general VictoriaMetrics explorer, ships embedded in the `VMSingle` binary at `:8428/vmui`. It exists today: `infrastructure/controllers/extended/observability/victoriametrics/base/observability/databases/metrics-db-vmsingle.yaml` runs the TSDB, and Grafana already queries that same endpoint (`apps/observability/grafana/base/helm-release.yaml:80` → `http://vmsingle-athanor-metrics-db.victoriametrics.svc.cluster.local:8428`). What is missing is exposure: the only observability `HTTPRoute` is `apps/observability/grafana/base/networking/route-http.yaml` (`grafana.homelab.local`). vmui is reachable only via port-forward.
2. **vmanomaly UI** (`:8490`, `preset: ui` playground for backtesting anomaly models) is an entirely separate component. Repository search returns zero hits for `vmanomaly`/`8490` in `infrastructure/` and `apps/observability/`; `schemas/operator.victoriametrics.com/` carries no anomaly schemas — the operator does not manage it. Deploying it means a new Python ML Deployment (server, Service, CNP lanes, route, resources, updates), and in production mode continuous reader queries plus a writer emitting `anomaly_score{for,model_alias,scheduler_alias,...}` cardinality back into VMSingle.

Binding constraints: single-node budget (Ryzen 5 5600GT, 32 GB; VMSingle already OOM'd at 128Mi and now sits at 1-2Gi per the sizing note in `metrics-db-vmsingle.yaml`), and an alert corpus of static-threshold business rules (`llm-usage-rules.yaml`: spend >$2/$5, quota==0, producer-stale>2h) where anomaly scores add noise, not signal — no demonstrated threshold fatigue anywhere in the current ruleset.

## Decision

1. **NO vmanomaly now — deferred, not rejected.** No Deployment, no writer, no dashboards, no alert rules. Revisit triggers (falsifiable): a metric shows threshold fatigue a static rule cannot separate across 2+ weeks of history. Then pilot with `preset: "ui"` and NO production writer — backtest in the playground before any writer, dashboards, or `anomaly_score`-based alerting are proposed.
2. **SÍ vmui — expose the embedded UI internal-only** (follow-up slice under this ADR, not this slice): one `HTTPRoute` on the internal gateway (hostname under `.athanor.local`, backend vmsingle `:8428`; precedent `hubble.athanor.local`) plus one CNP ingress lane (envoy → `:8428`; the grafana lane already exists). No new pod, image, storage, or secret.
3. This slice is docs-only (ADR + INDEX + task doc). The vmui route + CNP lane execute as the next slice, gated by kustomize render, L1→L4 touched-only, and base-integrity green.

## Consequences

### Positive

- vmui exposure costs ~10 lines of YAML and zero new workload for immediate ad-hoc MetricsQL debugging (alert triage, cardinality inspection) — complementing, not replacing, Grafana Explore.
- Deferring vmanomaly keeps the TSDB free of `anomaly_score` cardinality, the node free of an ML Deployment, and the alerting plane free of uncalibrated model-driven rules. Consistent with the ADR-096 one-UI rule (no second console to maintain without a proven need).
- Falsifiable revisit triggers prevent the deferral from becoming folklore: either a metric earns the pilot with evidence, or vmanomaly stays out.

### Negative / Trade-offs

- Seasonal/noisy infrastructure metrics (CPU steal, network throughput, disk latency — the `node-exporter` preset's home turf) keep their static thresholds until a fatigue case is demonstrated; a real unknown-unknown could pass unnoticed meanwhile. Accepted: no such pain exists in the current ruleset.
- vmui without auth in front is internal-only by gateway placement; any future external exposure needs an auth story (same deferred-OIDC shape as ADR-077 §7).

## Considered Options

- **Deploy vmanomaly now (`preset: ui` as a service):** rejected — real Deployment + route + policy + maintenance cost against zero demonstrated need; playground value does not clear the single-node budget bar today.
- **Deploy vmanomaly production (`default` / `node-exporter` presets):** rejected — adds continuous reader load plus writer cardinality and a full tuning loop (thresholds on `anomaly_score`, dashboards, alert rules) with no fatigue case to justify it.
- **Expose vmui externally:** rejected — no auth story yet; internal-only matches the Headplane precedent (ADR-077 §7).

## Related ADRs

- **Related:** [ADR-096](096-observability-logs-traces-victoria-stack.md) (Victoria-stack engines, one-UI rule, soak-gated verdicts — same deferral discipline applied here).
- **Related:** [ADR-062](062-observability-logs-visualization-engines.md) (Grafana half stays live; vmui complements it, replaces nothing).
- **Related:** [ADR-026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md) + [ADR-050](050-standardize-cilium-gateway-api-exposure-through-load-balancer-services.md) (gateway placement/exposure for the follow-up route).
- **Related:** [ADR-061](061-cilium-peer-selector-standard.md) + [ADR-081](081-cilium-selector-implementation-standard.md) (CNP lane shape for the follow-up lane).
- **Related:** [ADR-093](093-metrics-data-lifecycle.md) (retention/series-ceiling sizing — the budget vmanomaly writer cardinality would spend).
- **Related:** [ADR-091](091-single-writer-collection-and-target-resolution.md) (vmagent is the only collector; a vmanomaly writer would add a second writer path — another reason to defer).
- **Constrained by:** [ADR-087](087-base-integrity-is-machine-verified.md) (base integrity gate for the follow-up slice).

## References

- vmanomaly UI docs: <https://docs.victoriametrics.com/anomaly-detection/ui/> (UI mode, `:8490`, `preset: ui`, `server.use_reader_connection_settings`).
- Presets (ui / default / node-exporter) + dashboards + alert assets: <https://docs.victoriametrics.com/anomaly-detection/presets/>.
- Evidence: `rg vmanomaly|vmui|8490` → zero hits in `infrastructure/` + `apps/observability/` (2026-10-30); Grafana datasource `apps/observability/grafana/base/helm-release.yaml:80`; VMSingle `.../observability/databases/metrics-db-vmsingle.yaml`.
- Feature doc: `odd/tasks/vmui-vmanomaly-decision.md` (specs S1–S5, tasks T1–T5).
