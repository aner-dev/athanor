# ADR-069: Forgejo Runner Bypasses Gateway via Direct Service

## Status

**Proposed**

- **Date:** 2026-10-10
- **Deciders:** Aner
- **Technical Domain:** Networking / CI

## Context

The Forgejo Runner daemon talks to Forgejo over the Actions gRPC protocol
(`Declare`, task fetch). The cluster's default path for `forgejo.athanor.local`
is the Cilium Gateway (Envoy) at the internal load-balancer IP, via an
HTTPRoute with no gRPC-specific configuration.

On 2026-10-10, every credential pair (UI-generated, Admin API, offline CLI)
failed `Declare` with `permission_denied: 403` over the gateway path, while
browser and REST API traffic through the same gateway worked fine. Pointing
the daemon at the Forgejo ClusterIP Service (`:3000`, plaintext HTTP inside
the cluster) made `Declare` succeed immediately with the same pair. The
gateway path breaks gRPC auth; the direct path does not.

Constraints: single-node K3s, Cilium zero-trust (default deny both
directions), Forgejo serves plaintext `:3000` behind the gateway which
terminates TLS.

## Decision Drivers

- **Evidence over theory:** four pairs, three registration mechanisms, and
  byte-identical delivery were all verified good before blaming the path.
- **Least moving parts:** east-west CI traffic has no business traversing an
  edge gateway.
- **Policy already allows it:** the runner CNP egress and the Forgejo server
  CNP ingress both name port `3000` explicitly.

## Decision

Route all Forgejo Runner daemon traffic directly to the Forgejo ClusterIP
Service (`http://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/`),
never through the Gateway. Plaintext HTTP inside the cluster is accepted:
both endpoints are CNP-constrained, and TLS still terminates at the gateway
for all north-south traffic.

## Consequences

### Positive

- **Declare works:** removes the Envoy gRPC breakage from the CI path
  entirely instead of debugging Envoy protocol handling.
- **No DNS fragility:** `cluster.local` resolution is solid; the runner no
  longer depends on the `athanor.local` stub domain health.
- **No new policy needed:** existing CNP rules on both sides already cover
  port `3000`.

### Negative / Trade-offs

- **Two access paths to document:** humans use the gateway URL, the runner
  uses the Service URL. The HelmRelease comment records why.
- **Gateway gRPC behavior stays unexplained:** if a future workload needs
  gRPC through the gateway, that investigation is still open (follow-up,
  not this record).
- **Plaintext east-west:** accepted deliberately; revisiting requires its
  own ADR if mTLS/ServiceMesh ever lands.

## Related ADRs

- **Complements:** [ADR-011](011-gateway-strategy.md) (gateway stays the north-south edge; this record only takes CI east-west off it)
- **Complements:** [ADR-026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md)
- **Follows:** [ADR-040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md) (CNP side of the `:3000` contract)
