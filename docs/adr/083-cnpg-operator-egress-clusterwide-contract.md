# ADR-083: CNPG Operator Egress as Clusterwide Contract (N-DB Scale)

## Status

**Proposed**

- **Date:** 2026-10-16
- **Deciders:** Aner
- **Technical Domain:** Networking (Cilium)

## Context

The CNPG operator (`cnpg-system`, identity `app.kubernetes.io/name=cloudnative-pg`) reconciles every PostgreSQL `Cluster` in the fleet via instance-manager status checks on `:8000/TCP` (CNPG docs: operator→`:8000`). Each `<app>-db` pod carries the governed label `athanor.io/db-engine=postgresql` (inherited via `Cluster.spec.inheritedMetadata`, selected by `ccnp-cnpg-instance-baseline`).

On 2026-10-16, `fix/8000-egress-deny` T1 proved live that the operator-side egress in the namespaced `cloudnative-pg-cnp` was dead on arrival: a `toEndpoints` without a namespace pin realizes as `{db-engine=postgresql, ns=cnpg-system}` — the empty set, since no DB lives in `cnpg-system`. Hubble recorded `EGRESS DENIED` SYN (67682→73315) while BOTH ingress allows existed live (`forgejo-db-cnp` gen17 + `ccnp-cnpg-instance-baseline`). The emergency fix pinned `k8s:io.kubernetes.pod.namespace: forgejo` (commit `c4309d3`, verified: Hubble 5m zero DROPPED, operator 0 timeouts/1m, Cluster `Ready=True` 18:24:13Z).

That pin does not scale: the fleet will run N `<app>-db` workloads (forgejo today, linkding and others next). Each new DB namespace would require editing the operator's CNP in a foreign namespace — cross-team coupling, onboarding friction, and drift. This is the same failure class ADR-042 solved for telemetry (hardcoded `toPorts` per app → label-governed lanes).

Cilium semantics decide the placement (verified live, not inferred):

1. In a namespaced `CNP`, `toEndpoints` is same-namespace-scoped unless explicitly pinned with `k8s:io.kubernetes.pod.namespace` — one pin per destination namespace.
2. In a `CCNP`, `toEndpoints` selects cluster-wide — no pin needed, new namespaces work by carrying the label.
3. The repo already owns this shape: `ccnp-vmagent-egress` pod lanes select `athanor.io/scrape-target` cluster-wide (ADR-042), and `ccnp-rustfs-s3-egress-contract` gates S3 on namespace + pod labels.

## Decision

1. **New `CCNP ccnp-cnpg-operator-egress`** (this record, in `ccnp-cloudnative-pg-operator-infrastructure.yaml`): `endpointSelector` pins the operator (`app.kubernetes.io/name: cloudnative-pg` + `k8s:io.kubernetes.pod.namespace: cnpg-system`); one egress lane `toEndpoints: {athanor.io/db-engine: postgresql}` on `:8000/TCP` with NO destination namespace pin. New `<app>-db` workloads onboard by carrying the governed label — zero policy edits.
2. **The namespaced `cloudnative-pg-cnp` keeps its `forgejo` pin as defense-in-depth.** UNION semantics mean either allow suffices; the intermediate (both live) is safe, and deleting the only egress stanza from a selecting CNP risks deny-all. Single-owner cleanup is deferred until the CCNP is proven live over two reconciles.
3. **Ingress stays where it is.** `ccnp-cnpg-instance-baseline` ingress `:8000` (operator-pinned) + per-app `forgejo-db-cnp` ingress both remain — UNION, no change.
4. **Blast radius is bounded by source pin + governed label + port** — the same shape as the vmagent pod lanes. No impersonation path: the source is namespace-pinned, the destination label is operator-propagated via `inheritedMetadata`, and `:5432` app-to-DB stays per-app (never opened here).

## Consequences

### Positive

- **Zero-touch DB onboarding:** N `<app>-db` namespaces work without touching the operator's policy — the label is the contract.
- **One mechanism, one place:** the namespace-scoping footgun is documented at the rule (with the 2026-10-16 live proof) instead of rediscovered per app.
- **Safe migration:** UNION makes the overlap period (namespaced pin + CCNP) permissive-safe; removal later is a pure cleanup.

### Negative / Trade-offs

- **Temporary dual ownership** of the `:8000` egress (namespaced pin + CCNP) violates the single-owner dedup rule until cleanup — accepted, tracked here, removal criteria named above.
- **`app.kubernetes.io/name: cloudnative-pg` must stay unforgeable:** any namespace could self-label a pod `cloudnative-pg`, but the CCNP `endpointSelector` ANDs the `cnpg-system` namespace pin, so impersonation outside `cnpg-system` matches nothing (same pin pattern as the baseline ingress).

## Related ADRs

- **Telemetry precedent:** [ADR-042](042-vmagent-clusterwide-network-policy-standard.md) (Accepted — label-governed lanes over per-app lists)
- **S3 contract precedent:** [ADR-052](052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md) (Accepted — DB → RustFS data plane)
- **Selector mechanics:** [ADR-081](081-cilium-selector-implementation-standard.md) (Proposed — HOW/CAN gates)
- **Peer lanes:** [ADR-061](061-cilium-peer-selector-standard.md) (Proposed — WHEN short/long)
- **DNS baseline:** [ADR-037](037-cluster-wide-coredns-egress-ingress-baseline.md) (Accepted — data-plane DNS)
- **Governed by:** [ADR-053](053-adr-lifecycle-standard.md), [ADR-055](055-adr-governance-standard.md)
