# ADR-025: Cilium Network Policy Standardization

## Status
Superseded by [ADR-061](061-cilium-peer-selector-standard.md)

## Context
The *athanor* cluster relies on Cilium to enforce a zero-trust network perimeter. Initial policy implementations utilized `matchLabels` exclusively, which created a risk of label collision and lacked explicit architectural boundaries. To maintain consistency and reduce cognitive overhead across GitOps-managed deployments, a standardized policy structure is required.

## Decision
All `CiliumNetworkPolicy` manifests must transition from raw `matchLabels` to a structured `namespaceSelector` pattern.

1. **Namespace-Level Enforcement**: Policies must include a `namespaceSelector` block. This requires the `kubernetes.io/metadata.name` label to guarantee traffic originates from the intended namespace.
2. **Zone-Based Partitioning**: Policies must include the `athanor.io/network-zone` label within the `namespaceSelector`. This enforces the macro-segmentation strategy defined in the cluster taxonomy.
3. **mTLS Requirement**: All `fromEndpoints` and `toEndpoints` rules must explicitly define `authentication: mode: "required"` to ensure encrypted transit.

## Consequences
- **Positive**: Eliminates risks associated with accidental label duplication in disparate namespaces.
- **Positive**: Provides clear, readable security boundaries that align with the cluster's governance layers.
- **Negative**: Increases the verbosity of individual `CiliumNetworkPolicy` manifests.
- **Neutral**: Requires updates to existing policies to comply with the new selector standard.

## Related ADRs

- **Superseded by:** [ADR-061](061-cilium-peer-selector-standard.md) (Proposed — the mandated `namespaceSelector` field does not exist in the CNP API and the mTLS mandate was unimplemented; 061 replaces the mechanism with the dual short+long standard and re-records mTLS as deferred)
- **Consolidated into:** [ADR-040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md) (Accepted — format authority, unchanged), [ADR-061](061-cilium-peer-selector-standard.md) (Proposed — selection-rule authority)
