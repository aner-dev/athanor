# ADR-056: Consolidate Gateway Strategy on Cilium Gateway API

## Status

**Proposed**

- **Date:** 2026-10-03
- **Deciders:** Aner
- **Technical Domain:** Networking (Cilium), Gateway API
- **Supersedes:** [ADR-011](011-gateway-strategy.md)

## Context

ADR-011 (Cilium Security Posture and L7 Gateway Strategy) decided to retain Traefik for L7 traffic management for operational simplicity and to keep the default Cilium operator RBAC permissions rather than hardening them. That decision predates the current ingress architecture.

Two subsequent Accepted records now jointly define the load-bearing gateway strategy, and both assume Cilium as the Gateway API implementation:

- ADR-026 consolidates Gateway API resources and the internal wildcard TLS `Certificate` in `kube-system`, so Gateway listeners resolve TLS secrets locally without cross-namespace `ReferenceGrant` resources.
- ADR-050 standardizes Cilium Gateway API exposure through Kubernetes `LoadBalancer` Services backed by Cilium LoadBalancer IPAM with host networking disabled, L2-announced onto the LAN.

A reader following ADR-011 today would choose Traefik and defer Cilium Gateway adoption — the opposite of what ADR-026 and ADR-050 prescribe. Verified against live manifests (2026-10-03): no Traefik HelmRelease or namespace remains in the repository; the only GatewayClasses are `cilium-internal` and `cilium-external`, so the cluster is 100% Cilium Gateway API based. ADR-011 is therefore no longer load-bearing, but per ADR-053 it cannot be rewritten. This record closes the chain with an explicit bidirectional supersession: ADR-011 is superseded by this record, which consolidates authority into ADR-026 and ADR-050.

## Decision

1. **Supersede ADR-011.** ADR-011 is superseded by ADR-056 (this record). Its Context, Decision, and Consequences remain unchanged as history.
2. **Consolidate authority into the jointly load-bearing pair.** The gateway strategy is defined by ADR-026 and ADR-050 together:

| Area | Authoritative ADR | Rule |
|------|-------------------|------|
| Gateway and TLS placement | [ADR-026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md) (Accepted) | Gateway API resources and wildcard TLS `Certificate` live in `kube-system`; no cross-namespace secret references |
| Gateway exposure | [ADR-050](050-standardize-cilium-gateway-api-exposure-through-load-balancer-services.md) (Accepted) | Gateway API Envoy Services are controller-generated `LoadBalancer` Services via Cilium LB IPAM with L2 announcement; host networking disabled; never hand-manage generated Services |

3. **Rewrite nothing.** This record states the consolidation and points at ADR-026 and ADR-050. It does not restate, amend, or reinterpret their Decisions.

## Consequences

### Positive

- **One answer for gateway strategy:** readers land here, see ADR-011 is historical, and are routed to the two records that govern.
- **Historical integrity:** ADR-011 keeps its Traefik-era Context and Decision intact; the supersession lines carry the evolution.
- **No split authority:** ADR-026 (placement) and ADR-050 (exposure) are named as a joint pair, so neither is mistaken for the whole strategy.

### Negative / Trade-offs

- **Traefik rationale preserved but inoperative:** the operational-simplicity argument in ADR-011 remains readable but no longer authorizes new Traefik-based routing work.
- **Two-record lookup:** gateway questions require consulting both ADR-026 and ADR-050; this record is a router, not a substitute.

## Related ADRs

- **Supersedes:** [ADR-011](011-gateway-strategy.md) (Superseded by ADR-056)
- **Consolidates into:** [ADR-026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md) (Accepted), [ADR-050](050-standardize-cilium-gateway-api-exposure-through-load-balancer-services.md) (Accepted)
- **Governed by:** [ADR-053](053-adr-lifecycle-standard.md), [ADR-055](055-adr-governance-standard.md)
