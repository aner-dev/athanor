# ADR-057: Consolidate Cilium Identity-Matching Strategy (022 → 061 + 040)

## Status

**Proposed**

- **Date:** 2026-10-03
- **Deciders:** Aner
- **Technical Domain:** Networking (Cilium)
- **Supersedes:** [ADR-022](022-Zero-Trust-Network-Isolation-via-2-Layer-Cilium-Identity-Matching.md)

## Context

ADR-022 (Zero-Trust Network Isolation via 2-Layer Cilium Identity Matching) decided that cross-namespace ingress (originally written for Traefik-era gateways, which no longer exist in the cluster — the cluster is 100% Cilium Gateway API based) is authorized by a 2-layer logical AND inside `fromEndpoints.matchLabels`, combining the auto-injected namespace identity (`k8s:io.kubernetes.pod.namespace`) with the workload descriptor (`app.kubernetes.io/name`) — see 022-Zero-Trust-Network-Isolation-via-2-Layer-Cilium-Identity-Matching.md:25, :29-31, :44-48.

Two corrections to the v1 of this record are required, and this revision makes them openly. First, ADR-022's mechanism was valid Cilium API all along: `k8s:`-prefixed namespace pinning inside `fromEndpoints.matchLabels` is officially documented and is exactly the short lane ADR-061 standardizes. What makes ADR-022 non-load-bearing is not an invalid mechanism but an incomplete strategy: a single-axis rule with no category/zone lane (predating the zone taxonomy), and a worked example against a gateway namespace that no longer exists. Second, v1 of this record routed the peer-namespace axis to ADR-025's `namespaceSelector` pattern — a field that does not exist in the CiliumNetworkPolicy API (vendored CRD v1.20.1: zero occurrences; `EndpointSelector` accepts only `matchLabels` + `matchExpressions`). That axis was built on a phantom. ADR-025 has therefore been superseded by ADR-061, and this record is revised to route there instead.

## Decision

1. **Supersede ADR-022 — revised reason: subsumed, not invalid.** ADR-022 is superseded by ADR-057 (this record). Its Context, Decision, and Consequences remain unchanged as history. Its AND-composition idea survives: it lives on as the "both" lane of ADR-061 (workload identity ANDed with namespace category, e.g. the victoriametrics Grafana rule). What dies with ADR-022: the single-axis framing and the Traefik-namespace worked example.
2. **Route authority to ADR-061 (normative) with ADR-040 as format authority (scoped).** The Cilium identity-matching strategy is defined by the dual standard in [ADR-061](061-cilium-peer-selector-standard.md): short `k8s:io.kubernetes.pod.namespace` for exact peer identity (singleton platform peers), long `io.cilium.k8s.namespace.labels.*` for peer categories (open sets like S3 clients and zones), both ANDed for workload-plus-placement constraints. [ADR-040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md) (Accepted) governs the key FORMAT (prefixed keys, `matchExpressions` only for multi-value `In`/`NotIn`); ADR-061 governs the WHEN. Format vs selection-rule: complementary, never overlapping.
3. **Retract the v1 axis split.** The v1 "025 peer-namespace axis vs 040 endpoint-selection axis" reconciliation is withdrawn: the 025 side referenced a nonexistent field. No coexistence rule is needed for a field that cannot appear in a manifest. Readers should disregard v1's Decision items 3–4; the table in ADR-061 §Decision.2 is the replacement.
4. **Rewrite nothing.** This record states the revised supersession reason and the routing. It does not restate, amend, or reinterpret the Decisions of ADR-061 or ADR-040. ADR-041 (intra-namespace full-mesh baseline) is related context for the within-namespace axis and is unchanged by this record.

## Consequences

### Positive

- **One answer for Cilium identity matching:** readers land here, see ADR-022 is historical, and are routed to the record that governs (ADR-061).
- **Honest revision:** the v1 error (routing to a phantom field) is retracted in the open instead of silently edited away — the revision history of a Proposed record doing its job.
- **No split authority:** ADR-061 (when) and ADR-040 (format) are named as complementary lanes with an explicit non-overlap rule.

### Negative / Trade-offs

- **Two-record lookup:** identity-matching questions require ADR-061 plus ADR-040 for format detail; this record is a router, not a substitute.
- **022 blueprint inoperative:** the example policy in ADR-022 remains readable but authorizes traffic from a gateway namespace that no longer exists.

## Related ADRs

- **Supersedes:** [ADR-022](022-Zero-Trust-Network-Isolation-via-2-Layer-Cilium-Identity-Matching.md) (Superseded by ADR-057)
- **Routes to (normative):** [ADR-061](061-cilium-peer-selector-standard.md) (Proposed — dual short+long standard, successor of ADR-025)
- **Format authority (scoped):** [ADR-040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md) (Accepted, unchanged)
- **Context:** [ADR-041](041-standardization-of-intra-namespace-network-policy-baseline.md) (Accepted, unchanged)
- **Governed by:** [ADR-053](053-adr-lifecycle-standard.md), [ADR-055](055-adr-governance-standard.md)
