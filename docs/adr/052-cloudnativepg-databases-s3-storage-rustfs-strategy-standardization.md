# ADR-052: Zero-Trust eBPF Network Security Contract for CNPG Database S3 Backups

* **Status:** Accepted
* **Context:** Securing cross-namespace and workload-to-workload data-plane traffic between CloudNative-PG (CNPG) database backup routines and the central RustFS S3 storage object store within the `athanor` cluster.
* **Author:** Aner

## Context & Problem Statement
With the deprecation of blanket intra-namespace communication policies in favor of strict, granular eBPF-based enforcement via Cilium, database instances (such as `forgejo-db`) require explicit network authorization to push WAL archives and database snapshots to the central RustFS object storage service. 

I needed an architecture that:
1. Avoids redundant, duplicated S3 egress rules embedded within every individual database-level `CiliumNetworkPolicy`.
2. Enforces the principle of least privilege, preventing non-storage workloads (such as web frontend server pods) within the same namespace from communicating directly with the storage backend on port `9000`.
3. Scales cleanly to accommodate future backup mechanisms, cron jobs, or auxiliary data-plane workloads without requiring structural rewrites of cluster-wide security baselines.

## Decision Drivers
* **Separation of Concerns:** Decoupling software identity labels (e.g., `athanor.io/db-engine: postgresql`) from capability requirements.
* **Two-Layer Security Boundary:** Combining macro-level namespace scoping (`athanor.io/s3-client: "true"`) with micro-level pod capability flags (`athanor.io/requires-s3: "true"`).
* **Automated Propagation:** Utilizing CNPG's `inheritedMetadata` feature to ensure operator-managed stateful pods automatically inherit required security labels without relying on Kustomize rendering limitations.

## Considered Options
1. **Granular Local Egress Rules:** Embedding explicit port `9000` egress rules inside every workload's local `CiliumNetworkPolicy`. *(Rejected: High maintenance overhead, repetitive boilerplate).*
2. **Namespace-Wide Global CCNP Contract:** Granting any pod within an `s3-client` namespace full egress access to RustFS. *(Rejected: Violates least privilege by exposing storage to web-tier and application-tier pods).*
3. **Capability-Based Two-Layer CCNP Contract:** Enforcing both a namespace-level boundary and a pod-level capability label (`athanor.io/requires-s3: "true"`) injected via workload configuration or operator metadata inheritance. *(Chosen)*

## Decision Outcome
I adopted the **Capability-Based Two-Layer CCNP Contract** pattern. 

### Implementation Details
* **Storage Client Namespace Scope:** Namespaces containing workloads requiring S3 access are labeled with `athanor.io/s3-client: "true"`.
* **Pod Capability Flag:** CNPG database manifests inject `athanor.io/requires-s3: "true"` directly into operator-managed pods via `spec.inheritedMetadata.labels`.
* **Clusterwide Network Policies (`CCNP`):** 
  * `ccnp-rustfs-s3-egress-contract` matches pods meeting both label criteria and permits outbound TCP traffic to RustFS on port `9000`.
  * `ccnp-rustfs-s3-ingress-contract` authorizes RustFS to accept inbound S3 traffic exclusively from verified capability-matching client pods.

## Consequences
* **Positive:** Strict micro-segmentation at the eBPF layer prevents web application pods from directly hitting object storage. Centralized policies eliminate rule duplication across database manifests.
* **Negative / Trade-offs:** Any future non-database workload (e.g., standalone backup cronjobs) requiring S3 storage must explicitly declare the `athanor.io/requires-s3: "true"` label to bypass the drop engine.
