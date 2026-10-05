# ADR-067: Core vs Extended Controller Tiers (Substrate vs Capabilities)

## Status

**Accepted**

- **Date:** 2026-10-05
- **Deciders:** Aner
- **Technical Domain:** GitOps (Flux)

## Context

`infrastructure/controllers/` splits every domain into `core/` and `extended/` tiers, reconciled as Flux layers 02 and 03 respectively (after layer-01 CRDs, before configs and applications). The split grew organically and its membership rule was never written down: nothing in the repo states why OpenBao is core while trust-manager is extended, or what test a new controller must pass to land in either tier. Unwritten rules rot into placement disputes and, worse, into boot-order breakage if a substrate component ever lands in the later layer (e.g. storage before its provisioner, DNS policy before Cilium).

## Decision

1. **The tiers mean blast radius, in that order.** `core/` is load-bearing substrate: removing any of it leaves no functioning cluster (networking substrate, PKI/secrets, storage substrate, Flux itself, chart schema). `extended/` is replaceable capability: removing any of it degrades the cluster but leaves it alive (DNS, VPN operator, cert helpers, databases, object storage, backups, autoscaling).
2. **Membership test (the entire rule):** "can the cluster reconcile applications without it?" No → `core/`. Yes, degraded → `extended/`. New controllers are placed by answering this in their PR, not by analogy or gut.
3. **Boot order follows the tiers, always.** Flux layers stay `01-crds → 02-controllers-core → 03-controllers-extended → 04-configs → 05-applications`. No controller moves tiers without checking its dependents still boot after it; storage consumers never precede storage substrate, policy consumers never precede Cilium.
4. **No more tiers, no fewer.** Five layers plus two tiers is the complete vocabulary. Finer splits would manufacture reconcile-order puzzles with zero isolation benefit on a single node; collapsing would erase the only ordering guarantee Flux gives us.
5. Current assignment stands as audited 2026-10-05 (core: cilium, cert-manager, external-secrets, openbao, local-path, longhorn, app-template, flux-operator; extended: blocky/-ui, headscale-operator, stakater-reloader, trust-manager, cloudnative-pg, rustfs, velero, keda). The `atlas` stub is the first case under the new rule: real capability landing in extended, or deletion — not permanent limbo.

## Consequences

### Positive

- **Placement disputes end:** the membership test answers in one sentence; reviewers check the answer, not taste.
- **Boot order is load-bearing by construction:** the tier a controller sits in IS its boot guarantee.
- **Cheap to enforce:** one question per new controller, no tooling, no new layers.

### Negative / Trade-offs

- **Judgment calls remain:** some components straddle the line (is object storage substrate or capability?). The test decides, but close calls need an explicit sentence in the PR, not silence.
- **Atlas forces the first verdict:** the stub cannot stay unclassified; this record starts with one debt item, not zero.

## Related ADRs

- **Related:** [ADR-010](010-fluxcd-orchestration-layers-architecture.md) (Flux layering strategy), [ADR-030](030-flux-bootstrap-cluster-entrypoint.md) (bootstrap entrypoint), [ADR-014](014-separation-of-infrastructure-provisioning-and-kubernetes-workloads.md) (provisioning vs workloads split)
