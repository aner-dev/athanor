# ADR-066: Explicit Flux CRD Lifecycle — Single Owner per CRD

## Status

**Proposed**

- **Date:** 2026-10-05
- **Deciders:** Aner
- **Technical Domain:** GitOps (Flux)

## Context

Flux applies asymmetric defaults to CRD lifecycle: `install.crds` defaults to `Create` (creates missing CRDs once, never updates them) while `upgrade.crds` defaults to `Skip` (never touches CRDs on upgrade). Any HelmRelease without explicit policy therefore installs potentially stale CRDs exactly once and then ignores all subsequent CRD changes shipped by chart upgrades — silent definition rot with an all-green status surface.

The repo exhibits all failure modes today: 9 HelmReleases carry explicit `CreateReplace`/`CreateReplace`, 1 (`flux-operator`) correctly `Skip`s with CRDs owned by layer-01 (`infrastructure/crds/`), and 12 declare nothing (implicit `Create`/`Skip` rot). Additionally, the deprecated `skipCRDs` field is still referenced, and chart-level `values.installCRDs`/`createNamespace` keys (e.g. Forgejo) are confused with Flux lifecycle controls — two unrelated axes sharing a name.

## Decision

Every CRD in this cluster has exactly one owner, declared explicitly. No implicit defaults anywhere.

1. **Chart-owned CRDs** (Cilium, cert-manager, VictoriaMetrics operator, KEDA and equivalents): `install.crds: CreateReplace` + `upgrade.crds: CreateReplace`. Rationale: active remediation of definitions on every reconcile; upgrades deliver new CRD versions instead of rotting. Safe on single-node: Flux replaces definitions but never deletes custom resources instantiated from them.
2. **Layer-01-owned CRDs** (Flux operator's own, shared snapshotter and Gateway API definitions under `infrastructure/crds/`): `install.crds: Skip` + `upgrade.crds: Skip` with a mandatory comment pointing at the owning path. Bare `Skip` without the pointer is indistinguishable from omission and is therefore a defect.
3. **Charts shipping no CRDs**: keys omitted, but omission means verified-absent (checked against the chart at authoring time via the onboarding skill), never unexamined. If a later chart version introduces CRDs, the release is promoted to class 1.
4. **Banned:** `skipCRDs` (deprecated upstream — use the `crds` policy); `createNamespace: true` (namespaces are owned by Flux/Kustomize exclusively); treating chart `values.installCRDs` as lifecycle strategy (chart-scoped value, orthogonal axis).
5. Headscale-operator ships `CreateReplace`/`CreateReplace` from day one: first compliant instance of this norm.

## Consequences

### Positive

- **No silent rot:** definition upgrades flow with chart upgrades; running state always matches pinned versions.
- **Single ownership:** no dual-manager apply fights over any CRD; layer-01 vs chart-owned split is explicit per release.
- **Auditable intent:** the CRD story of any HelmRelease reads in seconds — owner, policy, or verified-absent.

### Negative / Trade-offs

- **Deliberate verbosity:** three lines per HelmRelease even where defaults would have sufficed; implicit behavior is what caused the rot.
- **Layer-01 version discipline:** vendored definitions must be re-checked against consumer charts on upgrade, or they become the rot this record kills. Versions sit side by side so drift is visible.

## Related ADRs

- **Related:** [ADR-043](043-crds.md) (Helm-managed CRD lifecycle), [ADR-014](014-separation-of-infrastructure-provisioning-and-kubernetes-workloads.md) (provisioning vs workloads split), [ADR-005](005-version-pining-with-mise.md) (pins as reproducibility)
