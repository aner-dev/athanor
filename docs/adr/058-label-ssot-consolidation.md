# ADR-058: Consolidate Kustomize Label SSOT Strategy (020 → 036 + 045)

## Status

**Proposed**

- **Date:** 2026-10-03
- **Deciders:** Aner
- **Technical Domain:** GitOps, Conventions (Kustomize Labels)
- **Supersedes:** [ADR-020](020-metadata-lifecycle-governance-and-label-abstraction-strategy.md)

## Context

ADR-020 (Metadata Lifecycle Governance and Label Abstraction Strategy) decided the Hybrid Identity/Selector Abstraction Engine as the cluster standard: the root `base/kustomization.yaml` acts as the Single Source of Truth that injects organizational labels at compile time, while functional target selectors stay hardcoded in their own files — see 020-metadata-lifecycle-governance-and-label-abstraction-strategy.md:24, :26-27, :39-40. Its worked example configures the transformer with `includeSelectors: true` and a blanket suite label `app.kubernetes.io/part-of: athanor-core` — see 020-metadata-lifecycle-governance-and-label-abstraction-strategy.md:32, :35.

Two subsequent Accepted records now jointly define the load-bearing label strategy, and both contradict that example:

- ADR-036 prunes the blanket `part-of` pattern: generic umbrella strings (e.g., `platform-foundation`) misalign with the Kubernetes recommended-label specification, which reserves `part-of` for composite application suites, and blanket application adds query noise without filtering value — see 036-pruning-redundant-label-pattern.md:11-12. Its decision removes `part-of` from stand-alone infrastructure components and reserves it strictly for composite suites (e.g., `part-of: forgejo`, `part-of: openbao`), offloading domain grouping to `athanor.io/domain` / `athanor.io/role` namespace labels — see 036-pruning-redundant-label-pattern.md:30-36.
- ADR-045 makes the Kustomize `labels:` transformer the sole engine for governance tags and mandates `includeSelectors: false`, because declaring identical keys in both `HelmRelease` `commonLabels` and the `kustomization.yaml` transformer causes duplicate-key collisions (`yaml: unmarshal errors`) and reconciliation failures during Flux post-rendering — see 045-SSOT-kustomization-labels.md:8-10, :29-31, :35. Its functional layer (micro-segmentation) lives directly in component manifests under narrow keys (`athanor.io/role`, `athanor.io/network-zone`) — see 045-SSOT-kustomization-labels.md:36.

A reader following ADR-020 today would set `includeSelectors: true` and stamp a blanket `part-of` suite label — the opposite of what ADR-045 (`false`, sole-transformer SSOT) and ADR-036 (prune blanket `part-of`) prescribe. ADR-020 is therefore no longer load-bearing, but per ADR-053 it cannot be rewritten. This record closes the chain with an explicit bidirectional supersession: ADR-020 is superseded by this record, which consolidates authority into ADR-036 and ADR-045 as the jointly load-bearing pair.

## Decision

1. **Supersede ADR-020.** ADR-020 is superseded by ADR-058 (this record). Its Context, Decision, and Consequences remain unchanged as history.
2. **Consolidate authority into the jointly load-bearing pair.** The Kustomize label strategy is defined by ADR-036 and ADR-045 together:

| Area | Authoritative ADR | Rule |
|------|-------------------|------|
| Transformer behavior (selectors on or off) | [ADR-045](045-SSOT-kustomization-labels.md) (Accepted) | `labels:` transformer uses `includeSelectors: false`; selectors are never rewritten by Kustomize |
| SSOT boundary (no dual declaration) | [ADR-045](045-SSOT-kustomization-labels.md) (Accepted) | Governance tags flow exclusively from `base/kustomization.yaml`; `commonLabels` is purged from `HelmRelease` values; resources never duplicate label declarations |
| `part-of` scope (blanket or pruned) | [ADR-036](036-pruning-redundant-label-pattern.md) (Accepted) | No `part-of` on stand-alone infrastructure components; reserved strictly for composite application suites; domain grouping via `athanor.io/domain` / `athanor.io/role` |
| Functional selectors (micro-segmentation) | [ADR-045](045-SSOT-kustomization-labels.md) (Accepted), with [ADR-036](036-pruning-redundant-label-pattern.md) (Accepted) | Hardcoded in component manifests under narrow functional keys; compatible with ADR-036's `athanor.io/*` categorization — no contradiction |

3. **Name the two same-axis overrides: 045 and 036 win over 020.** On the narrow question "does the transformer touch selectors," ADR-020's answer (`includeSelectors: true`, 020-metadata-lifecycle-governance-and-label-abstraction-strategy.md:32) directly contradicts ADR-045's answer (`includeSelectors: false`, 045-SSOT-kustomization-labels.md:35). ADR-045 wins outright: it is the later Accepted record and it exists precisely to eliminate the reconciliation collisions the `true` setting risks. On the narrow question "is a blanket suite `part-of` stamped everywhere," ADR-020's example (`part-of: athanor-core`, 020-metadata-lifecycle-governance-and-label-abstraction-strategy.md:35) directly contradicts ADR-036's pruning rule (036-pruning-redundant-label-pattern.md:30-36). ADR-036 wins outright: it is the later Accepted record and it explicitly retires the generic-umbrella pattern. ADR-020's broader Identity/Selector split concept survives as history — it is now expressed through ADR-045's governance-versus-functional layers (045-SSOT-kustomization-labels.md:35-36) — but the two stale example values no longer authorize new work.
4. **Rewrite nothing.** This record states the consolidation, the axis split, and the two overrides. It does not restate, amend, or reinterpret the Decisions of ADR-036 or ADR-045.

## Consequences

### Positive

- **One answer for label SSOT:** readers land here, see ADR-020 is historical, and are routed to the two records that govern.
- **Historical integrity:** ADR-020 keeps its Hybrid-engine Context and Decision intact; the supersession lines carry the evolution.
- **No split authority:** ADR-045 (transformer behavior and SSOT boundary) and ADR-036 (`part-of` scope) are named as a joint pair with an explicit coexistence rule, so neither is mistaken for the whole strategy.
- **False positive closed:** the triple-Accepted state of 020/036/045 is resolved — one Superseded, two Accepted — so status scans no longer report three simultaneous authorities.

### Negative / Trade-offs

- **Two-record lookup:** label questions require consulting both ADR-045 and ADR-036; this record is a router, not a substitute.
- **020 example inoperative:** the `includeSelectors: true` + blanket `part-of: athanor-core` example in ADR-020 (020-metadata-lifecycle-governance-and-label-abstraction-strategy.md:29-37) remains readable but no longer authorizes new Kustomization transformer blocks.

## Related ADRs

- **Supersedes:** [ADR-020](020-metadata-lifecycle-governance-and-label-abstraction-strategy.md) (Superseded by ADR-058)
- **Consolidates into:** [ADR-036](036-pruning-redundant-label-pattern.md) (Accepted), [ADR-045](045-SSOT-kustomization-labels.md) (Accepted)
- **Governed by:** [ADR-053](053-adr-lifecycle-standard.md), [ADR-055](055-adr-governance-standard.md)
