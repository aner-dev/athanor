# ADR-094: Observability Namespace Topology

## Status

**Proposed**

- **Date:** 2026-10-21
- **Deciders:** Aner
- **Technical Domain:** Observability

- **Supersedes:** ADR-024 (Consolidation of Monitoring Infrastructure via
  Unified Observability Namespace and Macro-Zone Layout)

## Context

ADR-024 asked for **one** namespace for the whole monitoring stack: one
`observability` namespace for the metrics, logging and alerting engines,
assigned to the `infra` network zone, with Pod Security Standards enforced
at the namespace boundary.

The stack that actually runs does not fit that shape, and the mismatch was
not visible in the manifests - it was visible in the cluster:

- the **engine** (`victoriametrics`: operator, VMSingle, vmagent,
  VMAlert, VMAlertmanager, the backup CronJob) is a namespace of its own;
- **blackbox-exporter** is its own namespace, with `restricted` PSS, and
  it is the probe engine every synthetic check depends on;
- **node-exporter** is its own namespace with **`privileged`** PSS, because
  it has to read the host filesystem and the host network.

Three namespaces, not one, and they cannot be one: `restricted` PSS and
`privileged` PSS are incompatible in the same namespace, and
`node-exporter`'s host-level access has no business next to a TSDB's PVC.

The other half of the drift is the **zone**. The namespace carries
`athanor.io/network-zone: "infra"` while its pods carry
`athanor.io/network-zone: "observability"`. The consequence is invisible
and expensive: every Cilium rule that selects a peer by the *namespace*
zone (`io.cilium.k8s.namespace.labels.athanor.io/network-zone:
"observability"`) matches **nothing** - the Grafana ingress from vmagent,
the linkding scrape lane, the headscale lane. They read as if they were
open; they were closed by a label nobody questioned.

ADR-024 also assigned the namespace to the `infra` zone, which is what
made the mismatch look intentional. It was not: the pod zone and the
namespace zone disagreed from the start, and the repository's own
`labels-taxonomy.md` records the namespace zone as the thing the CNP
selectors read.

## Decision

1. **Three namespaces stay.** No workload moves, and no namespace is
   merged:

   | Namespace | Holds | PSS | Zone |
   |---|---|---|---|
   | `victoriametrics` | the engine: operator, VMSingle, vmagent, VMAlert, VMAlertmanager, backup CronJob | `baseline` | `observability` |
   | `blackbox-exporter` | the probe engine | `restricted` | `observability` |
   | `node-exporter` | the host exporter | `privileged` | `observability` |

2. **The zone is corrected, and corrected in one place.** The
   `victoriametrics` namespace moves from `infra` to `observability`, so
   the namespace zone and the pod zone agree. `blackbox-exporter` and
   `node-exporter` follow: they are observability, and the CNP lanes that
   select their peers by namespace zone are written against that.

3. **The PSS levels are a consequence, not a preference.**
   `node-exporter` keeps `privileged` because it reads the host; the
   engine keeps `baseline` because it mounts a PVC and runs a
   StatefulSet; the probe engine keeps `restricted` because it needs
   nothing else. The levels are not negotiable per namespace - a workload
   that needs a different level gets its own namespace.

4. **The namespace is the unit of the network zone, and the zone is read
   from the namespace.** A Cilium rule that wants "the observability
   plane" selects
   `io.cilium.k8s.namespace.labels.athanor.io/network-zone:
   "observability"`. With the label corrected, those rules match the
   plane they were written for instead of matching nothing.

5. **The directory layout stays as it is.** ADR-024's second decision -
   the four macro-zones under `infrastructure/controllers/` - holds and
   is not re-litigated here.

## Consequences

### Positive

- **The network rules mean what they say.** The Grafana, linkding and
  headscale lanes that select the observability plane by namespace zone
  start matching the plane they were written for; before this record they
  matched nothing.
- **PSS stays meaningful.** One namespace, one enforcement level, and a
  workload that needs another level gets its own namespace instead of
  weakening everyone else's.
- **No migration.** No workload moves, no Service DNS changes, no
  cross-namespace reference to rewrite.

### Negative / Trade-offs

- **Correcting the zone OPENS the lanes that were silently closed.** The
  Grafana ingress from vmagent and vmalert, the linkding scrape lane and
  the headscale lane become effective at the moment the label changes.
  That is the intent - they were written for the observability plane -
  but it is a behaviour change disguised as a metadata change, so it is
  called out here: Grafana stays gated by
  [ADR-062](062-observability-logs-visualization-engines.md) regardless
  of the lane being open.
- **Three namespaces to remember.** The consolidation idea is not
  realised. The alternative - one namespace with `privileged` PSS for
  everything - trades a real hardening boundary for a tidier tree.

## Related ADRs

- **Related:** [ADR-091](091-single-writer-collection-and-target-resolution.md)
  (the collection model that runs in this topology),
  [ADR-092](092-absence-semantics-and-deadman-switch.md) (the alerting
  semantics),
  [ADR-062](062-observability-logs-visualization-engines.md) (Grafana and
  Loki stay gated behind a green plane),
  [ADR-061](061-observability-networking-zones.md) (the zone vocabulary
  this record aligns the namespace with),
  [ADR-063](063-scrape-label-selector-standard.md) (the label planes the
  correction touches).
