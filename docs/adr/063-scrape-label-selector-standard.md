# ADR-063: Scrape-Label Selector Standard (Closed Kind Lanes + Probe Lane)

## Status

**Accepted**

- **Date:** 2026-10-05
- **Deciders:** Aner
- **Technical Domain:** Observability
- **Accepted:** 2026-10-21 - every clause was re-checked against the
  running plane: the kind lane is on every scrape object, the probe
  selector is the probe lane, the two ghost keys have zero live hits, and
  the verifier (`scripts/check-scrape-labels.sh`) is a PR gate. The
  complementary decision - who collects, and how a target resolves - is
  [ADR-091](091-single-writer-collection-and-target-resolution.md).

## Context

The scrape-label plane is a two-sided rendezvous with no contract: VMAgent selectors declare what they want, object labels declare what things are, and the two sides evolved independently. A full repo inventory (2026-10-05, selectors vs object labels joined file-by-file) found 9 mismatches, including silent telemetry loss: `probeSelector` matches zero of the ~17 `VMProbe` objects, the 4 kubelet `VMNodeScrape`s and the control-plane `VMServiceScrape`s carry no matching labels, the in-repo `VMPodScrape` has no metadata labels, and probe target selectors resolve zero Services. Live keys exist that `docs/guides/labels-taxonomy.md` v3.3 never names (`athanor.io/scrape`, `metrics.athanor.local/agent`, `athanor.io/metrics-scrape`), while taxonomy keys exist that nothing references (`athanor.io/scrape-port`, `athanor.io/telemetry-path`). Dashboards built on this plane would graph gaps, so the standard must land before Grafana.

## Decision

1. **Close the scrape-kind lane.** `athanor.io/scrape-target ∈ {service, pod, node}` on the metadata of every `VMServiceScrape` / `VMPodScrape` / `VMNodeScrape`. The three VMAgent selectors (`serviceScrapeSelector`, `podScrapeSelector`, `nodeScrapeSelector`) stay as-is. Fix the objects, never the selectors. The rogue value `probe` on this key is retired.
2. **Flip the probe selector to the probe lane.** Change VMAgent `probeSelector` to `athanor.io/probe: blackbox` (1 edit) instead of relabeling ~17 probes (17 edits); the taxonomy already documents this lane. Then add `athanor.io/probe: blackbox` to probed Services so probe target selectors resolve.
3. **Retire two ghost keys.** `metrics.athanor.local/agent` (ADR-016 §36 mandate, present on 1 of 25+ scrapes, selected by nothing) is retired — the mandate is dead, not the rest of ADR-016. `athanor.io/scrape` (single rogue hit) migrates to the kind lane.
4. **Two planes, two keys.** `athanor.io/metrics-scrape` on namespaces is the RED plane (Cilium ingress/egress only); it never drives VMAgent discovery and must never be confused with the discovery plane. Documented, not renamed.
5. **Taxonomy v3.4 is the SSOT.** Add the three live keys, mark the two dead keys reserved-or-removed, fix the `probe` row (selected by `probeSelector`, not aspirationally), close the `scrape-target` enum. Anything not in the taxonomy is a bug by definition.
6. **Mechanical verifier.** `scripts/check-scrape-labels.sh` joins selectors against object labels and fails on any mismatch, mirroring `scripts/check-adr.sh`. Divergence becomes a CI signal, not tribal knowledge.

## Consequences

### Positive

- **Silent loss ends:** every scrape/probe object is either selected or the verifier screams; no more orphan telemetry discovered via empty dashboards.
- **One question per lane:** kind lane answers "what shape", probe lane answers "blackbox or not", red plane answers "may traffic flow" — same shape-based discipline as ADR-061.
- **Grafana-safe:** dashboards land on a plane where every target resolves.

### Negative / Trade-offs

- **Label churn:** touching ~25 scrape objects plus Services risks discovery flaps at reconcile; sequenced after validation green, one lane per commit.
- **ADR-016 scar:** the retired mandate stays readable in ADR-016 history with this record as the explicit correction — Related, never rewritten.

## Related ADRs

- **Related:** [ADR-016](016-observability-scrape-switching-strategy.md) (retires its §36 ingestion-label mandate only; distributed model untouched), [ADR-051](051-monitoring-architecture-standardization-for-cloudnativepg-databases.md) (scrape kinds), [ADR-060](060-observability-scrape-refinement.md) (refinement verdict), [ADR-062](062-observability-logs-visualization-engines.md) (Grafana consumes this plane), [ADR-029](029-sops-over-eso-openbao-for-alerting-path-observability.md) (alerting-path secrets, explicitly out of scope here)
