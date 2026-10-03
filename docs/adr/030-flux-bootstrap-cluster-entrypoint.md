# ADR 030: Structural Separation of Bootstrap Pointer vs. Steady-State Infrastructure Stack

* **Status:** Accepted
* **Date:** 2026-07-27
* **Deciders:** Infrastructure Maintainer
* **Technical Domain:** GitOps Architecture / FluxCD / IaC Bootstrap
* **Target Environment:** `athanor` Homelab Cluster (k3s Single-Node)

---

## Context & Problem Statement

The `athanor` cluster uses OpenTofu via the `controlplaneio-fluxcd/flux-operator-bootstrap` module to provision the initial FluxCD GitOps engine into Kubernetes. Previously, the `flux-instance.yaml` manifest—which acts as the cluster's initial synchronization pointer—was co-located deep within the modular infrastructure directory (`infrastructure/controllers/system/flux-operator/base/`). This directory also contains heavy, steady-state platform manifests including VictoriaMetrics alerting rules, external secrets, OCI repository pointers, network policies, and storage PVCs.

Passing this deep infrastructure manifest path into OpenTofu created a architectural boundary issue:
1. **Coupling Bootstrap Transport to Steady-State Logic:** OpenTofu needs to apply the bare minimum manifest required for Flux to begin reconciliation, whereas the infrastructure directory defines complex, post-bootstrap platform configurations.
2. **Resource Dependency & CRD Race Conditions:** Indiscriminately pulling or moving heavy manifests into the bootstrap phase introduces orchestration deadlocks, applying resources (e.g., `VMAlertmanager`, `CiliumNetworkPolicy`) before their underlying Custom Resource Definitions (CRDs) or operators exist in the cluster.
3. **Divergence from GitOps Fleet Best Practices:** Standard FluxCD fleet layout guidelines recommend separating cluster entry-point manifests (`clusters/<cluster_name>/`) from the reusable infrastructure definitions (`infrastructure/`).

A clear decision must be made regarding the structural placement of `flux-instance.yaml` and the boundary between OpenTofu IaC bootstrap and FluxCD steady-state reconciliation.

---

## Decision Drivers

* **Separation of Concerns:** Distinct isolation between OpenTofu's ephemeral bootstrap responsibility and FluxCD's ongoing steady-state reconciliation.
* **Orchestration Safety & Ordering:** Preventing CRD race conditions during fresh cluster initializations.
* **Standardized Repository Topology:** Aligning the `athanor` repository layout with official FluxCD and OpenTofu fleet design patterns.
* **Non-Destructive Adoption:** Ensuring OpenTofu creates the initial `FluxInstance` without interfering with FluxCD's subsequent ownership and management of the resource.

---

## Comparative Architectural Analysis

| Dimension | Monolithic Infrastructure Path (Status Quo) | Separated Bootstrap Pointer Path (Selected) |
| :--- | :--- | :--- |
| **Location of `flux-instance.yaml`** | `infrastructure/controllers/system/flux-operator/base/` | `clusters/athanor/flux-system/` |
| **OpenTofu Scope** | Reaches deep into heavy infrastructure paths to read the bootstrap manifest. | Reads strictly from a light pointer manifest in `clusters/athanor/`. |
| **CRD Dependency Risk** | High. Risk of pushing manifests requiring uninstalled CRDs into the initial bootstrap phase. | Minimal. OpenTofu applies only the base `FluxInstance`; Flux handles ordered DAG reconciliation for CRDs via `dependsOn`. |
| **Maintainability** | Poor. Obscures the cluster entry point inside application controller code. | High. Clean separation between "where the cluster starts" (`clusters/`) and "what runs on it" (`infrastructure/`). |
| **Flux Fleet Alignment** | Non-standard layout. | Fully aligned with standard multi-cluster GitOps layouts. |

---

## Architectural Decision

It is decided to **relocate `flux-instance.yaml` to `clusters/athanor/flux-system/flux-instance.yaml`**, establishing `clusters/athanor/` as the explicit, lightweight bootstrap entry point for the `athanor` cluster.

The modular infrastructure stack located in `infrastructure/controllers/system/flux-operator/base/` (including observability, network policies, external secrets, and storage PVCs) **will remain in place**. FluxCD will reconcile this path during steady-state operations via a secondary `Kustomization` CRD configured with explicit `dependsOn` dependency trees.

---

## Rationale & Justification

1. **Adherence to the "Pointer vs. Definition" Paradigm:**
   The `clusters/athanor/` directory functions purely as the "Pointer"—a lightweight invitation telling Flux where to start reading Git. The `infrastructure/` directory functions as the "Definition"—containing the heavy, modular, and reusable application logic. Coupling the two created unnecessary blast radius during cluster initialization.

2. **Resolution of CRD and Operator Race Conditions:**
   By keeping VictoriaMetrics probes, alerts, external secrets, and Cilium policies inside `infrastructure/`, reconciliation of these resources is deferred until Flux initializes its controllers. Flux uses its DAG dependency engine (`dependsOn`) to install CRD providers first before evaluating dependent resources, eliminating bootstrap panics.

3. **Clean OpenTofu Handoff Mechanics:**
   The OpenTofu `flux-operator-bootstrap` module applies `clusters/athanor/flux-system/flux-instance.yaml` using `create-if-missing` semantics. Once applied, FluxCD detects its ownership labels, adopts the `FluxInstance`, and takes over steady-state reconciliation. OpenTofu steps back without conflicting with active GitOps synchronization.

---

## Consequences

### Positive
* **Predictable Bootstrap Phase:** OpenTofu applies only the minimal required manifests to initialize FluxCD, eliminating unexpected failures during `tofu apply`.
* **Standardized Repository Layout:** Follows official FluxCD fleet architecture, making the cluster structure intuitive and maintainable.
* **Safe DAG Dependency Ordering:** Allows complex platform stacks (VictoriaMetrics, Cilium, Longhorn) to reconcile in guaranteed topological order.

### Negative / Trade-offs
* **File Relocation Overhead:** Requires moving `flux-instance.yaml` and updating the file paths inside `tofu/flux-bootstrap/main.tf`.

---

## Summary Matrix

| Strategy | Orchestration Safety | Layout Standard | Decision for `athanor` |
| :--- | :--- | :--- | :--- |
| **Separated Bootstrap Pointer (`clusters/athanor`)** | High (Strict isolation of bootstrap vs. infra) | High (Native FluxCD layout) | **ACCEPTED** |
| **Monolithic Infra Placement (`infrastructure/`)** | Low (Risk of race conditions and CRD errors) | Low (Non-standard pointer path) | **REJECTED** |

---

## References

* [Flux Operator Bootstrap Module Documentation](https://registry.terraform.io/modules/controlplaneio-fluxcd/flux-operator-bootstrap/kubernetes/latest)
* [FluxCD Repository Structure Best Practices](https://fluxcd.io/flux/guides/repository-structure/)
* [ADR 029: Selection of FluxCD Native SOPS/Age Over ESO+OpenBao for Core Alerting Secret Management](./029-sops-over-eso-openbao-for-alerting-path-observability.md)
