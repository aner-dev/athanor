---
name: pvc-mutation
description: >
  Trigger: resize a PVC, grow or shrink a volume, change a StorageClass,
  recreate a PVC, migrate a volume, move a claim from the chart to Git
  (existingClaim), "the PVC is immutable", stuck resize, Released PV,
  reclaimPolicy, VolumeSnapshot as dataSource, PVC clone, or any request to
  mutate storage that already holds data. Operates the cutover contract in
  docs/conventions/storage-pvc-lifecycle.md and ADR-152: classify the
  operation, prove the copy, switch, and only then delete. Never improvises.
license: Apache-2.0
---

# PVC mutation

A PVC's interesting fields are immutable, so "change this volume" is never an edit —
it is a **cutover**: build the new volume beside the old one, prove the bytes, switch,
soak, then delete. This skill is the agent-facing procedure for that. The normative
text is `docs/conventions/storage-pvc-lifecycle.md` §"Deliberate mutation" (ADR-152);
this file is the order of operations and the stop conditions.

## Hard rules

- **Never `kubectl edit pvc`, never hand-patch a spec field.** The API rejects the
  ones that matter, so the attempt reads as success while nothing changed.
- **Never delete first and recreate with the same name.** A recreated PVC is a
  different volume; the old bytes remain under a `Released` PV that nothing mounts.
- **Never copy a live writer.** Quiesce the consumer (scale to zero or `Recreate`
  with the old pod gone) *before* the copy. A running sqlite/raft copy is
  crash-consistent at best.
- **A cutover without a snapshot is not allowed** when the class supports one. The
  snapshot is the rollback, not the migration.
- **This is a data-loss-capable operation.** Present the plan (old claim, new claim,
  copy path, verification, rollback, downtime window) and get a go-ahead before
  creating the new claim. Small edits inside the plan are yours; the plan itself is
  the human's decision.
- **The old claim is deleted last**, after the new one is bound, the app has written
  to it, and one backup cycle passed.

## 1. Classify before touching anything

| Intent | Operation | Cutover? |
| --- | --- | --- |
| "make it snapshotted / in a Longhorn group" | **relabel** the PVC | no |
| "it needs more space" | **grow** (`allowVolumeExpansion: true`) | no — but verify the filesystem grew |
| "different class / access mode / volume mode" | **cutover** | yes |
| "it needs less space" | **cutover** to a smaller claim | yes — there is no shrink |
| "the chart owns it, Git should" | **cutover** with `existingClaim` | yes |
| "start over" | **delete** — the PV's `reclaimPolicy` decides whether the bytes survive | yes, and irreversible under `Delete` |

Measured constraints: the five `longhorn-*` classes allow expansion; both
`local-path-*` classes do not, so a `local-path` volume can only be migrated.
`storageClassName`, `accessModes`, `volumeMode`, `selector`, `dataSource` and
`volumeName` are immutable once bound.

## 2. The sequence

1. **Snapshot** — `VolumeSnapshotClass/longhorn-snap` for local rollback,
   `longhorn-bak` when the old volume must outlive the node. Wait for
   `readyToUse: true` before anything else.
2. **New claim beside the old** — `dataSource: VolumeSnapshot` or a PVC clone, in the
   target class, with `helm.sh/resource-policy: keep` if Helm ever templates it.
   ⚠️ `dataSource` is **unproven in this repo**: snapshots are created routinely, but
   no PVC has ever been created *from* one. If it fails, stop and fall back to a copy
   Job (consumer quiesced) rather than "trying another way" on live data.
3. **Verify bytes and application** — `du -sb` plus a file count or tree hash between
   old and new; then the app's own check (sqlite `PRAGMA integrity_check`,
   `pg_dump`/restore, one record read). Record the numbers.
4. **Quiesce** — scale the consumer to zero or let `Recreate` remove the old pod.
5. **Switch** — the workload's claim reference (`existingClaim`) or the `pvc.yaml`
   owner moves to the new claim, through Git, never a live patch
   (`storage-pvc-lifecycle.md` freeze rule).
6. **Soak** — one reconcile plus one backup cycle with the old claim still present.
7. **Delete the old claim**, then the old PV if it went `Released` with `Retain`, and
   finally the Longhorn volume — the same three-step cleanup that actually reclaims
   disk rather than leaving a `Released` PV behind.

## 3. The trap that makes this class dangerous

A cutover can *look* finished and be empty: pod `Running`, PVC `Bound`, and the
volume freshly provisioned with nothing in it. That is why step 3 is a byte
comparison and step 5 is a binding check (`spec.volumeName` points at the **expected**
PV, not just at some PV), and why a young PVC after a storage change is a red flag,
not a success.

## 4. When the operation is really "protect this volume"

The Longhorn recurring-job group is a **PVC label**
(`recurring-job-group.longhorn.io/<group>=enabled`). If the claim is chart-created and
the chart exposes no way to add labels, a cutover to a Git-owned claim is the durable
fix — but labelling the **Longhorn Volume object** by hand protects it immediately,
with drift. Prefer: stopgap label + a tracked cutover, and never let the stopgap become
the record.

## Evidence to return

Per operation: the classified intent, the snapshot name and `readyToUse`, the old and
new claim with their PVs, the byte/`du` comparison, the application-level check, the
binding check after the switch, and the final deletion order. If any step was skipped,
say which and why — a cutover with an unrecorded skipped step is indistinguishable
from one that lost data.

## References

- `docs/conventions/storage-pvc-lifecycle.md` — the normative checklist, including the prune/freeze rules this skill assumes
- `docs/adr/152-storage-mutations-are-cutovers.md`, `docs/adr/098-helm-managed-pvc-lifecycle-keep.md`, `docs/adr/145-one-strict-local-stateful-storage-class.md`
- `docs/conventions/longhorn-recurring-jobs.md` — the label groups, and why `default` is rejected
- `docs/research/storage-recoverability-taxonomy.md` — what "prove the copy" has to prove
