# ADR-062: Observability Engines for Logs and Visualization (Loki + Grafana)

## Status

**Proposed**

- **Date:** 2026-10-05
- **Deciders:** Aner
- **Technical Domain:** Observability

## Context

Metrics are settled: VictoriaMetrics single-node pipeline (vmagent -> vmsingle -> vmalert -> vmalertmanager -> ntfy) is deployed and documented in `docs/guides/observability-stack.md`. Logs and traces are greenfield — zero engine deployed. Grafana is not deployed (`grafana.enabled: false` in the operator HelmRelease, only the `VMUser` datasource prepared in `apps/observability/grafana/`).

Three candidates were evaluated for logs (Loki, Quickwit, GreptimeDB) and two for visualization (Grafana, Perses). The forcing functions are single-node constraints (one host, Longhorn fragility, ~20Gi metrics volume, RustFS S3 available as backup target not primary store), Flux GitOps operability (mature Helm chart, declarative dashboards, minimal CRD churn), and hiring signal for a first junior DevOps role (reviewers expect Loki + Grafana on a CV).

Doubts recorded honestly: Quickwit benchmarks show 40x-11000x faster full-text search with up to 98% less query CPU than Loki, and GreptimeDB promises one binary for metrics + logs + traces. Perses is GitOps-native (dashboards as code) and CNCF. Dismissing technically superior search for a boring stack needed justification, not fashion.

Verification performed: Quickwit architecture requires 5 services (indexers, searchers, control plane, metastore, janitor) plus PostgreSQL metastore and S3 storage, with sizing guidance of 4GB RAM per indexer core (8GB minimum instances, 120GB disk for split cache) and 8GB RAM per searcher core against S3. Its own benchmark shows ~80% more ingest CPU than Loki. Quickwit remains Apache-2.0 (relicensed from AGPL after the Datadog acquisition of 2025-01-09, v0.9.0 shipped 2026-07-25) — license is not the rejection reason. Loki single-binary runs under 1GB with retention plus S3 backup, matching the existing `vmbackup` to `s3://athanor-backups` pattern.

## Decision

1. **Deploy Loki for logs.** Single-binary (monolithic) mode, short retention on Longhorn plus S3 backup to RustFS, LogQL as the query language. Label discipline (`app`, `namespace`) is mandatory because label-filtered queries are where Loki performs acceptably.
2. **Deploy Grafana for visualization.** Backed by the prepared `VMUser` datasource, dashboards shipped as ConfigMaps with the `grafana_dashboard` label for sidecar auto-import, following the `apps/observability/ntfy` workload mold (base/observability, networking, storage, security).
3. **Defer Quickwit, GreptimeDB, and Perses as evaluations with triggers — not rejections.** Revisit Quickwit when log volume or full-text search latency becomes the bottleneck despite label discipline. Revisit GreptimeDB when its Grafana datasource maturity and Flux examples match Loki's. Revisit Perses as a second UI after Grafana dashboards exist to export. One differentiated bet at a time: VictoriaMetrics is already that bet.
4. **Record the standard, not just the engines.** Every new observability workload follows the ntfy mold: namespace contract labels, Cilium policy, scrape/probe/rule files, S3 backup where stateful.
5. **The gate: Grafana does not land before the plane is green.** Grafana is deployed only when the metrics plane is demonstrably healthy - the collector writes, the TSDB answers, the rules evaluate, the alerts reach the sink - and only when the inventory (`tests/observability/expected-targets.yaml`) shows zero required job at `0/0`. A dashboard over a plane that silently collects nothing is a dashboard of gaps. The gate is mechanical, not a feeling: [ADR-092](092-absence-semantics-and-deadman-switch.md) and [ADR-093](093-metrics-data-lifecycle.md) are the plane's own acceptance criteria.

## Consequences

### Positive

- **Operable on one node:** two boring binaries instead of five services plus Postgres; fits the host that already struggles with Longhorn.
- **Hiring-visible:** Loki + Grafana is the expected junior DevOps signal; VictoriaMetrics stays as the performance-differentiated talking point without sacrificing compatibility (PromQL API).
- **Standard-forcing:** Grafana deployment locks the workload mold (datasource, dashboards-as-ConfigMaps, CNP, backup) that all future workloads reuse.
- **Honest deferral:** discarded engines keep re-entry triggers instead of becoming folklore.

### Negative / Trade-offs

- **Slower full-text search:** unfiltered Loki queries over long ranges stay a distributed grep; label discipline is load-bearing.
- **Heavier UI:** Grafana needs a backing database and more CVE tracking than Perses.
- **Two systems to run:** Loki + Grafana instead of one unified GreptimeDB binary; more manifests, more dashboards to maintain.

## Related ADRs

- **Related:** [ADR-016](016-observability-scrape-switching-strategy.md) (distributed scrape model), [ADR-024](024-switching-to-centralized-observability-namespace.md) (centralized namespace), [ADR-051](051-monitoring-architecture-standardization-for-cloudnativepg-databases.md) (per-workload scrape kinds), [ADR-060](060-observability-scrape-refinement.md) (refinement verdict), [ADR-029](029-sops-over-eso-openbao-for-alerting-path-observability.md) (alerting path secrets)
