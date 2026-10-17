# CNP/CCNP Analysis Checklist (Phase 1 substance)

Every checklist row produces a line in the structured summary presented to the user
before any YAML is written. Cross-reference the cluster-wide CCNP baseline loaded in
Phase 0 (`kubectl get ccnp -A`) after every gate — the summary must state whether the
proposed policy conflicts with, duplicates, or is exempted by an active CCNP.

## 1. Workload identity

- Namespace + locked `athanor.io/network-zone` (`apps`, `infra`, `storage`,
  `observability` — see `docs/guides/namespace-label-contract.md` §2).
- Pods' identity labels: `app.kubernetes.io/name`, `app.kubernetes.io/component`,
  `athanor.io/role` — trace each one against the cilium identities whitelist
  (see cilium-selector-standard.md Gate B) before using it in a selector.
- Does the workload consume S3, gateway ingress, or scrape? -> the namespace must carry
  the matching capability label (`s3-client`, `gateway`, `metrics-scrape`), and the
  pod-level grant (`athanor.io/requires-s3`, `athanor.io/db-engine`, ...) is what fails
  closed the CCNP AND — the namespace label alone authorizes nothing.

## 2. Ingress sources

Enumerate EVERYTHING that must reach the workload inbound, do not start from what is
already allowed:

- Gateway path: envoy in kube-system (label `app.kubernetes.io/name: cilium-envoy`,
  short lane `k8s:io.kubernetes.pod.namespace`), or direct Cilium Gateway rules.
- Peer workloads (webhook reconcile, metrics scavenger, backup controller): ADR-061
  lanes — singleton peer gets the short form, an open set gets
  `io.cilium.k8s.namespace.labels.<key>`.
- Direct CIDR ingress (tailscale, dynDns calls): `fromCIDRSet` with explicit cidrGroups.
- Health/liveness/onboarding probes — are they pod-to-pod or kubelet? kubelet traffic
  may arrive with `reserved:host` / `reserved:remote-node` identities that need explicit
  endpoints entries.

## 3. Egress targets

Work outward from the pod:

- DNS: is DNS covered by `ccnp-global-dns-egress` (ADR-037 inherited)? If so do NOT
  author a per-workload block; if not, `toFQDNs` is a last-resort decision the user owns.
- Databases within the cluster: `toEndpoints` with the peer's own labels, port-scoped.
  Do not inherit "the network-zone implies access" — that is what identity labels enforce.
- External APIs (webhooks, update checks): `toCIDRSet` to explicit CIDRs; completely
  open `toCIDRSet [{cidr: 0.0.0.0/0}]` is a review red flag (see severity ladder).
- `toEntities: world` is same-category as broad 0.0.0.0/0 and needs one-sentence
  justification in the summary.

## 4. Ports & protocols per flow

| Flow | Source | Port | Protocol | Rationale |
| ---- | ------ | ---- | -------- | --------- |
| ...  | ...    | ...  | ...      | ...       |

Every egress/ingress rule must be a distinct row. No implicit "TCP any", no
inferred-protocol reuse. L7 (`rules: http:`) triggers the Envoy path check — see
the L7 enforcement check in Phase 4 (review severity ladder).

## 5. CCNP-level exemptions

Search the Phase-0 CCNP baseline for:
- An existing CCNP already covering this namespace/port (duplication check — either
  amend it or prove the structurally-needed exemption).
- A capability CCNP keyed on a namespace label this workload could opt into
  (`s3-client`, `metrics-scrape`) instead of a new policy.
- The mandatory-zero-trust baseline (`ccnp-global-zero-trust-baseline`) semantics:
  it provides the default-deny floor; policies only additively open lanes.

## Present-back template

After Phase 0 + Phase 1, present exactly this heading list:

```
## Proposed CNP/CCNP analysis
identity: ...
namespace labels present: ...
ingress flows: [n]
egress flows: [n]
CCNP conflicts flagged: [none | explicit rows]
open questions: [each blocked decision the user must decide]
```
