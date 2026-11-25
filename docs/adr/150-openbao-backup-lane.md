# ADR-150: OpenBao Backup Lane — an Application Export, Not a Volume Copy

## Status

Accepted

- **Date:** 2026-11-25
- **Deciders:** Aner
- **Technical Domain:** Security & Secrets
- **Related:** ADR-033 (integrated Raft + pre-upgrade gate), ADR-082 (Velero+Kopia plane), ADR-047 (bucket taxonomy), ADR-148 (authority order for kind knowledge)

## Context

The cluster's backup standard (`docs/conventions/backup-lanes.md`) assigns every
byte to exactly one lane and forbids a second copy. OpenBao did not fit any lane,
and the coverage census recorded the consequence: it appeared to have no backup at
all until the measurement was corrected.

The real architecture is unusual and it is what makes the standard's lanes wrong
for it:

- **State is a live Raft log** on `data-openbao-openbao-0` (15Gi, Longhorn). A
  volume snapshot of that directory captures pages mid-write: crash-consistent at
  best, and actively dangerous at worst, which is why the manifest keeps the volume
  out of every Longhorn `RecurringJob` group on purpose.
- **The instance cannot open its own backup.** The seal is
  `transit auto-unseal` against a *separate* in-cluster OpenBao (`openbao-transit`),
  whose own 1Gi PVC holds `autounseal-key`. Restoring the main snapshot requires
  that second instance to exist and hold the same key.
- **Two pieces of the recovery chain are outside Git and outside every snapshot:**
  the transit token and the unseal key live in Kubernetes Secrets seeded by tofu.
- **The existing lane works but has never been drilled**, and it has already failed
  silently twice (a 24-day `ImagePullBackOff`, then two `Failed` Jobs).

Velero+Kopia would technically be able to adopt the Raft volume. That is exactly
the decision this ADR exists to prevent.

## Decision

1. **The Raft volume stays out of Velero and Kopia.** Velero must not adopt
   `data-openbao-openbao-0`, and no `kopia-velero` verdict is emitted for it. The
   application-consistent export is the lane: `openbao-snapshot-backup`
   (`bao operator raft snapshot save` → S3), daily at 10:00.
2. **`app-native-export` becomes a verdict in the closed set** (`backup-lanes.md`
   R1), used for a component that produces its own consistency-preserving export.
   OpenBao is its first member; the verdict exists so the next such component does
   not require reopening R1.
3. **The seal instance is a declared restore prerequisite, not an afterthought.**
   `openbao-transit`'s PVC keeps the Longhorn lane (crash-consistent, acceptable for
   that engine's state) and is recorded as a prerequisite in the restore procedure.
   The asymmetry — application-consistent for the main store, crash-consistent for
   the seal — is accepted and written down rather than hidden.
4. **Out-of-band material is part of the recovery contract.** The transit token and
   the unseal key are prerequisites of a restore, never part of a snapshot, and the
   procedure in `docs/guides/openbao-backup-strategy.md` must be executable using
   them. Storing them anywhere new is out of scope here.
5. **A recorded restore drill is required before this lane is called done**, and a
   "no successful snapshot in N days" alert is required with it. Until both exist,
   the lane is `declared`, never `proven`.
6. **The pre-upgrade gate is a gap to close, not a decision to reopen.** ADR-033
   decided it; the file it promised (`job-pre-upgrade-hook.yaml`) is not in the
   tree. This ADR records the absence as an implementation debt against an accepted
   decision, and forbids the README from claiming it until it exists.
7. **Generalisation, and its limit.** A component whose own tool exports a
   consistency-preserving artefact keeps that lane (rule for R1's exceptions). A
   component that merely *writes files* has no such claim and uses the standard
   lanes — "it has a CLI" is not an argument for a bespoke backup.

## Considered Options

| Option | Verdict | Why |
| --- | --- | --- |
| Raft-native snapshot as the lane (chosen) | **Accept** | Only artefact that is application-consistent; already implemented and completing |
| Velero+Kopia adopts the Raft volume | **Reject** | Captures a live Raft/BoltDB mid-write, duplicates bytes another lane owns (R2), and adds a second copy that can disagree with reality during a restore |
| Longhorn `RecurringJob` on the Raft volume | **Reject** | Same consistency defect, plus it makes the volume look protected in exactly the dashboards that cannot tell the difference |
| Back up only the Longhorn volume and skip the snapshot | **Reject** | A volume copy of a sealed store is not restorable without replaying the log; the export is strictly better and cheaper |
| Snapshot the transit instance with the same raft-native tool | **Not applicable** | Its backend has no export API; the volume lane is what exists, and the consequence is recorded as decision 3 |
| Store unseal material inside the backup | **Reject** | It would make the backup a credential store for itself — one artefact to steal, and the reason `-force` restores exist is that this pairing is fragile |

## Consequences

### Positive

- The lane is now named, documented and exempt *explicitly* from R2, instead of
  looking like an omission in a census.
- A future reader gets the real restore order (transit first, empty volume, active
  node, verify a value) instead of "the pod is Ready".
- The `app-native-export` verdict stops the next bespoke-export component from
  reopening this argument.

### Negative / Trade-offs

- **The restore has two roots, not one.** A lost transit volume plus a lost main
  volume means a forced restore with rebuilt seal material — a degraded path that
  must be rehearsed, not discovered.
- **RustFS holds the snapshot and shares the node's NVMe** with everything else
  (ADR-047's offsite mirror is still unimplemented), so this lane protects against
  deletion and corruption, not against losing the disk.
- **Two failure modes are still unaudited**: nothing alerts on a stale snapshot, and
  no drill is on record. Until both close, "OpenBao is backed up" is a claim about
  intent.

## Revisit triggers

- The pre-upgrade gate lands (ADR-033 satisfied) or is formally dropped — either
  way the README stops describing a file that is not there.
- `openbao-transit` gains a supported export, removing the crash-consistent
  asymmetry.
- A restore drill fails on seal compatibility — then the *material* handling
  (decision 4) is the defect, not the snapshot.
- An object-store destination off this node exists — then the retention/lifecycle
  question in the guide becomes decidable.

## References

- `docs/guides/openbao-backup-strategy.md` — the chain, the restore procedure, the measured state
- `docs/conventions/backup-lanes.md` — R1 (verdict set), R2 (no byte twice), R3 (failure domains), R7 (the alert this lane lacks)
- `odd/tasks/velero-backup-coverage.md` — the census that surfaced the gap and its own measurement error
- Upstream: `openbao.org/docs/commands/operator/raft/`, `openbao.org/docs/api/system/storage/raft/` (seal consistency and `-force`), `openbao.org/docs/configuration/seal/transit`
