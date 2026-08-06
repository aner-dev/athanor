# ADR 038: Scope Isolation and Namespace Strategy for HelmRelease Resources versus Source CRDs

## Status
Accepted

## Context
In the **athanor** cluster, GitOps deployments are orchestrated via FluxCD. Flux introduces a strict decoupling between **Source** definitions (`HelmRepository`, `OCIRepository`, `GitRepository`) and **Workload Execution** definitions (`HelmRelease`, `Kustomization`). 

Initially, architectural considerations were raised regarding whether all Flux resources—both sources and releases—should be centralized within the `flux-system` namespace, or whether `HelmRelease` resources should be collocated within their respective target operational namespaces.

Centralizing all `HelmRelease` manifests inside `flux-system` alongside source CRDs creates the following architectural friction:
1. **Namespace Scope Pollution:** Conflating infrastructure controller definitions with application execution directives inside `flux-system` degrades administrative visibility.
2. **RBAC and Multi-Tenancy Boundary Erosion:** Placing all `HelmRelease` objects in `flux-system` forces service accounts to operate with broad cluster-admin scopes rather than tightly bounded namespace permissions.
3. **Lifecycle Misalignment:** Source manifests represent shared infrastructure endpoints (e.g., pulling charts from Bitnami or Codeberg OCI registries), whereas `HelmRelease` manifests represent the active lifecycle and state of specific workloads (e.g., VictoriaMetrics, Cert-Manager).

## Decision
Separate the location of **Source CRDs** from **Workload HelmRelease CRDs** based on functional responsibility:

1. **Centralize Source CRDs in `flux-system`:** All `HelmRepository`, `OCIRepository`, and `GitRepository` manifests will be defined centrally within the `flux-system` namespace.
2. **Distribute `HelmRelease` CRDs to Target Namespaces:** All `HelmRelease` manifests must reside inside the namespace where the actual workload executes, using an explicit `spec.targetNamespace` matching the manifest `metadata.namespace`.
3. **Cross-Namespace Source Referencing:** `HelmRelease` resources must reference shared sources using cross-namespace references (`spec.chart.spec.sourceRef.namespace: flux-system`).

## Rationale

| Target Dimension | Why it is relevant | Senior Audit Question |
| :--- | :--- | :--- |
| **RBAC Perimeter Isolation** | Restricts `HelmRelease` reconciliation authority to individual workload namespaces. | Why give a tenant `HelmRelease` write access to `flux-system` just to manage its own application? |
| **Shared Source Deduplication** | Centralizing `HelmRepository` prevents duplicate chart fetching and reduces API server object clutter. | Why declare the same VictoriaMetrics Helm repository in three different namespaces? |
| **Clean Resource Garbage Collection** | Deleting a target namespace neatly cascades and deletes the associated `HelmRelease` object. | Will purging an application namespace clean up its Flux controller definitions completely? |

### Detailed Explanation: Why `HelmRelease` Is Not Centralized in `flux-system`

While source CRDs (`OCIRepository` and `HelmRepository`) act as global read-only assets fetched once by Flux, `HelmRelease` resources represent active state engines. Keeping `HelmRelease` objects inside target namespaces rather than `flux-system` provides three key benefits:

* **Least Privilege Execution:** Placing a `HelmRelease` in the `observability` namespace ensures that Flux reconciles the Helm chart using a `ServiceAccount` scoped specifically to `observability`. Placing all `HelmRelease` resources in `flux-system` would require a single, high-privilege service account to execute operations across all namespaces, widening the blast radius of potential misconfigurations.
* **Granular RBAC Policies:** Security policies can restrict developers or automated agents to managing `HelmRelease` objects only inside designated application namespaces, preventing unauthorized modifications to critical system components in `flux-system`.
* **Resource Ownership and Telemetry Alignment:** Tools like `kubectl`, Lens, or Cilium inspect namespaces as primary security and operational boundaries. Having the `HelmRelease` co-located with its deployed `Pods`, `Services`, and `ConfigMaps` makes troubleshooting and status checks (`kubectl get helmrelease -n observability`) intuitive and isolated.

## Consequences

### Positive
* **Strict Security Boundaries:** Implements true multi-tenancy controls across GitOps pipelines.
* **Shared Infrastructure Efficiency:** Eliminates duplicate source declarations by reusing centralized `HelmRepository` objects in `flux-system`.
* **Intuitive Namespace Lifecycle:** Namespace deletions automatically garbage-collect the corresponding `HelmRelease` resources without leaving orphan state objects in `flux-system`.

### Negative / Risks
* **Cross-Namespace Reference Requirement:** Every `HelmRelease` must explicitly configure `sourceRef.namespace: flux-system`, adding a minor syntax requirement to every release manifest.
* **ServiceAccount Impersonation Overhead:** Requires explicit configuration of `spec.serviceAccountName` inside `HelmRelease` definitions if strict cross-namespace service account impersonation is enforced.
