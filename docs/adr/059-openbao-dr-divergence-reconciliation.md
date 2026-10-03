# ADR-059: Reconcile OpenBao DR Divergence (033 Lifecycle/Backup ↔ 039 Topology/Storage)

## Status

**Proposed**

- **Date:** 2026-10-03
- **Deciders:** Aner
- **Technical Domain:** Security, Secrets (OpenBao); Storage

## Context

Two Accepted records both describe OpenBao disaster recovery, and a reader comparing them sees an apparent contradiction: ADR-033 standardizes Raft snapshots offloaded to S3 (RustFS), while ADR-039 assigns disaster recovery to Longhorn CSI volume snapshots. The close plan (odd/tasks/adr-055-close-plan.md, Security section) flags this as a DR divergence requiring reconciliation with mutual `Related ADRs` and no `Supersedes` (indeterminate per ADR-053 §2).

The divergence dissolves once each record's scope is stated precisely, with file:line evidence:

- **ADR-033 owns the lifecycle/backup axis.** Its problem statement frames the need as FluxCD workflow safety plus "automated S3 snapshot offloading (RustFS), and an unskippable deployment safety gate" — see 033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md:9. Its Decision Outcome adopts "Integrated Raft Storage with Automated S3 Backups and Helm Pre-Upgrade Hooks" as "the cluster standard for OpenBao state management" — see 033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md:19, :22. Its DR standard is a cadence-and-gate rule: a daily `CronJob` executing `bao operator raft snapshot save` at 3:00 AM with the artifact offloaded to S3 (RustFS), plus a `helm.sh/hook: pre-upgrade` Job that aborts the deployment if the snapshot cannot be written to S3 — see 033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md:28-32. Its own Consequences claim "daily disaster recovery snapshots offloaded out-of-band to RustFS S3" as protection against non-downgradable schema changes — see 033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md:42-44. Nothing in ADR-033 fixes a replica count.
- **ADR-039 owns the topology/storage axis.** Its Context audits multi-replica Raft on a single-node cluster and finds no HA value, only WAL-synchronization I/O amplification and unseal complexity — see 039-openbao-raft-storage-architectural-change.md:9-11. Its Decision constrains OpenBao to a single replica (`replicas: 1`), using Raft strictly as a zero-dependency embedded storage engine (BoltDB) — see 039-openbao-raft-storage-architectural-change.md:17. Its DR sentence explicitly decouples recovery from application-level consensus and assigns it "entirely to the storage layer via Longhorn persistent volume snapshots and backup workflows" — see 039-openbao-raft-storage-architectural-change.md:19 — and its component table names Longhorn CSI Volume Snapshots as the DR implementation layer — see 039-openbao-raft-storage-architectural-change.md:21-25. Nothing in ADR-039 changes the backup cadence, the S3 offload, or the pre-upgrade gate.

This is the indeterminate case per ADR-053 §2: neither record reverses the other. ADR-033 never answers "how many replicas"; ADR-039 never answers "when do we snapshot or what blocks an upgrade." A `Supersedes` line in either direction would therefore be false — there is no reversal to record. The correct linkage is mutual `Related ADRs`, with both records keeping `Accepted` status.

## Decision

1. **Name the axis each record owns.** ADR-033 governs the lifecycle/backup axis: snapshot cadence (daily 3:00 AM plus pre-upgrade), snapshot mechanism (`bao operator raft snapshot save`), snapshot destination (S3 via RustFS), and the abort-on-failure upgrade gate. ADR-039 governs the topology/storage axis: replica count (1), storage engine role (embedded Raft/BoltDB, no quorum), persistence substrate (Longhorn CSI PVCs), and storage-layer recovery (Longhorn volume snapshots and backup workflows).
2. **State the coexistence rule.** The two DR mechanisms operate at different layers and protect against different failures:
    | Layer | Mechanism (owner) | Protects against | Recovery character |
    |-------|-------------------|------------------|--------------------|
    | Application / logical | Raft snapshot to S3 via RustFS ([ADR-033](033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md)) | Irreversible schema migration during upgrades; total local storage loss | Portable off-host artifact; unskippable pre-upgrade gate |
    | Storage / block | Longhorn volume snapshots ([ADR-039](039-openbao-raft-storage-architectural-change.md)) | Volume-level corruption; fast local rollback without quorum | Crash-consistent local state; independent of application consensus |
    ADR-033 already assumes Longhorn CSI PVCs underneath Raft (033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md:26) — the exact substrate ADR-039's snapshots operate on. The single-replica decision changes nothing about the snapshot cadence, and the S3 offload requires no multi-replica consensus. Both mechanisms stand simultaneously.
3. **Route readers explicitly.** "When do we snapshot, and what blocks an upgrade?" → consult ADR-033. "How many replicas, where does persistence live, and how do we recover the volume?" → consult ADR-039. "Which DR mechanism covers which failure?" → consult this record's table above.
4. **Link, do not supersede.** This record carries no `Supersedes` line. ADR-033 and ADR-039 each gain a `## Related ADRs` section pointing at each other and at this record. Both keep `Accepted` status — no status flip on either.
5. **Rewrite nothing.** This record states the axis split, the coexistence rule, and the reader routing. It does not restate, amend, or reinterpret the Decisions of ADR-033 or ADR-039.

## Consequences

### Positive

- **One answer for the apparent contradiction:** readers land here, see the S3-vs-Longhorn split is a layer split rather than a conflict, and are routed to the record that governs their question.
- **Historical integrity:** ADR-033 keeps its lifecycle/backup Decision and ADR-039 keeps its topology/storage Decision intact; the Related-ADRs lines carry the relationship.
- **No false supersession:** the indeterminate case stays indeterminate — no fabricated reversal chain for future status scans to misread.
- **Both recovery planes stay authoritative:** the off-host S3 copy (upgrade safety, site loss) and the local Longhorn snapshots (fast volume recovery) remain jointly load-bearing without either being mistaken for the whole DR strategy.

### Negative / Trade-offs

- **Two-record lookup:** DR questions require consulting both ADR-033 (cadence, destination, gate) and ADR-039 (topology, volume recovery); this record is a router, not a substitute.
- **Operational pairing is implicit:** neither ADR-033 nor ADR-039 specifies how the two planes are exercised together (e.g., restore precedence, snapshot retention alignment); that runbook detail lives outside the ADR scope.

## Related ADRs

- **Related:** [ADR-033](033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md) (Accepted), [ADR-039](039-openbao-raft-storage-architectural-change.md) (Accepted)
- **Governed by:** [ADR-053](053-adr-lifecycle-standard.md), [ADR-055](055-adr-governance-standard.md)
