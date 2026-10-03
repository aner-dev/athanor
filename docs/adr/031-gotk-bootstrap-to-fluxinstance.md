# ADR 031: Deprecation of Legacy GOTK Bootstrap Artifacts in Favor of Declarative FluxInstance Operator Sync

* **Status:** Accepted
* **Date:** 2026-07-28
* **Deciders:** Infrastructure Maintainer
* **Technical Domain:** GitOps Architecture / FluxCD / Operator Pattern
* **Target Environment:** `athanor` Homelab Cluster (k3s Single-Node)

---

## Context & Problem Statement

Historically, FluxCD clusters bootstrapped via the imperative CLI generated two static operational manifests inside `clusters/<cluster_name>/flux-system/`:
1. **`gotk-components.yaml`**: The raw deployment manifests for Flux core controllers (`source-controller`, `kustomize-controller`, `helm-controller`, etc.).
2. **`gotk-sync.yaml`**: The initial `GitRepository` source and root `Kustomization` reconciliation resources.

With the adoption of the modern **Flux Operator** (`controlplaneio-fluxcd/flux-operator-bootstrap` OpenTofu module), controller life cycle management shifted to the `FluxInstance` Custom Resource (`kind: FluxInstance`). However, legacy artifacts (`gotk-components.yaml` and `gotk-sync.yaml`) lingered in `clusters/athanor/flux-system/`.

This co-existence caused critical architectural friction:
* **Controller Reconciliation Drift:** Both the Flux Operator and `gotk-components.yaml` attempted to reconcile the controller deployments, creating resource ownership conflicts.
* **Schema & Secret Misalignment:** Legacy sync configurations relied on static `pullSecrets` array parameters that do not conform to the strict OpenAPI decoding schema of `fluxcd.controlplane.io/v1` `FluxInstance` CRDs.
* **Redundant Manifest Overhead:** Keeping static CLI-generated manifests bypassed the declarative operator pattern and added maintenance overhead to Git history.

A clear decision is required to formally deprecate legacy GOTK artifacts and establish the `FluxInstance` `.spec.sync` declarative specification as the single source of truth for root synchronization.

---

## Decision Drivers

* **Single Source of Truth:** Eliminating dual-reconciliation conflicts between legacy CLI manifests and the Flux Operator.
* **Strict API Schema Alignment:** Adhering strictly to `fluxcd.controlplane.io/v1` CRD specs and avoiding schema validation errors (`unknown field spec.pullSecrets`).
* **Declarative Lifecycle Management:** Fully delegating root `GitRepository` and root `Kustomization` generation to the Flux Operator's runtime reconciliation loop.
* **Operational Simplicity:** Reducing static boilerplate code in `clusters/athanor/flux-system/`.

---

## Comparative Architectural Analysis

| Dimension | Legacy Imperative GOTK Approach | Declarative `FluxInstance` Sync (Selected) |
| :--- | :--- | :--- |
| **Controller Deployment Source** | Static `gotk-components.yaml` committed to Git. | Dynamically managed by Flux Operator via `FluxInstance`. |
| **Root Sync Definition** | Static `gotk-sync.yaml` defining `GitRepository` & `Kustomization`. | Dynamic generation in `etcd` configured via `spec.sync` in `flux-instance.yaml`. |
| **Secret Pointer Reference** | Unsupported `spec.pullSecrets` (caused CRD strict decoding error). | Schema-compliant `spec.sync.pullSecret` pointing to native `flux-system` Secret. |
| **Upgrades & Day-2 Ops** | Requires re-running `flux bootstrap` CLI to update controllers. | Declarative. Bump `.spec.distribution.version` in `flux-instance.yaml`. |
| **Conflict Risk** | High. Operator and static manifests fight for ownership of controller deployments. | Zero. Single reconciler loop manages cluster controllers and root sync. |

---

## Architectural Decision

It is decided to:
1. **Delete `gotk-components.yaml` and `gotk-sync.yaml`** from `clusters/athanor/flux-system/`.
2. **Adopt `spec.sync` inside `flux-instance.yaml`**, configuring root synchronization over SSH directly within the `FluxInstance` CRD.
3. **Delete legacy `controllers_flux.tf`** in favor of OpenTofu's `managed_resources` inline secret generation (`flux-system`), which provisions the SSH identity key during execution phase 1.

The updated, schema-valid `flux-instance.yaml` structure:

```yaml
apiVersion: fluxcd.controlplane.io/v1
kind: FluxInstance
metadata:
  name: flux
  namespace: flux-system
spec:
  distribution:
    version: "2.9.1"
    registry: "ghcr.io/fluxcd"
  sync:
    kind: GitRepository
    url: "ssh://git@codeberg.org/aner/homelab.git"
    ref: "refs/heads/main"
    path: "clusters/athanor"
    pullSecret: "flux-system"
  components:
    - source-controller
    - kustomize-controller
    - helm-controller
    - notification-controller
    - image-reflector-controller
    - image-automation-controller
    - source-watcher
```

## Consequences
