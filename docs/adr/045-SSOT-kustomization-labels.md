# ADR-045: Single Source of Truth for Macro-Segmentation via Kustomize Label Transformers

**Date:** 2026-08-20  
**Status:** Accepted  

## 1. Context and Problem Statement

The GitOps-driven single-node cluster (**athanor**) uses **FluxCD** for declarative delivery, employing both `kustomize-controller` and `helm-controller`. Governance metadata (e.g., `athanor.io/environment`, `athanor.io/criticality`, `athanor.io/owner`) must be attached uniformly across all cluster resources.

A structural conflict occurs when defining governance tags inside a `HelmRelease` via chart-specific `commonLabels` values while simultaneously declaring top-level `labels:` transformers inside `kustomization.yaml`. When Flux reconciles the stack, Kustomize applies its transformer to the rendered Helm output during post-rendering. Because identical keys are defined in both places, this generates duplicate key collisions (`yaml: unmarshal errors: mapping key already defined`) and causes reconciliation failures.

I need a clear boundary standard to manage metadata inheritance across Helm releases, CRDs, and raw K8s manifests without configuration redundancy or pipeline crashes.

## 2. Decision Drivers

* **Determinism & Stability:** Prevent metadata key collisions between Kustomize transformers and Helm template renderings.
* **Architecture Uniformity:** Ensure standard governance metadata reaches all resources (CRDs, Namespaces, Helm releases, and raw manifests) equally.
* **Maintainability & DRY:** Maintain a single source of truth for global metadata tagging rather than duplicating values across individual values files.
* **Chart-Agnostic Posture:** Avoid relying on upstream Helm maintainers correctly implementing `commonLabels` templates inside third-party charts.

## 3. Considered Options

* **Option 1: Helm-Driven Governance (`commonLabels` in values files):** Declare `commonLabels` inside every `HelmRelease` and remove global `labels:` transformers from `kustomization.yaml`.
* **Option 2: Dual Labeling (Maintain both layers):** Manually audit each `HelmRelease` and `kustomization.yaml` to ensure no overlapping keys ever exist.
* **Option 3: Kustomize-Driven Macro-Segmentation (Selected):** Deprecate and purge `commonLabels` from all `HelmRelease` manifests. Enforce global macro-segmentation exclusively via `base/kustomization.yaml` transformers.

## 4. Decision Outcome

I will implement **Option 3: Kustomize-Driven Macro-Segmentation**.

I will permanently remove all `commonLabels` blocks from `HelmRelease` values files across the repository. The Kustomize `labels:` transformer inside `base/kustomization.yaml` serves as the sole engine for injecting global governance tags across all rendered manifests post-compilation.

### Technical Implementation Rules

1. **Governance Layer (Macro-Segmentation):** Assigned exclusively via `kustomization.yaml` (`labels:` transformer with `includeSelectors: false`).
2. **Functional Layer (Micro-Segmentation):** Assigned directly inside component manifests (e.g., `CiliumNetworkPolicy`, `Service`) or pod templates using narrow functional keys (`athanor.io/role`, `athanor.io/network-zone`).
3. **Helm Values Cleansing:** `HelmRelease` manifests must remain strictly focused on runtime workload parameters, free of static organizational metadata tags.

### Boundary Comparison Matrix

| Resource Type | Handled by Kustomize Transformer | Handled by Helm `commonLabels` |
| :--- | :--- | :--- |
| **Native Workloads (Deployments/Pods)** | Yes | Yes (Chart-dependent) |
| **Cluster Namespaces & Configs** | Yes | No |
| **Custom Resource Definitions (CRDs)** | Yes | No |
| **Decoupled Security Policies (CNPs)** | Yes | No |

## 5. Consequences

* **Positive:** Completely eliminates `yaml: unmarshal errors` duplicate key collisions across all Flux reconciliation pipelines.
* **Positive:** Guarantees 100% metadata coverage across non-Helm native manifests and CRDs without relying on chart author implementations.
* **Positive:** Keeps `HelmRelease` manifests cleaner, shorter, and easier to maintain.
* **Negative:** Requires enforcing a strict repository convention where `commonLabels` is prohibited during initial chart setup.
