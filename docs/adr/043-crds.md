# ADR-043: Helm-Managed CRD Lifecycle & Static CRD Purge Strategy

## Status
Accepted

## Context
In the Athanor cluster, Custom Resource Definitions (CRDs) for major infrastructure controllers (`cert-manager`, `cilium`, `cloudnative-pg`, `external-secrets`, `longhorn`, `victoriametrics`, and `trust-manager`) were previously maintained as static YAML manifests inside `infrastructure/crds/` and deployed via dedicated Kustomizations.

This approach introduced significant operational drawbacks:
1. **Maintenance Overhead:** Manual upgrades of operator charts required fetching, staging, and committing upstream CRD schemas into Git, leading to configuration drift.
2. **Repository Bloat:** Tracking thousands of lines of upstream CRD schemas polluted version control diffs and increased repository footprint.
3. **Flux Dependency Cycles:** Separating CRDs from their parent `HelmRelease` manifests added artificial `dependsOn` staging constraints across Flux Kustomizations.

I evaluated two architectural patterns for controller CRD management:
1. **Static In-Repo CRD Management:** Storing raw CRD manifests in Git and applying them via Kustomize before HelmRelease reconciliation.
2. **Helm-Native CRD Lifecycle via Flux `CreateReplace`:** Delegating CRD installation, upgrades, and schema reconciliation directly to the Flux Helm Controller using `spec.install.crds: CreateReplace` and `spec.upgrade.crds: CreateReplace`.

## Decision
I will implement **Option 2 (Helm-Native CRD Lifecycle via Flux `CreateReplace`)**.

- All static CRD manifests and Kustomizations for `cert-manager`, `cilium`, `cloudnative-pg`, `external-secrets`, `longhorn`, and `victoriametrics` are purged from `infrastructure/crds/`.
- Every controller `HelmRelease` manifest is updated with explicit `install.crds: CreateReplace` and `upgrade.crds: CreateReplace` policies.
- Core system CRDs (`gateway-api`, `external-snapshotter`, and low-level system primitives) will remain in `infrastructure/crds/` as static bootstrap prerequisites since they are decoupled from Helm chart lifecycle hooks.

## Rationale (Production Principles)
My decision is based on several **Production-grade** foundations:
- **Single Source of Truth:** Unifying chart configuration and CRD schema versions directly inside the upstream Helm chart releases, eliminating manual synchronization steps.
- **GitOps Hygiene:** Significantly reducing Git tree noise and preventing repository state pollution while keeping diffs focused exclusively on infrastructure intent.
- **Automated Schema Evolution:** Allowing Flux's Helm Controller to handle complex CRD schema updates (`CreateReplace`) during chart upgrades without manual `kubectl replace` interventions.

## Consequences
- **Positive:** Dramatically lower Git maintenance tax; zero manual upstream CRD downloading; faster Flux reconciliation cycles without complex inter-Kustomization dependencies.
- **Negative:** Schema updates during Helm release upgrades are executed automatically, requiring strict Helm chart version pinning and upstream changelog auditing before upgrading controller versions.
