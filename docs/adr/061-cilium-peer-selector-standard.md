# ADR-061: Cilium Peer-Selector Standard (Short Identity + Long Category)

## Status

**Proposed**

- **Date:** 2026-10-03
- **Deciders:** Aner
- **Technical Domain:** Networking (Cilium)
- **Supersedes:** [ADR-025](025-cilium-network-policy-namespace-selector-standardization.md)

## Context

ADR-025 (CNP Namespace Selector Standard) mandated a structured `namespaceSelector` pattern for peer-namespace identification, plus mandatory mTLS (`authentication: mode: "required"`) on all endpoint rules. Both mandates failed against reality:

- The `namespaceSelector` field **does not exist** in the CiliumNetworkPolicy API. The vendored CRD (`ciliumnetworkpolicies.yaml`, Cilium chart 1.20.1) contains zero occurrences; `EndpointSelector` is a wrapper for the Kubernetes LabelSelector (`matchLabels` + `matchExpressions` only). Any CNP carrying the field is rejected, matching the observed apply errors. Stale evidence of this mandate survives in `apps/atuin`, `apps/linkding`, and `apps/observability/ntfy` CNP drafts, which carry `namespaceSelector` blocks and cannot apply.
- The mTLS mandate is **unimplemented**: no live application policy carries an `authentication` field. SPIRE server/agent integration was evaluated and judged over-engineering for a single-node homelab (all cost, no HA benefit — the same logic as ADR-039's single-replica decision). A mandate nobody implements is the same class of debt as a nonexistent field.

What actually works — verified against live VALID policies and the official Cilium documentation (stable, `security/policy/kubernetes`) — is two `matchLabels` mechanisms answering different questions:

- **Short form** — `k8s:io.kubernetes.pod.namespace: <name>` in `fromEndpoints`/`toEndpoints`. Answers "in WHICH namespace is this pod" (the namespace NAME, a scalar). Officially documented with examples. Live proof: `forgejo-server-app-cnp` (VALID True) pins `flux-system`, `forgejo-runner`, and `keda` exactly this way.
- **Long form** — `io.cilium.k8s.namespace.labels.<key>: <value>`. Answers "to WHICH category does this pod's namespace belong" (the namespace LABELS map, mirrored per-endpoint by the agent — verified live on CiliumEndpoint status). Officially documented for both CNP and CCNP. Live proof: `ccnp-rustfs-s3-access` gates on `athanor.io/s3-client`, onboarding new clients with zero policy edits; the victoriametrics Grafana rule ANDs workload identity with `network-zone: observability`.

The bare (unprefixed) `io.kubernetes.pod.namespace` seen in live policies resolves via the `any:` source fallback. It works, but the `k8s:`-pinned form is docs-canonical and deterministic. ADR-025 is therefore no longer load-bearing, but per ADR-053 it cannot be rewritten. This record supersedes it.

## Decision

1. **Supersede ADR-025.** ADR-025 is superseded by ADR-061 (this record). Its Context, Decision, and Consequences remain unchanged as history. What survives: the zone-taxonomy intent (reaffirmed in item 4) — the mechanism and the mTLS mandate do not.
2. **Adopt the dual peer-selector standard.** Which form to use is decided by the peer set's shape, proven by three live cases:

   | Peer shape | Form | Live case | Rule |
   |------------|------|-----------|------|
   | Singleton platform peer (Flux, DNS, KEDA) | Short: `k8s:io.kubernetes.pod.namespace: <name>` | `forgejo-server-app-cnp` rule 1 grants all of `flux-system` | Unique peer → name it; labels buy nothing |
   | Open set sharing a property (S3 clients, zone members) | Long: `io.cilium.k8s.namespace.labels.<key>: <val>` | `ccnp-rustfs-s3-access` gates on `s3-client: "true"` | Open membership → categorize, never enumerate |
   | Specific workload + placement constraint | Both, ANDed | victoriametrics Grafana rule: `app: grafana` + `network-zone: observability` | Least privilege across identity × category |

3. **Pin the `k8s:` source prefix.** The canonical short form carries the `k8s:` prefix (docs-canonical, deterministic). The bare form is tolerated as deprecated: it resolves today via the `any:` fallback, but every occurrence is normalization debt. Mechanical check for the owning worktree: `rg '(?<!k8s:)io\.kubernetes\.pod\.namespace' --glob '*.yaml' apps/ infrastructure/` must return zero hits outside this ADR directory.
4. **Reaffirm the zone taxonomy; delimit against ADR-040.** ADR-040 stays Accepted and governs the FORMAT (namespace-prefixed keys, `matchExpressions` only for multi-value `In`/`NotIn`). This record governs the WHEN (the table above). Format vs selection-rule: Related, never overlapping.
5. **Defer mTLS/SPIRE — explicitly, with criteria.** L4 policies plus Gateway TLS termination cover the single-node threat model (one host, trusted LAN, no multi-tenancy). Revisit when any of these becomes true: multi-node expansion, exposure beyond the LAN, or a compliance requirement. Cheaper prerequisite first: Cilium transparent encryption (WireGuard/IPsec) for transit confidentiality at near-zero operational cost. Defer is not abandon: the criteria above are the re-entry gate.
6. **Require the namespace onboarding checklist (operational, not ADR content).** The long form fails closed on missing labels, so every new namespace must carry its zone/category labels at creation. The checklist, the key inventory, and the verifier spec live in [docs/guides/namespace-label-contract.md](../guides/namespace-label-contract.md); this record states only the requirement.
7. **Rewrite nothing.** This record states the standard, the prefix rule, the deferral, and the scope split. It does not restate, amend, or reinterpret the Decisions of ADR-040 or any other record.

## Consequences

### Positive

- **One answer for peer selection:** readers stop choosing between a nonexistent field and an unimplemented mandate, and land on two documented mechanisms with a shape-based rule.
- **Zero-drift onboarding preserved:** the long lane keeps ADR-051's zero-policy-drift property — new S3 clients and zone members onboard via namespace labels, never via policy edits.
- **Honest deferral:** mTLS is recorded as deferred-with-criteria instead of mandated-and-ignored, so a future reader knows exactly what would change the verdict.
- **Historical integrity:** ADR-025 keeps its Context and Decision intact; the supersession line carries the reason (nonexistent field + unimplemented mandate).

### Negative / Trade-offs

- **Two mechanisms to learn:** every author must know which question they are answering (identity vs category); the table above is the guardrail.
- **Long-lane discipline tax:** fail-closed on missing labels means the onboarding checklist is load-bearing operational debt, not optional hygiene.
- **Normalization debt outstanding:** live policies still use the bare form, and three app drafts still carry `namespaceSelector` — both tracked for the owning worktree, not fixed here.

## Related ADRs

- **Supersedes:** [ADR-025](025-cilium-network-policy-namespace-selector-standardization.md) (Superseded by ADR-061)
- **Format authority (scoped):** [ADR-040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md) (Accepted — governs key format; this record governs when)
- **Companion router:** [ADR-057](057-cilium-identity-matching-consolidation.md) (Proposed — routes ADR-022 to this record)
- **Driver reused:** [ADR-051](051-monitoring-architecture-standardization-for-cloudnativepg-databases.md) (Accepted — zero-policy-drift)
- **Consistent with:** [ADR-039](039-openbao-raft-storage-architectural-change.md) (Accepted — single-node simplicity logic applied to SPIRE)
- **Governed by:** [ADR-053](053-adr-lifecycle-standard.md), [ADR-055](055-adr-governance-standard.md)
