# ADR-092: Absence Semantics and the Dead-Man Switch

## Status

**Proposed**

- **Date:** 2026-10-20
- **Deciders:** Aner
- **Technical Domain:** Observability

## Context

On 2026-10-10 the VictoriaMetrics plane stopped ingesting. VMSingle was
OOM-killed under a 128Mi memory limit and stayed in `CrashLoopBackOff`; the
vmagent remote-write was refused; the vmalert datasource and the Grafana
datasource pointed at a dead endpoint. Every dashboard was empty.

Nothing paged. That is the part this ADR exists to explain.

Forty of the fifty-four alert rules in the repo tested their target with

```promql
up{job="vmsingle"} == 0
```

and that expression cannot fire when the target is gone. `up` is a series
produced by the scrape itself: if the scrape stops, the series stops with it.
A comparison against a series that no longer exists evaluates to nothing, so
the rule never becomes active, and the absence of an alert is indistinguishable
from the absence of a problem. The plane was down for ten days and the rules
were green throughout - not because they were correct, but because they were
watching the wrong shape.

The same blind spot exists one level up. Even a correct `up == 0` rule only
sees a target that is being scraped and is failing. It says nothing about:

- a **job that vanished** (the scrape object was deleted, renamed, or never
  created - the `up` series simply stops appearing), and
- a **pipeline that died** (vmagent is down, or the remote-write queue is
  wedged, so nothing reaches the TSDB at all - every series stops, including
  the `up` series of the monitor itself).

A dead-man switch closes the third gap: a rule that is always firing, whose
absence proves the pipeline is dead even when nothing else looks wrong.

## Decision

1. **Absence is a first-class state.** Every rule that watches a target
   expresses three states, not two:

   ```promql
   up{job="X"} == 0 or absent(up{job="X"})
   ```

   The two arms are not redundant. `up == 0` means *the target is being
   scraped and is failing*. `absent(up{job="X"})` means *the target is not
   being scraped at all* - deleted, renamed, never created, or filtered out
   by a discovery selector. A rule with only the first arm is blind to
   exactly the failure that looks most like health.

2. **The absent arm keeps the job's identity.** A rule carrying an
   `absent(up{job="X"})` arm MUST also carry a static `labels: {job: "X"}`
   on the rule itself. Without that label the absent branch fires with no
   job, and a receiver that routes by job cannot tell which target went
   missing. The label is not decoration: it is the identity the absent
   branch is asserting.

3. **Three layers, three questions.**

   | Layer | Question | Detected by |
   |-------|----------|-------------|
   | target | Is the target alive? | `up{job="X"} == 0` |
   | job | Does the target still exist in the plane? | `absent(up{job="X"})` |
   | pipeline | Is the plane itself alive? | the watchdog (§4) |

   A rule that only answers the first question covers one third of the
   failure surface.

4. **The watchdog is always firing.** One rule fires unconditionally
   (`vector(1)`), on its own receiver, with a short repeat interval. It is
   not an alert about anything: it is the assertion that the alerting
   pipeline itself is working. If it STOPS firing, the receiver has gone
   quiet - which is the failure mode that no in-cluster rule can observe,
   because the thing that failed is the thing that would have reported it.

5. **The watchdog needs a witness outside the cluster.** An always-firing
   rule can only be noticed by something outside the blast radius. The
   in-cluster half is the rule; the out-of-cluster half is a host-level
   timer that asserts the heartbeat is fresh and notifies through a channel
   that does not live in the cluster (host SMTP, per
   `docs/guides/email-strategy.md`).

   **If no out-of-cluster channel exists, the in-cluster half ships alone
   and the residual risk is recorded explicitly.** A dead-man switch that
   dies with the cluster it monitors is not a dead-man switch; it is a rule
   that looks like one. The residual risk is named in
   `docs/guides/alerts-pipeline.md` rather than papered over.

6. **The contract is mechanical.** `scripts/check-vmrules.sh` rejects any
   `up{job=...} == 0` without an `absent(...)` arm for the same job, rejects
   an absent arm without its static `labels.job`, and requires every job in
   the scrape inventory (`tests/observability/expected-targets.yaml`) to have
   a down rule. The rule is checkable, so it is checked.

7. **Selection is explicit, never implicit.** VMAlert and the Alertmanager
   configuration select rules by label with `selectAllByDefault: false`.
   A rule that is not labelled is not evaluated. Ambiguity about which
   rules are live is how a stale rule keeps paging for a target that was
   removed a month ago.

## Consequences

### Positive

- **A missing target is loud.** Deleting a scrape object, breaking a
  selector, or pointing a scrape at a port that does not exist now produces
  an alert instead of silence.
- **The rules can be trusted as coverage.** The inventory is the SSOT and
  the checker proves every listed job has a down rule, so "the plane was
  green" becomes a statement about a known set of targets rather than an
  absence of complaints.
- **The pipeline's own death is detectable.** The watchdog turns "nothing
  fired" from an ambiguous state into a signal.

### Negative / Trade-offs

- **More series per rule.** The `absent()` arm is evaluated on every
  evaluation interval for every rule, and the arms are not free. The cost
  is small next to the cost of missing an outage.
- **Alert fatigue at the boundaries.** A target that is intentionally absent
  (a workload not deployed yet) must be marked not-required in the
  inventory, not left to fire forever. The inventory is where that decision
  lives.
- **`vector(1)` needs a dedicated route.** The watchdog must not share a
  receiver with real alerts: a receiver that fires constantly is a receiver
  people mute, and a muted receiver cannot be a witness.
- **The out-of-cluster half is a real dependency.** It lives on the host,
  outside Flux, and it is therefore outside every other guarantee this repo
  makes. That is the point - a witness inside the blast radius is not a
  witness.

## Related ADRs

- **Related:** [ADR-063](063-scrape-label-selector-standard.md) (the lane
  contract that decides which scrape objects exist at all),
  [ADR-071](071-alerts-notifications-pipeline-record.md) (the notification
  pipeline this record feeds),
  [ADR-060](060-observability-scrape-refinement.md) (the scrape refinement
  verdict),
  [ADR-091](091-single-writer-collection-and-target-resolution.md) (the
  single-writer collection model whose targets these rules watch),
  [ADR-093](093-metrics-data-lifecycle.md) (the data lifecycle whose
  freshness the backup rule asserts)
