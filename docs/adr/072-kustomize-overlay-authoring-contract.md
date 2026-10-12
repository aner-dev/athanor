# ADR-072: Kustomize Overlay Authoring Contract (Foundational Base vs Instantiating Overlays)

- **Status:** Accepted
- **Date:** 2026-10-12
- **Deciders:** Aner
- **Technical Domain:** GitOps / Documentation Governance
- **Supersedes:** [ADR-003](003-use-kustomize-overlays-for-env-separation.md)
- **Amendment 2026-10-12 (same-session scope correction, decider-authorized):** Decision-3 scoped to layer-05/apps; layers 01–03 live per their own aggregators. No decision changed.

## Context

ADR-003 adopted a layered environment pattern (`base/` template, `production/` live, `staging/` testing) to avoid YAML duplication and stay hardware-agnostic. Its motivation stands; its layout does not: it documents `apps/production/<app>` paths that never existed — the real layout is `apps/<app>/{base,production,staging}/` — and its only rule ("everything in production MUST exist in base first") is not enforceable.

Exploration on 2026-10-12 found the convention void filled by guessing:

- `athanor.io/environment: "production"` hardcoded in `apps/forgejo/base` and `apps/atuin/base`; `app.kubernetes.io/instance: "*-production"` in `apps/observability/ntfy/base` and `apps/forgejo-runner/base`.
- Zero overlays with patches; all 23 `helm-release.yaml` files carry instance-specific `values:` inline in `base/` (largest: cilium 575 lines, forgejo 374, keda 306).
- No `apps/kustomization.yaml` aggregator existed, so layer-05 (`path: ./apps`) had no buildable root; `apps/linkding/base` was self-referential (`resources: [../base]`, rendered nothing); aspirational empty `staging/` dirs read as environments that do not exist.

## Decision Drivers

- Agent-decidability: placeable with `rg` and YAML shape, no per-case philosophy.
- Verifiability with existing L1–L4 (notably L2 `kustomize build`).
- Zero risk to the live single-node cluster for cosmetic restructuring.

## Decision

1. Adopt the taxonomy in `docs/conventions/kustomize-overlays.md` as the authoring contract: `base/` is foundational shape ("what exists"); overlays carry only instantiating values in four closed categories (network identity, capacity, routing, instance labels), decided by the laptop test.
2. Scalar instance values ride as overlay patches; structured env-bound documents (LAN-CIDR policies, IPAM pools) live whole in the overlay — the Cilium pattern.
3. `production/` is the live tree, declared by aggregators (`apps/kustomization.yaml` for layer-05; layers 01–03 by their own aggregators, e.g. core pins `production/`). Within layer-05/apps, only forgejo is adopted today; the rest stays commented. `staging/` exists only with a declared consumer.
4. The convention file is the SSOT rulebook; this ADR is the decision record. The live debt list stays in the convention (§8), not here, per ADR-055 rule 3.
5. Migration is grandfather + incremental: existing instance values in `base/` stay; new or touched values follow the contract at touch time; full per-app splits only opportunistically, each L2-verified.

## Options Considered

- **Big-bang split of all 23 releases now:** rejected — blast radius on a live cluster with no behavioral gain; verification cost per file for cosmetic moves.
- **Skill instead of convention:** rejected — a rule needs a declarative convention plus one AGENTS.md line (~15 marginal tokens), not a workflow skill with discovery + SKILL.md reads.
- **Fine-grained CIDR patches:** rejected — strategic merge has no merge key in CIDR lists (restates ~90% anyway) and JSON 6902 paths are positional coupling; whole env-bound documents win.

## Consequences

### Positive

- Placement becomes mechanical for agents and reviewers; violations are greppable.
- Topology is declared (`apps/kustomization.yaml`) instead of inferred from directory existence.
- Every migration step is L2-verifiable in isolation.

### Negative / Trade-offs

- Grandfathered debt persists in `base/` until touched (tracked in the convention, not here).
- Whole-document overlays can drift if a second live env appears and base structure changes; mitigated by reviewing overlay docs alongside base structure changes.
- Live-cluster confirmation that the layers are Ready (`flux get kustomizations`) is still pending; until then "production is live" is decided-in-git, not observed.

## Related ADRs

- **Supersedes:** [ADR-003](003-use-kustomize-overlays-for-env-separation.md) (layout corrected, taxonomy and migration added; motivation retained as history)
- **Related:** [ADR-007](007-pathing-convention-in-infrastructure-as-code.md), [ADR-045](045-label-placement-protocol.md)
- **Rulebook:** [docs/conventions/kustomize-overlays.md](../conventions/kustomize-overlays.md)
