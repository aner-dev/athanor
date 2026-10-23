# ADR-093: Metrics Data Lifecycle

## Status

**Proposed**

- **Date:** 2026-10-21
- **Deciders:** Aner
- **Technical Domain:** Observability

## Context

The metrics plane has no stated lifecycle. Retention happens to be `3M`
because that is what the VMSingle manifest says, the PVC is 20Gi because
that is what fitted at the time, and cardinality has no ceiling at all: any
workload that starts emitting high-cardinality labels inflates the index
until the TSDB's memory budget breaks.

The consequences are not hypothetical. The TSDB was OOM-killed at a 128Mi
limit while holding its index in memory; a bigger index means the same
memory ceiling kills it sooner. Nothing in the repo says when a series is
allowed to exist, who decides to drop one, or what happens to the disk when
retention outgrows the volume.

The backup was the third hole. The metrics TSDB had **no working backup for
80 days**: the CronJob read `S3_ACCESS_KEY` from a Secret that never
carried that key, so the pod died with `CreateContainerConfigError` before
it started, and nothing watched the CronJob. The absence of a working
backup was invisible because the backup was the thing that was broken.

## Decision

1. **Retention is 3 months, stated, not incidental.** The VMSingle keeps
   `retentionPeriod: "3M"`. Three months covers a seasonal comparison and
   a post-incident investigation; beyond that, the answer to "what did the
   cluster look like in March" is the archive, not the TSDB.

2. **The cardinality ceiling is 50 000 active series.** Above it, the index
   stops fitting the memory budget the TSDB was sized for. The ceiling is
   a budget, not a promise: the alert
   (`MetricsCardinalityCeiling`, `vm_active_series > 50000`) fires at the
   line, and the response is the drop procedure below, not a bigger disk.

3. **Dropping a series is a reviewed change, not a runtime reflex.** A
   `metricRelabelConfigs` drop in a scrape object is a code change: it
   belongs in the same review as any other change to what the cluster
   reports. The procedure, the approver and the record live in
   [metrics-cardinality](../conventions/metrics-cardinality.md).

4. **The disk has an alert before it has a wall.** 85% of the PVC capacity
   raises `MetricsStorageNearFull`. Retention deletes the NEWEST data
   first when the volume fills, so the alert is not a formality: without
   it, the plane silently starts forgetting the present.

5. **The backup is daily, with a 24h RPO, and its freshness is asserted
   by a rule.** The CronJob runs at 03:00 and uploads a snapshot to
   `s3://athanor-backups/victoriametrics/`. The credentials arrive as an
   opaque **config file** (`victoriametrics-backup` / `RUSTFS_S3_CONFIG`),
   mounted into the pod and passed to vmbackup with `-s3.configFile` - never
   as environment variables and never on the command line. A backup whose
   age is unknown is not a backup, so `MetricsBackupStale` fires when the
   last successful run is older than 25 hours (one missed daily run is
   tolerated; two are not).

6. **A backup is only a backup if it can be restored.** The restore drill
   is part of the lifecycle, not an extra: `vmrestore` reads the latest
   snapshot into a scratch path, the steps and the measured RTO live in
   [observability-stack](../guides/observability-stack.md), and the drill
   never touches the live data directory.

## Consequences

### Positive

- **The retention and cardinality budgets are legible.** A new workload that
  wants to emit 10 000 extra series has to say so, and the answer is a
  review, not an OOM kill at 03:00.
- **The backup fails loudly.** The freshness rule and the CronJob's own
  history make "the backup stopped" a signal instead of a discovery.
- **The credentials stay out of the environment.** The S3 access keys live
  in a file, in a Secret, with the payload contract's shape.

### Negative / Trade-offs

- **The ceiling is a hard number on a soft reality.** 50 000 series is a
  budget for THIS cluster, on THIS hardware, with a 2Gi limit. A bigger
  node or a longer retention moves it; the number is only as good as the
  review that maintains it.
- **The restore drill costs cluster time.** It reads a snapshot and writes
  to a scratch path; run it deliberately, never as part of an incident.
- **The 25h window tolerates one missed run.** If the CronJob is skipped
  twice - two nights, a holiday, an operator disabling it - the rule fires.
  That is the intended trade: one miss is noise, two misses are a fact.

## Related ADRs

- **Related:** [ADR-092](092-absence-semantics-and-deadman-switch.md) (the
  absence semantics that make the stale-backup rule observable),
  [ADR-091](091-single-writer-collection-and-target-resolution.md) (the
  single writer whose output this lifecycle bounds),
  [ADR-016](016-victoriametrics-single-instance-architecture.md) (the
  single-instance architecture this refines),
  [ADR-047](047-object-storage-bucket-taxonomy.md) (the `athanor-backups`
  bucket the snapshots land in).
