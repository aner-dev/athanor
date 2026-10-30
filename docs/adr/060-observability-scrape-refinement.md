# ADR-060: Observability Scrape Refinement — Distributed Model Specialized per Workload Type

## Status

**Accepted**

- **Date:** 2026-10-03
- **Deciders:** Aner
- **Technical Domain:** Observability (VictoriaMetrics)
- **Accepted:** 2026-10-21 - the verdict below was re-checked against the
  running plane (the lane selectors, the per-workload scrape objects and
  the two checkers) and still describes what runs. The complementary
  decision - who collects, and how a target resolves - is
  [ADR-091](091-single-writer-collection-and-target-resolution.md).

## Context

ADR-016 decommissioned the centralized `athanor-autoscrape` template and moved the cluster to a distributed monitoring model where each application carries its own scrape configuration. ADR-051 later standardized how `vmagent` discovers targets within that distributed model: direct pod discovery (`VMPodScrape`) for CloudNativePG database instances, service-endpoint discovery (`VMServiceScrape`) for stateless application workloads. ADR-024 consolidated the monitoring stack itself into a unified `observability` namespace, an orthogonal placement decision that neither record contradicts.

The close plan (Phase 2) called for one reconciling record covering the 016↔051 relationship: either a refinement linked by `Related` only, or a supersession if a same-axis contradiction exists. This record resolves that question with file-and-line evidence and was written without editing the Context, Decision, or Consequences of any prior ADR.

## Decision

**This is a refinement record. ADR-016 and ADR-051 both stay `Accepted`. All links in this chain are `Related` only. No status flips. No `Supersedes` line appears in this file.**

ADR-051 specializes ADR-016's distributed model per workload type; it does not reverse it. The evidence:

| Axis | ADR-016 (prior) | ADR-051 (later) | Verdict |
|------|-----------------|-----------------|---------|
| Distribution model | Centralized autoscrape decommissioned; each app carries its own scrape config (`016-observability-scrape-switching-strategy.md:11`) | Preserves per-workload scrape resources; only fixes the discovery mechanism per tier (`051-monitoring-architecture-standardization-for-cloudnativepg-databases.md:31-39`) | Same direction — no reversal |
| Scrape-kind repertoire | Both `VMServiceScrape` **and** `VMPodScrape` are valid distributed resources (`016-observability-scrape-switching-strategy.md:36`) | CNPG uses `VMPodScrape`, stateless apps use `VMServiceScrape` (`051-monitoring-architecture-standardization-for-cloudnativepg-databases.md:26,33-39`) | Specialization within the allowed set, not a contradiction |
| Label planes | Mandatory ingestion selector on scrape resources: `metrics.athanor.local/agent: vmagent` (`016-observability-scrape-switching-strategy.md:36`) | Pod-discovery marker on database pods: `athanor.io/scrape-target: "pod"` via `inheritedMetadata` (`051-monitoring-architecture-standardization-for-cloudnativepg-databases.md:34`) | Different objects, different purposes — 051 line 69 documents the coexistence explicitly |
| Namespace placement | Keeps resources within their namespaces or linked via local Kustomizations; cross-namespace discovery via `vmagent` RBAC (`016-observability-scrape-switching-strategy.md:30`) | Consolidated stack location governed by ADR-024; 051 only adds discovery/policy mechanics on top (`051-monitoring-architecture-standardization-for-cloudnativepg-databases.md:63-67`) | Orthogonal axes — no overlap to contradict |

The supersession test from ADR-053 §3 ("if a reader following the old ADR would now do something different") fails in the negative sense required to keep both records live: a reader following ADR-016 deploys distributed scrape resources with the ingestion label, then following ADR-051 chooses `VMPodScrape` + pod label for CNPG and `VMServiceScrape` for stateless apps. The second instruction narrows the first; it never tells the reader to do the opposite. The closest candidate contradiction — 016 line 11 naming `VMServiceScrape` as the per-app vehicle versus 051 prescribing `VMPodScrape` for databases — is resolved by 016 line 36, which already admits `VMPodScrape` as a first-class distributed resource.

ADR-042 (workload telemetry scraping policies) is supporting background for 051's policy-immutability driver, already linked from 051, and carries no part of this verdict; it is therefore mentioned here but not listed as a Related ADR of this record.

## Consequences

### Positive

- **One readable story:** A new reader can start at either ADR-016 or ADR-051 and reach this record for the verdict that both are live and how they compose.
- **No false supersession:** Keeping both records `Accepted` avoids implying that the distributed model (016) or the dual-scrape architecture (051) was ever withdrawn.
- **Label confusion closed:** The two label planes (ingestion selector vs. pod-discovery marker) are named in one place with the exact lines where each is defined.

### Negative / Trade-offs

- **Two live records to read:** Refinement preserves history at the cost of requiring this third file to see the composition; the Related triangle (016↔051↔024 plus this record) mitigates but does not eliminate that indirection.
- **Manual enforcement:** As with ADR-053, nothing validates that future scrape changes update this chain; discipline during authoring and review is the only guard.

## Related ADRs

- [ADR-016: Observability Strategy](016-observability-scrape-switching-strategy.md) — distributed scrape model refined by this record; stays `Accepted`.
- [ADR-051: Monitoring Architecture for CloudNativePG Databases vs. Stateless Applications](051-monitoring-architecture-standardization-for-cloudnativepg-databases.md) — per-workload specialization of ADR-016; stays `Accepted`.
- [ADR-024: Consolidation of Monitoring Infrastructure via Unified Observability Namespace and Macro-Zone Layout](024-switching-to-centralized-observability-namespace.md) — orthogonal namespace placement; context only, not edited.
