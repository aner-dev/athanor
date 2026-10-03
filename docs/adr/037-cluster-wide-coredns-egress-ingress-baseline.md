# ADR 037: Cluster-Wide CoreDNS Egress Baseline via Clusterwide Network Policy

## Status
Accepted

## Context
In the **athanor** cluster, network security is governed by Cilium eBPF network policies following a default-deny Zero-Trust architecture. Historically, application manifests (`CiliumNetworkPolicy` / `cnp.yaml`) explicitly declared egress rules allowing UDP/TCP traffic on port 53 to CoreDNS (`k8s-app: kube-dns` in `kube-system`).

This approach introduced architectural friction:
1. **Rule Duplication and Verbosity:** Every application manifest required identical, boilerplate port 53 egress blocks, violating the DRY (Don't Repeat Yourself) principle across the repository.
2. **Deployment Fragility:** Missing a port 53 egress rule in an application `CNP` instantly broke pod boot-up sequences, liveness/readiness probes, and internal service discovery.
3. **Operational Overhead:** Maintaining baseline network plumbing within local workload policies diluted the visibility of actual application-layer egress rules (such as database access or external API communication).

## Decision
Establish a **cluster-wide baseline policy** (`CiliumClusterwideNetworkPolicy` / `ccnp-global-zero-trust-baseline.yaml`) that globally permits egress traffic on port 53 (UDP/TCP) from all cluster workloads to CoreDNS.

1. Enforce global port 53 egress to `k8s-app: kube-dns` in `kube-system` using an empty endpoint selector (`endpointSelector: {}`) within the `CiliumClusterwideNetworkPolicy`.
2. Prune all redundant port 53 CoreDNS egress blocks from individual workload `CiliumNetworkPolicy` (`cnp.yaml`) manifests across all namespaces.
3. Keep workload-level `CNP` manifests strictly scoped to domain-specific ingress/egress requirements (e.g., Kubernetes API server egress, database connections, and ingress routing).

## Rationale

| Target Dimension | Why it is relevant | Senior Audit Question |
| :--- | :--- | :--- |
| **Separation of Concerns** | Differentiates global network plumbing from application-specific data paths. | Should an application developer need to explicitly allow DNS just to connect to a local database? |
| **DRY Policy Maintenance** | Centralizes baseline DNS ingress/egress rules into a single global manifest. | Why maintain hundreds of identical port 53 YAML blocks across distinct application directories? |
| **Zero-Trust Integrity** | DNS resolution (port 53) is a lookup mechanism, not an unvetted data path. | Does blocking DNS lookups add real security if data-plane egress is already restricted by FQDN and IP rules? |

## Consequences

### Positive
* **Streamlined Workload Manifests:** Application `CiliumNetworkPolicy` files remain concise, readable, and focused exclusively on functional application dependencies.
* **Resilient Service Discovery:** Eliminates pod crash loops caused by forgotten DNS egress declarations during initial deployment or refactoring.
* **Centralized Policy Governance:** Changes to cluster-wide baseline networking (such as DNS port or selector adjustments) require editing a single file in the networking directory.

### Negative / Risks
* **Potential Information Disclosure via DNS:** Any pod in the cluster can resolve internal cluster DNS records (`*.svc.cluster.local`), even if eBPF drops the subsequent TCP/UDP data traffic to those services.
* **Single Point of Policy Failure:** Misconfiguring or deleting the global `CiliumClusterwideNetworkPolicy` manifest impacts DNS resolution across the entire cluster simultaneously.

## Related ADRs

- [ADR-044](044-cilium-network-policy-configuration-decoupling.md) (Accepted) — owns the control-plane policy-ownership axis (which dedicated `CCNP` manifest governs the CoreDNS server policy and the `kube-system` / `cilium-spire` decoupling); this record owns only the data-plane DNS lookup baseline (cluster-wide port 53 egress to `kube-dns` consumed by all workloads).
