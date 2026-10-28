# ADR-024: Consolidation of Monitoring Infrastructure via Unified Observability Namespace and Macro-Zone Layout

## Status
**Superseded by:** [ADR-094](094-observability-namespace-topology.md)

## Context
As the **athanor** cluster matures into a production-grade GitOps system driven by FluxCD, directory layout and namespace architectures require structural symmetry. Historically, infrastructure operators were deployed in a flat hierarchy under `infrastructure/controllers/`, threatening to cause namespace fragmentation and configuration bloat as the toolchain scales.

The metrics, logging, and alerting engine stack features highly coupled, multi-tenant components: **VictoriaMetrics**, **Grafana**, **Node-Exporter**, and **Ntfy**.

Isolating every standalone component into distinct namespaces (e.g., `namespace: victoriametrics`) introduces the following architectural friction:
1. **Namespace Fragmentation:** Managing separate namespace cycles for tightly coupled applications increases Kubernetes API server object overhead.
2. **Network Perimeter Proliferation:** Cross-namespace communication requires highly complex, explicit `CiliumNetworkPolicy` routing schemas rather than clean, cluster-local service discovery.
3. **Cognitive Disconnect:** A mismatch between the directory structure in `infrastructure/configs/` (which uses a 4-area macro-zone layout) and `infrastructure/controllers/` creates friction during debugging and maintenance tasks.

## Decision
All present and future core monitoring, logging, tracing, and alerting tools will be **consolidated inside a unified `observability` namespace**, and the controller directory layout will mirror the core 4-area taxonomy.

1. Create a singular `observability` namespace manifest assigned to the `infra` network zone.
2. Implement structural directory symmetry by organizing `infrastructure/controllers/` into four macro-zones: `network/`, `storage/`, `security/`, and `observability/`.
3. Pod Security Standards (PSS) will be enforced globally at the namespace boundary using decoupled variables to facilitate incremental hardening.

## Rationales

| Target Dimension | Why it is relevant | Senior Audit Question |
| :--- | :--- | :--- |
| **Structural Symmetry** | Reduces cognitive load by mirroring layouts between `configs/` and `controllers/`. | Can an operator guess exactly where a configuration file lives based on the controller layout? |
| **Micro-Perimeter Efficiency** | Consolidating components allows Grafana to scrape VictoriaMetrics via local, secure internal URLs. | Are we wasting network cycles managing cross-namespace routing policies for a single stack? |
| **Decoupled PSS Validation** | Namespace-level enforcement controls general workloads, while explicit Pod-level RBAC satisfies high-privilege DaemonSets like `node-exporter`. | Does the entire logging architecture need `privileged` status just because a single node daemon requires host system access? |

## Consequences

### Positive
* **Cleaner Repository Hierarchy:** Eliminates the horizontal expansion of directories in the root infrastructure folder.
* **Streamlined Flux CD Execution:** Allows root Flux `Kustomization` manifests to sync entire architectural layers sequentially (e.g., initializing network/storage layers before monitoring layers).
* **Minimized Blast Radius:** Keeps monitoring dependencies securely isolated within an exclusive architectural perimeter.

### Negative / Risks
* **Refactoring Overhead:** Existing paths for `cilium`, `longhorn`, `cert-manager`, and `eso` must be safely moved into their corresponding macro-zone folders within the active feature branch.
* **Shared Scope Risk:** An accidental namespace-wide deletion or resource quota exhaustion could temporarily blind the entire telemetry stack simultaneously.

## Related ADRs

- **Superseded by:** [ADR-094](094-observability-namespace-topology.md) - the three namespaces and the corrected zone labels; the directory layout below stays.
- [ADR-016: Observability Strategy](016-observability-scrape-switching-strategy.md)
- [ADR-051: Monitoring Architecture for CloudNativePG Databases vs. Stateless Applications](051-monitoring-architecture-standardization-for-cloudnativepg-databases.md)
