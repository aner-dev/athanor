# ADR-040: Namespace-Prefixed `matchLabels` Standard for Cilium Policies

## Status
Superseded by [ADR-081](081-cilium-selector-implementation-standard.md)

## Context
When declaring `CiliumClusterwideNetworkPolicy` (`CCNP`) and `CiliumNetworkPolicy` (`CNP`) manifests across the `athanor` cluster, policies frequently need to target workloads based on labels inherited from their parent `Namespace` (e.g., `athanor.io/s3-client: "true"`). 

Previously, selectors across network policies mixed `namespaceSelector` blocks, verbose `matchExpressions`, and bare `matchLabels`. Bare `matchLabels` failed to match namespace-level labels because Cilium automatically prefixes inherited namespace labels with `io.cilium.k8s.namespace.labels.`. Furthermore, using `matchExpressions` solely for single boolean flags introduced unnecessary YAML verbosity and parsing overhead.

## Decision
I adopt **explicit namespace-prefixed `matchLabels`** as the canonical cluster standard for all single-value and boolean network policy selectors.

1. **Mandatory Prefixing for Namespace Attributes:**
   When targeting attributes declared in `namespace.yaml`, policies must use `matchLabels` with the full `io.cilium.k8s.namespace.labels.` key prefix:
```yaml
   endpointSelector:
     matchLabels:
       io.cilium.k8s.namespace.labels.athanor.io/s3-client: "true"
```

2. **Restriction on `matchExpressions`:** `matchExpressions` is restricted exclusively to scenarios requiring multi-value set matching (`In` with multiple values) or exclusion filters (`NotIn`). It must not be used for single exact-value matches.
    

## Consequences

- **Deterministic Selector Resolution:** Network policy rules reliably match workloads based on `namespace.yaml` metadata without requiring duplicated `podLabels` across application Helm releases.
    
- **Minimal Cognitive Overhead & Optimal Parsing:** Eliminates verbose `matchExpressions` boilerplate for single-value flags, ensuring high readability and direct O(1) key lookup execution in the Cilium eBPF policy engine.
    
- **Repository Uniformity:** Eliminates style drift between ingress and egress contracts across all infrastructure and application namespaces.

## Related ADRs

- **Scoped by:** [ADR-061](061-cilium-peer-selector-standard.md) (Proposed — 040 governs key format; 061 governs when to use short vs long; complementary, no overlap)
- **Context:** [ADR-057](057-cilium-identity-matching-consolidation.md) (Proposed — routes ADR-022 to ADR-061)


