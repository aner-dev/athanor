# ADR-051: Monitoring Architecture for CloudNativePG Databases vs. Stateless Applications

- **Status:** Accepted
- **Date:** 2026-09-17
- **Deciders:** Platform Engineering
- **Technical Domain:** Observability (VictoriaMetrics), Networking (Cilium), Database Infrastructure (CloudNativePG)

## Context and Problem Statement
When integrating VictoriaMetrics (`vmagent`) with workloads across the cluster, a decision was required regarding whether to target workloads via direct Pod endpoints (`VMPodScrape`) or Kubernetes Service abstractions (`VMServiceScrape`).

Specifically for stateful database clusters managed by CloudNativePG (CNPG), using `VMServiceScrape` against read-write (`-rw`) or read-only (`-ro`) Services routes traffic through Service IPs. This abstraction abstracts away individual pod instances, which creates two critical issues:
1. **Incomplete Metric Telemetry:** Service load-balancing misses standby instances or single-replica setups, blinding observability into instance-specific replication lag, WAL receiver status, and node-level memory usage.
2. **Flapping Labels & Timeseries Fragmentation:** Failover events alter endpoint IPs behind Service selectors, breaking timeseries continuity and alerting rules.

A standardized, cluster-wide architecture is needed to govern how `vmagent` discovers and scrapes metrics without requiring continuous modifications to global Cilium Network Policies (`CCNP`).

## Decision Drivers
* Maintain complete, real-time visibility across all stateful database replicas (Primary and Standbys).
* Preserve policy immutability in Cilium (`ccnp-vmagent-egress` and `ccnp-metrics-target-ingress`).
* Avoid manual network policy updates whenever new database instances or custom exporters are deployed.
* Establish a clear separation of concerns between stateful database infrastructure and stateless HTTP applications.

## Considered Options
1. **Option 1 (Service-Level Scraping for All Workloads):** Standardize exclusively on `VMServiceScrape` using Kubernetes Service IPs for all cluster components, including CNPG.
2. **Option 2 (Hardcoded Port Egress Rules in Global CCNP):** Hardcode port `9187` in `ccnp-vmagent-egress` specifically for PostgreSQL targets.
3. **Option 3 (Decoupled Dual Scraping Model - Chosen):** Use direct Pod-level scraping on port `9187` for CNPG database instances via `inheritedMetadata` label propagation, while reserving `VMServiceScrape` for stateless HTTP application endpoints.

## Decision
Chosen Option: **Option 3**.

The cluster observability contract is divided into two distinct architectural tiers:

* **CNPG Database Infrastructure (Direct Pod Discovery):**
  * All CNPG `Cluster` manifests must propagate the label `athanor.io/scrape-target: "pod"` to all instance pods using `spec.inheritedMetadata.labels`.
  * `vmagent` scrapes each database pod directly on port `9187` via pod discovery, ensuring full visibility into both Primary and Standby instances.
  * Global Cilium network policies (`ccnp-vmagent-egress` and `ccnp-metrics-target-ingress`) remain untouched, using label selectors to grant network access dynamically.

* **Stateless Application Workloads (Service Endpoint Discovery):**
  * Application workloads (e.g., Forgejo, Traefik) use `VMServiceScrape` targeting Kubernetes Services (e.g., HTTP `/metrics` endpoints).

### Positive Consequences
* **Complete Observability:** Standby instances, WAL receiver statuses, and replication lag metrics are tracked reliably across failovers.
* **Zero Policy Drift:** Adding a new database instance automatically onboard it to the monitoring mesh via metadata propagation without modifying `ccnp-vmagent-egress`.
* **Clean Architecture:** Standardizes stateful data-plane scraping vs. stateless control-plane scraping across the cluster.

### Negative Consequences
* `vmagent` maintains egress permission to any port on pods carrying `athanor.io/scrape-target: "pod"`, relying on target-level ingress policies for port restrictions if tighter boundaries are required.

## Pros and Cons of the Options

### Option 1: Service-Level Scraping for All Workloads
* **Good:** Simple setup for stateless applications; uses standard Kubernetes Service discovery.
* **Bad:** Blind to standby database metrics; causes broken timeseries data and invalid replication alerts during CNPG failovers.

### Option 2: Hardcoded Port Egress Rules in Global CCNP
* **Good:** Restricts `vmagent` egress strictly to TCP port `9187` for database targets.
* **Bad:** High maintenance overhead; breaks custom database exporters (e.g., PgBouncer on `9127`) and requires editing global network policies whenever port requirements evolve.

### Option 3: Decoupled Dual Scraping Model
* **Good:** Guarantees 100% metric coverage for stateful database pods while keeping global network policies immutable.
* **Bad:** Requires maintaining distinct scraping patterns (`VMPodScrape` vs. `VMServiceScrape`) based on workload architecture.

## Related ADRs

- [ADR-016: Observability Strategy](016-observability-scrape-switching-strategy.md)
- [ADR-024: Consolidation of Monitoring Infrastructure via Unified Observability Namespace and Macro-Zone Layout](024-switching-to-centralized-observability-namespace.md)
- [ADR-042: Omission of `toPorts` Restrictions in Workload Telemetry Scraping Policies](042-vmagent-clusterwide-network-policy-standard.md)
- [ADR-060: Observability Scrape Refinement — Distributed Model Specialized per Workload Type](060-observability-scrape-refinement.md)

Both scrape labels coexist: `metrics.athanor.local/agent` selects scrape resources for ingestion by vmagent, while `athanor.io/scrape-target` marks pods for direct pod discovery.
