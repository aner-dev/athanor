# ADR-108: Snapshot Lanes — CSI VolumeSnapshot for On-Demand, Longhorn RecurringJob for Scheduled Retention

- **Status:** Proposed
- **Date:** 2026-11-01
- **Deciders:** Aner
- **Technical Domain:** Storage

## Context

`kind: VolumeSnapshot` is inert in this cluster: `VolumeSnapshot
forgejo-data-post17-20261031` (ns `forgejo`, class `longhorn-snap`) sat
110 s with `readyToUse=<none>`, zero `VolumeSnapshotContent`, zero events.
No `snapshot-controller` Deployment exists anywhere — only
`longhorn-system/csi-snapshotter` (the Longhorn sidecar). The CRDs and both
`VolumeSnapshotClass` objects (`longhorn-snap` `type: snap`,
`longhorn-bak` `type: bak`,
`infrastructure/controllers/core/storage/longhorn/base/storage/snapshot-class.yaml`)
already exist and ship via kustomize. The checked-in on-demand shape
(`apps/linkding/base/storage/volume-snapshot.yaml`, wired at
`apps/linkding/base/kustomization.yaml:20`) builds but can never become
ready without the controller. A native Longhorn `Snapshot` CR on the 50Gi
forgejo volume reached `readyToUse` in ~20 s, online, zero downtime — the
Longhorn scheduler works; the CSI lane is what's missing.

## Decision

**`kind: VolumeSnapshot` becomes real here; Longhorn RecurringJob keeps the
scheduled lane. Neither is deleted.**

| Lane | Mechanism | Why it, and not the other |
| --- | --- | --- |
| Scheduled local rollback | Longhorn `RecurringJob` (`snapshot` / `backup` tasks, groups, RETAIN) | A `VolumeSnapshot` is one object per volume per moment; it cannot express "daily, retain 7, group=app". Longhorn's own scheduler is the only place that retention exists |
| On-demand / portable / pre-upgrade | CSI `VolumeSnapshot` (needs `snapshot-controller`) | Standard API, GA since k8s 1.20, the only portable form: every cloud CSI driver (EBS, PD, Azure Disk, Ceph) exposes it, and every backup product (Velero, OADP, Kasten) speaks it |
| Offsite objects + owned file PVCs | Velero + Kopia (ADR-082, not yet deployed) | Already decided; needs `deployNodeAgent` and a working BSL, not a different snapshot API |

Cost of the decision: one upstream Deployment
(`kubernetes-csi/external-snapshotter` `snapshot-controller`) + RBAC. The
CRDs and both `VolumeSnapshotClass` objects already exist. Explicitly
**not** a Longhorn component — Longhorn ships only the `csi-snapshotter`
sidecar (handles `VolumeSnapshotContent`), never the cluster-wide
controller that turns a `VolumeSnapshot` into one.

Long-term optimum, functionality potential, production usage (the three
S4 questions): both lanes split as above is optimal; the CSI side has the
most headroom (`VolumeSnapshotContent` pre-provisioned restores,
restore-to-new-PVC without Longhorn internals, `VolumeGroupSnapshot`
beta for atomic multi-volume snapshots of `db` + `db-wal` pairs — no
Longhorn native equivalent); `VolumeSnapshot` is the most used in
production cloud envs by a wide margin (the Kubernetes API, not a vendor
object; RecurringJob is correct for Longhorn and portable to nothing).

## Consequences

### Positive

- On-demand / pre-upgrade snapshots become portable standard API instead
  of vendor-only objects; every future backup product speaks them.
- Scheduled retention stays where retention exists (Longhorn scheduler);
  no cron-shaped objects pretending to retain.
- `longhorn-snap` / `longhorn-bak` keep their meaning (local vs S3 deltas);
  no class churn.

### Negative / Trade-offs

- One more upstream controller to track (version pin pairs with the
  snapshot CRDs + k8s version; CRD ownership vs Helm `CreateReplace`
  needs a check before install).
- Group snapshots (`VolumeGroupSnapshot`) are beta (k8s 1.31+) —
  adopted when the API is stable here, not on day one.

## Related ADRs

- **Related:** [ADR-082](082-velero-kopia-backup-plane.md) (Velero owns
  transient CSI only; persistent/ops VSS stays Longhorn),
  [ADR-104](104-cnpg-class-governance-backup-ownership.md) (ownership
  SPLIT assembled in guide §5.3), [ADR-023](023-dedicated-longhorn-storage-class-for-postgresql-cnpg.md)
  (class governance half in 104).
- **Assembled in:** `docs/guides/storage-management.md` §5.3–§5.4
  (lane split + class naming).
