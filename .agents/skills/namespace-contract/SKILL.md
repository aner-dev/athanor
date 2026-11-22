---
name: namespace-contract
description: "Trigger: new namespace, namespace.yaml, namespace labels, workload onboarding, network-zone, s3-client, gateway, scrape-target, namespace audit. Decide and validate namespace labels and peer intent for any homelab workload."
license: Apache-2.0
metadata:
  author: "aner"
  version: "0.2.1"
  status: experimental
  tags: "cilium,namespace,labels,onboarding,ccnp,audit"
  adr: "061"
---

# Namespace Contract

## Activation Contract

Apply when creating or auditing a workload namespace (app, database, observability engine,
controller). Output feeds `namespace.yaml` and `design-cilium-policy`. Default-deny is
cluster-wide (`ccnp-global-zero-trust-baseline`): unlabeled needs stay denied, silently.

## Hard Rules

- **Load the guide first.** `docs/guides/namespace-label-contract.md` is the key inventory and
  owns the canonical label list, ownership split, and anomalies. On any conflict, the guide wins.
  Never invent label keys.
- **Capability plane only.** Human-owned labels: `network-zone` (mandatory), `s3-client`,
  `gateway`, `metrics-scrape` (conditional). Never hand-write machinery labels
  (`app.kubernetes.io/*`, `athanor.io/environment`, `athanor.io/owner`, etc. — see guide §3).
- **Lanes (ADR-061).** Short `k8s:io.kubernetes.pod.namespace` for exact peers; long
  `io.cilium.k8s.namespace.labels.*` for category matches. Banned: `namespaceSelector`
  (nonexistent in CNP API), `io.kubernetes.pod.namespace.labels.*` (matches zero endpoint
  labels live), bare `pod.namespace` (deprecated; pin `k8s:`).
- **Namespace-lane scraping is BLOCKED, not prescribed.** Both live consumers of
  `metrics-scrape` (`ccnp-infra-observability-baseline`, blackbox CNP) use the dead key variant,
  so setting the label currently grants nothing. Prescribe pod-level `athanor.io/scrape-target`
  instead; on audits, flag `metrics-scrape` as dead-key until its consumers are fixed.
- **Delegate CNP authoring.** Never write Cilium policies here. Hand labels + peer list to
  `design-cilium-policy`.

## Decision Gates

| Workload needs | Namespace decision | Consumer |
|---|---|---|
| S3 via RustFS | `athanor.io/s3-client: "true"` | `ccnp-rustfs-s3-access` (both directions) |
| HTTPRoute attachment | `athanor.io/gateway: internal\|external` | Gateway `allowedRoutes` (`external` selects, `internal` allows all) |
| Being scraped/probed | Pod-level `athanor.io/scrape-target` — **not** the ns label | `ccnp-metrics-target-ingress` Option 1, `ccnp-vmagent-egress` |
| Zone membership | `athanor.io/network-zone` (mandatory, locked enum) | Zone-gated rules (e.g. Grafana rubric) |
| Infra controller needing probes/API ingress | ADD the namespace to the `ccnp-infra-controllers` In-list | Health-probe and API-server ingress ports |
| DNS, gateway ingress | Nothing — automatic | `ccnp-global-dns-egress` (`toServices`), envoy entity rule |
| **Audit-only (no creation)** | Same questionnaire + orphan/dead-key check per guide §6 (incl. `metrics-scrape`) | — |

**Peer intent** (short lane, capture alongside labels): Flux? kube-system DNS? vmagent/blackbox?
the owning operator? gateway Envoy? Emit as a peer list — labels without peers are half a handoff.

## Execution Steps

1. **Load** the guide (`docs/guides/namespace-label-contract.md`) and ADR-061.
2. **Ask** capabilities (S3? gateway? scraped? zone? infra-controller?) and peers
   (who must reach it?).
3. **Write** the decided labels into the workload's `namespace.yaml` (capability plane only);
   flag infra-list membership and the gateway value explicitly.
4. **Validate**: run `scripts/check-namespaces.sh` if it exists; otherwise apply the onboarding
   checklist manually. Then `kubectl apply --dry-run=server` when the cluster is reachable.
5. **Hand off** to `design-cilium-policy`: per-label lane + consumer, the peer list, the zone.

## Output Contract

Return: the `namespace.yaml` diff; per-label lane and consumer; the peer-intent list; the
infra-list membership flag; validation results (script + dry-run).

## References

- `docs/guides/namespace-label-contract.md` — key inventory, ownership split, checklist,
  verifier spec, anomalies (canonical source).
- `docs/adr/061-cilium-peer-selector-standard.md` — WHEN rule for short vs long.
- `docs/guides/labels-taxonomy.md` — cluster-wide label layers.
