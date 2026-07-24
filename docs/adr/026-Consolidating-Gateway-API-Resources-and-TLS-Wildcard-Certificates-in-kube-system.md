# ADR 026: Consolidating Gateway API Resources and TLS Wildcard Certificates in `kube-system`

**Date:** 2026-07-22  
**Status:** Accepted  

## 1. Context and Problem Statement

Our GitOps-driven single-node cluster (**athanor**) leverages **Cilium** as the CNI and Gateway API implementation, **cert-manager** with an `mkcert` CA for internal PKI, and **FluxCD** for declarative state management.

During the configuration of the Cilium `Gateway` resources (`internal-gateway` and `public-gateway`) and the internal `*.athanor.local` wildcard `Certificate`, a structural decision arose regarding namespace placement. Originally, the `Certificate` was designated for the `cilium` namespace, while the `Gateway` resources resided in `kube-system`.

According to the Kubernetes Gateway API specification, a `Gateway` listener resolving `certificateRefs` evaluates target `Secret` resources within its own namespace by default. Cross-namespace secret references require explicit `ReferenceGrant` CRDs to bypass administrative boundaries. We need to decide whether to migrate the `Gateway` manifests to `cilium`, keep them in `kube-system` alongside the `Certificate`, or introduce cross-namespace grants.

## 2. Decision Drivers

* **K8s Gateway API Spec Compliance:** Avoid unnecessary cross-namespace secret referencing friction and explicit `ReferenceGrant` boilerplate where logical boundaries permit.
* **Control Plane Isolation:** Maintain a clean administrative perimeter for cluster-wide infrastructure components (Cilium Gateway controllers and root wildcard certificates).
* **GitOps Simplicity:** Minimize manifest complexity, resource duplication, and auxiliary CRDs inside the repository.
* **Consistency:** Ensure uniform location for cluster-level infrastructure workloads on our single-node k3s topology.

## 3. Considered Options

* **Option 1: Cross-Namespace References (`cilium` Secret -> `kube-system` Gateway):** Keep the `Certificate` in `cilium` and `Gateway` resources in `kube-system`, bridging them with a `ReferenceGrant` resource.
* **Option 2: Move `Gateway` Resources to `cilium` Namespace:** Consolidate both `Gateway` manifests and `Certificate` manifests inside the `cilium` namespace.
* **Option 3: Move `Certificate` to `kube-system` Namespace (Selected):** Place both `Gateway` resources and the `Certificate` manifest inside `kube-system`, serving as the unified cluster control plane namespace.

## 4. Decision Outcome

We will implement **Option 3: Move `Certificate` to `kube-system` Namespace**.

By housing both the Cilium `Gateway` resources and the `Certificate` resource generating `athanor-wildcard-cert-tls` inside `kube-system`, the Gateway listeners resolve the TLS secrets locally without introducing `ReferenceGrant` resources or cross-namespace permissions.

### Technical Implementation Details

* **Unified Namespace Scope:** `kube-system` serves as the primary boundary for core cluster-wide routing and TLS termination resources.
* **Gateway API Persona Decoupling:** The `Gateway` in `kube-system` uses `allowedRoutes.namespaces.from: All` (or `Selector`), permitting application `HTTPRoute` manifests residing in downstream namespaces (e.g., `rustfs`) to attach seamlessly to the central listeners.
* **Explicit Listener Configuration:** Listener TLS references explicitly define `Secret` kind and group attributes matching the cert-manager output.

## 5. Consequences

- **Positive:** Eliminates the requirement for additional `ReferenceGrant` manifests to share TLS secrets across namespace boundaries.
- **Positive:** Centralizes core ingress infrastructure and root certificates within the system control plane.
- **Negative:** Mixing custom cluster infrastructure secrets into `kube-system` requires disciplined RBAC access controls to prevent non-admin service accounts from reading sensitive certificates.
