# ADR-036: Pruning Redundant `part-of` Metadata Labels

**Date:** 2026-08-03  
**Status:** Accepted  

## 1. Context and Problem Statement

The cluster manifests previously included `app.kubernetes.io/part-of: platform-foundation` across Kustomizations, CRD layers, and custom manifests. 

During an audit of the metadata taxonomy, I identified two primary issues:
* **Kubernetes API Specification Misalignment:** According to the official recommended Kubernetes labels specification, `app.kubernetes.io/part-of` is defined to identify higher-level composite applications or application suites (e.g., `part-of: forgejo` for a database, runner, and web UI bundle). Using a generic string like `platform-foundation` or `platform-security` treats independent infrastructure operators (Cilium, Longhorn, VictoriaMetrics) as sub-components of a non-existent umbrella application.
* **Metadata Bloat & Reduced Query Selectivity:** Applying a blanket label to every component across the entire cluster adds noise to manifests without providing any search filtering value (since a query for `part-of=platform-foundation` simply returns all pods in the cluster).

I need a clear label strategy that adheres strictly to upstream Kubernetes standards while maintaining precise resource querying across the cluster.

## 2. Decision Drivers

* **Standardization:** Strict alignment with official Kubernetes API recommended label semantics.
* **Query Selectivity:** Labels should provide meaningful filtering capability for `kubectl`, Prometheus scrapes, and Cilium Network Policies.
* **Maintainability:** Reduce metadata bloat and eliminate redundant lines across Kustomization overlays.
* **Clarity:** Ensure clear distinction between true composite applications and independent cluster-wide infrastructure operators.

## 3. Considered Options

* **Option 1: Global Replacement with `app.kubernetes.io/part-of: athanor-platform`:** Renaming `platform-foundation` to the cluster name across every single component.
* **Option 2: Total Pruning of `part-of` from Stand-Alone Infrastructure Components (Selected):** Eliminating the `part-of` label entirely from independent operators and reserving it exclusively for multi-component application suites.

## 4. Decision Outcome

I will adopt **Option 2: Total Pruning of `part-of` from Stand-Alone Infrastructure Components**.

* **Infrastructure Components:** Stand-alone controllers and CRDs (Cilium, Longhorn, VictoriaMetrics, External-Secrets, Cert-Manager) will **not** declare `app.kubernetes.io/part-of`.
* **Domain & Role Categorization:** Cluster domain capability grouping is offloaded to custom namespace labels:
  * `athanor.io/domain`: `networking` | `storage` | `security` | `observability`
  * `athanor.io/role`: `cni` | `secret-management` | `metrics-storage`
* **Composite Applications:** `app.kubernetes.io/part-of` will be retained strictly for composite application suites (e.g., `part-of: forgejo`, `part-of: openbao`).

### Implementation Details

1. Execute repository-wide removal of `app.kubernetes.io/part-of: platform-foundation` across all YAML and Markdown files.
2. Update `docs/guides/labels-taxonomy.md` to reflect the updated specification.
