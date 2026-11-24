# ADR-139: Games Leg Retirement — Personal Media Ingest Without a Cluster Catalog

- **Status:** Proposed
- **Date:** 2026-11-22
- **Deciders:** Aner
- **Technical Domain:** arr-stack media — games leg retirement, personal media ingest
- **Supersedes:** ADR-129 (The arr-stack Games Leg)

## Context

The games leg was designed as DAT-first acquisition with a read-only library
reader (ADR-129), later generalised by ADR-133 §7 into a named exception to the
writer/reader boundary. Its public documentation also carried concrete titles,
source-adjacent research and a browser-facing service route.

The bytes in question are already owned locally: the human obtains and stores
personal game media outside any arr pipeline, with no acquisition workload, no
provider gate and no cluster-side catalog to maintain. Keeping a catalog and a
web workload in `media` adds identity, egress, backup and disclosure surface
without adding a capability the human does not already have.

A wider placement discussion remains open. This record does not decide it and
does not change the storage, namespace, capability or backup rules that govern
the other media legs.

## Decision

1. The games leg is retired. No library catalog, reader workload, DAT writer,
   publisher or other cluster workload for games is part of the target state.
   This decision creates no replacement acquisition workload.
2. Personal game media is owned locally and ingested by the human outside any
   arr pipeline. The cluster neither acquires, verifies, publishes nor
   catalogs it.
3. ADR-129 is superseded by this record. ADR-133 stays `Accepted`: this record
   partially supersedes only its §7 games example (DAT writer / read-only
   reader) and leaves ADR-133's general writer/reader boundary and every other
   section authoritative.
4. The larger off-cluster placement question stays a separate follow-up. ADR-114
   (single shared filesystem) and ADR-117 (media namespace PSS) are untouched;
   no new route, credential or workload class is introduced here.
5. Public material describing the retired leg is replaced by short generic
   stubs. No private location, concrete title, provider account or source
   guidance is recorded in the public tree.

## Consequences

### Positive

- The public tree stops describing an ingest path the operator does not run;
  the substantive material lives with the human's local media.
- No catalog workload means no extra identity surface, egress rule, secret
  payload, backup group or disclosure of personal preferences in the cluster.
- ADR-133's general boundary remains usable for every live media domain while
  its retired games example is explicitly marked as such.

### Negative / Trade-offs

- Readers following older guides must use the ADR chain rather than an
  in-repo runbook for local personal media; that is the intended boundary.
- Retrospective documentation links stay as stable stubs instead of being
  deleted, because history is append-only and links must not dangle.
- The wider placement decision is still open; this slice narrows the question
  but does not settle where all media ultimately lives.

## Related ADRs

- **Supersedes:** [ADR-129](129-arr-stack-games-leg.md) — the games leg it
  designed is retired; ADR-129's Context, Decision and Consequences remain as
  history.
- [ADR-133](133-acquisition-writers-and-read-only-readers.md) — partially
  superseded in §7 only (games writer/reader example); its Decision is
  unchanged and the general rule stays authoritative.
- [ADR-114](114-arr-stack-media-storage.md) and
  [ADR-117](117-media-capability-class-pss.md) — related, deliberately
  untouched by this retirement.

## References

- `odd/tasks/romm-retirement.md` — specs S1, S2, S4 and S6 for this work unit.
- `docs/adr/053-adr-lifecycle-standard.md` §2–§3 — supersession and immutability.
- `docs/adr/055-adr-governance-standard.md` §4 — mandatory ADR metadata.
