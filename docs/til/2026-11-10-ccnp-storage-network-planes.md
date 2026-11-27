---
tags: [networking]
---

# A CCNP cannot grant storage access — network policy and volume mounts live on different planes

## Context

Designing networking for the arr-stack (single `media` namespace, decided
L0.5), I proposed a family-wide CiliumClusterwideNetworkPolicy modeled on
`ccnp-infra-controllers.yaml`: label-attached workloads allowed to "access
the namespace's storage and talk to it". It sounded like one standardized
clusterwide contract covering both planes at once.

## Surprise

Two corrections, both structural. First: **network policy governs packets,
not mounts.** A PVC is a namespaced Kubernetes object — only pods in the same
namespace can mount it, enforced by the API server and RBAC. Cilium never sees
the mount; it sees L3/L4 flows after the pod is already running with the
volume attached. No selector, no label, no CCNP can let a pod in namespace X
mount `media`'s PVC. Storage was already solved by co-location (L0.5), and no
policy adds or removes a byte of it. I had fused two enforcement planes into
one mental object because both use the word "access".

Second: **the cited precedent argues against family CCNPs.** All 9 CCNPs in
the repo are platform concerns (zero-trust baseline, host firewall, coredns,
gateway envoy, flux fetch, observability, rustfs, cnpg) — zero app-family
precedent. And `ccnp-infra-controllers.yaml` carries its own critique:
bundling heterogeneous ports into one rule goes WIDER, not narrower, with a
redesign gate toward CCNP-probes-only plus per-workload CNPs. A family CCNP
with per-indexer egress domains would repeat exactly that mistake, with a
clusterwide selector (any pod anywhere matching the labels) where a
namespaced CNP has strictly smaller blast radius. The genuinely shared needs
(DNS, kubelet probes, metrics scrape, gateway ingress) are already covered by
platform CCNPs; the family-specific needs differ per workload.

## Next time

When proposing a "standard contract", ask first which plane enforces it:
identity/storage (RBAC + namespace boundaries) or traffic (Cilium). If every
member of the family shares one namespace, the family contract is a **CNP in
that namespace** (common labels + one allow-family-internal + per-workload
egress), never a CCNP. Reopen the CCNP question only if a family member ever
lives outside the namespace — that is the gate, not the default. And read the
precedent file to the end: the NOTE at the bottom may already contain the
verdict.

## Operator's words

[ ]
