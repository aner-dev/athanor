# ADR-091: Single-Writer Collection and Target Resolution

## Status

**Proposed**

- **Date:** 2026-10-21
- **Deciders:** Aner
- **Technical Domain:** Observability (VictoriaMetrics)

- **Supersedes:** ADR-016 (Observability Strategy — distributed scrapes)

## Context

ADR-016 made one decision that held up and one that did not.

What held: the centralized `athanor-autoscrape` template is gone. Each
application carries its own scrape resources next to its workload
(`apps/<app>/base/observability/`), so deleting the application deletes its
monitoring, and a scrape can have the interval, path and port its workload
actually needs. That is the right shape and it stays.

What did not hold: the record described a *distributed* model without ever
saying who collects. In practice the plane had **two** collectors - VMSingle
scraped by default (the operator's `selectAllByDefault: true` generated a
scrape config for the TSDB itself), and vmagent scraped everything else.
Both wrote into the same TSDB, under different job names, so:

- the same target could be scraped twice, under two identities, and no rule
  could hold a stable one;
- an endpoint relabel that read the `job` label could delete it (the
  operator removed the label it had written, the relabel then wrote an
  empty value), so the target resolved, reported UP, and carried no job at
  all - `up{job="vmsingle"}` matched nothing and the self-monitoring rules
  could never fire;
- the six self-monitoring scrape objects for four components meant no
  component had exactly one identity.

And ADR-016 never said how a *target* is resolved. The layer between "a
Service exists" and "the series arrives" was tribal knowledge: a scrape
that named a port the chart does not publish resolved zero targets, and
`0/0` reads exactly like health. Fifteen of twenty-four jobs were at `0/0`
and nobody could say which ones were real.

## Decision

1. **One writer.** `vmagent` is the only collector. VMSingle stops
   scraping: `selectAllByDefault: false` with no scrape selectors, so the
   operator generates no scrape config and the pod starts **without** a
   `-promscrape.config` argument. The operator's self-service scrapes are
   disabled for the components (`disableSelfServiceScrape: true`); the
   surviving lane is the repo-owned Service scrape
   (`victoriametrics-self-scrape`), one lane and one job label per
   component.

2. **The scrape contract has four layers, and the port name is the last
   one.** A target resolves only when all four agree: the **workload**
   (the pod that serves the metrics), the **Service** (the object the
   scrape selects), the **selector** (the labels that pick it) and the
   **port name** (the name the chart publishes). Chart-owned port names
   win and are never renamed; the scrape is what moves.

3. **The inventory is the SSOT for what MUST be scraped.**
   `tests/observability/expected-targets.yaml` lists every job the plane
   is supposed to carry, with its kind, namespace, source, tier and
   whether it is required. An absent job is a contract violation, not a
   detail: it is either listed, or explicitly marked not-required with a
   reason.

4. **The contract is checked, not remembered.**
   `scripts/check-scrape-labels.sh` joins the discovery selectors against
   the objects and the inner binding (selector + port name against the
   Service); `scripts/check-vmrules.sh` checks the alerting side of the
   same contract. Both run in `pr-gate`.

5. **The absence of a target is a state the rules must see.**
   `up{job="X"} == 0` cannot fire when the series disappears, so every
   down rule carries the `absent()` arm and a static `labels.job`
   ([ADR-092](092-absence-semantics-and-deadman-switch.md)).

6. **Selection is explicit.** The engine loads the rules that are
   labelled (`athanor.io/rule: "true"`) and the Alertmanager loads the
   configs that are labelled (`athanor.io/config: "true"`); both run with
   `selectAllByDefault: false`. An unlabelled rule is not evaluated, and
   an evaluated rule was chosen on purpose.

## Consequences

### Positive

- **One identity per target.** A job label means one thing, and the rules
  that read it can be written against it.
- **"The plane is green" becomes a statement about a known set of
  targets**, not an absence of complaints: the inventory says what must be
  there, and the checkers prove the rules and the scrapes agree with it.
- **The failure modes of collection are distinguishable**: the writer is
  down, the target is down, the target is gone, or the pipeline is dead.

### Negative / Trade-offs

- **The inventory is a maintenance obligation.** A new workload that
  registers no job is a contract violation; adding the entry is part of
  the workload's definition, not an afterthought.
- **A chart that renames a port breaks the contract silently** until the
  checker runs. That is why the checkers are CI gates and not advice.
- **Two collectors were convenient for a reason**: a second writer is a
  fallback. It is not a fallback here: the queue and the retention policy
  are the answer, and a second writer doubles the series.

## Related ADRs

- **Related:** [ADR-063](063-scrape-label-selector-standard.md) (the lane
  contract that decides which scrape objects exist at all),
  [ADR-092](092-absence-semantics-and-deadman-switch.md) (the absence
  semantics the rules are written in),
  [ADR-093](093-metrics-data-lifecycle.md) (the lifecycle that bounds what
  this writer produces),
  [ADR-024](024-switching-to-centralized-observability-namespace.md)
  (the placement of the plane, refined by
  [ADR-094](094-observability-namespace-topology.md)),
  [ADR-060](060-observability-scrape-refinement.md) (the refinement verdict
  for 016 ↔ 051 that this record completes).
