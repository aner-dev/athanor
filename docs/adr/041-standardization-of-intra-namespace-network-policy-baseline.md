# ADR-041: Standardization of Intra-Namespace Network Policy Baseline and StorageClass Refactoring for OpenBao

- **Status:** Accepted
- **Date:** 2026-08-11
- **Deciders:** DevOps / Platform Engineering
- **Technical Domain:** Networking (Cilium), Security (OpenBao), Storage (Longhorn), GitOps

## Context and Problem Statement
During the deployment and lockdown of the `openbao` namespace in the `athanor` cluster, two architectural questions arose regarding networking and storage policies:
1. **Network Policy Granularity:** Enforcing micro-segmentation between helper workloads (e.g., `openbao-transit`, snapshot Jobs, CronJobs) and the core server inside the `openbao` namespace led to complex, high-maintenance Cilium policies.
2. **Storage Provisioning Strategy:** OpenBao performs application-level envelope encryption (AES-256-GCM) and runs on a single-node cluster (`athanor`). Creating a dedicated StorageClass or enabling CSI-level LUKS volume encryption (`encrypted: "true"`) added configuration bloat and unnecessary CPU write amplification without improving physical or logical security.

## Decision Drivers
* Standardize a repeatable **Standard Operating Procedure (SOP)** for intra-namespace Cilium Network Policies across the cluster.
* Prevent **StorageClass sprawl** and eliminate redundant configuration in GitOps manifests.
* Avoid **triple-layer encryption overhead** (OpenBao AES-256 $\rightarrow$ Longhorn LUKS $\rightarrow$ Host LUKS) on single-node hardware.
* Enforce **data retention** and **local NVMe write performance** for primary security state.

## Considered Options

### Networking
1. **Option 1 (Explicit Micro-Segmentation):** Define strict per-pod label matchers for all internal communication between `openbao`, `openbao-transit`, and backup jobs.
2. **Option 2 (Cluster Wildcard `ingress: [{}]`):** Unrestrict all ingress traffic entering the namespace.
3. **Option 3 (Intra-Namespace Full Mesh Baseline - Chosen):** Standardize a wildcard intra-namespace match rule (`io.kubernetes.pod.namespace: "openbao"`) that permits unrestricted communication between local pods while enforcing default-deny for external namespaces.

### Storage
1. **Option 1 (Create Dedicated Encrypted StorageClass):** Provision a new `longhorn-openbao-encrypted` StorageClass with `encrypted: "true"`.
2. **Option 2 (Refactor Existing `longhorn-strict-local` - Chosen):** Refactor the existing `longhorn-strict-local` StorageClass with NVMe write optimizations (`disableRevisionCounter: "true"`) and leverage `reclaimPolicy: Retain`.

## Decision Outcome
Chosen Options: **Networking Option 3** and **Storage Option 2**.

The **Intra-Namespace Full Mesh Baseline** is adopted as the global SOP for namespace-level network isolation. Furthermore, `longhorn-strict-local` is reused and refactored for OpenBao storage rather than provisioning additional StorageClasses.

### Positive Consequences
* **Standardized CNP SOP:** Establishes a predictable baseline template (`io.kubernetes.pod.namespace: "<namespace>"`) across all cluster namespaces, keeping Cilium policies concise and maintainable.
* **Default-Deny Enforced:** Immediately blocks unauthorized cross-namespace traffic upon policy creation without breaking local service interactions.
* **Elimination of Storage Sprawl:** Maintains a lean set of generic StorageClasses oriented around performance tiers rather than individual application names.
* **NVMe Write Optimization:** Setting `disableRevisionCounter: "true"` reduces IOPS overhead on fast local drives while avoiding redundant double-encryption.

### Negative Consequences
* Intra-namespace compromise allows horizontal movement within the same namespace boundary (mitigated by assigning distinct namespaces to different application domains).

## Pros and Cons of the Options

### Networking Options

#### Option 1: Explicit Micro-Segmentation
* **Good:** Granular isolation down to individual pod labels inside the namespace.
* **Bad:** High maintenance overhead; requires editing policies whenever helper containers or sidecars are introduced.

#### Option 2: Cluster Wildcard (`ingress: [{}]`)
* **Good:** Simple setup; never blocks any traffic.
* **Bad:** Severe security risk; completely removes network isolation and permits compromised external pods to reach OpenBao.

#### Option 3: Intra-Namespace Full Mesh Baseline
* **Good:** Balances operational simplicity with default-deny boundaries; aligns with standard Kubernetes soft multi-tenancy.
* **Bad:** Requires explicit additions for external egress (e.g., CoreDNS, S3 endpoints, API server).

### Storage Options

#### Option 1: Dedicated Encrypted StorageClass
* **Good:** Adds an extra layer of storage-level encryption.
* **Bad:** Incurs triple-layer encryption CPU tax; requires managing passphrase Kubernetes secrets for Longhorn; causes StorageClass bloat.

#### Option 2: Refactor `longhorn-strict-local`
* **Good:** Reuses existing profile; guarantees data preservation via `reclaimPolicy: Retain`; optimizes local NVMe performance.
* **Bad:** Requires understanding that StorageClass parameter edits apply to newly provisioned PVCs, while existing active PVs retain their initial parameters.
