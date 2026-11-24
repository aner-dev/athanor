# ADR-104: CNPG Class Governance + Backup Ownership Arbiter

- **Status:** Superseded by ADR-145 (unified strict-local class; class-name skip rule retired)
- **Date:** 2026-10-29
- **Deciders:** Aner
- **Technical Domain:** Storage
- **Supersedes:** ADR-023 (partial — class-governance half only; performance rationale survives)

## Context

Three drifts block the storage plane (`odd/tasks/storage-management.md` S3, T0 evidence):

1. All three CNPG Clusters pin `longhorn-strict-local`
   (`apps/forgejo/base/storage/database-postgres.yaml:56,61`,
   `apps/linkding/base/storage/database-postgres.yaml:40,44`,
   `apps/atuin/base/storage/cluster-postgresql.yaml:18`)
   while ADR-023 mandates `longhorn-postgres`. The classes are
   parameter-identical today (`storage-classes.yaml`: both Retain /
   WaitForFirstConsumer / replicas 1 / ext4 / strict-local /
   disableRevisionCounter) — drift is governance + Velero skip-rule
   correctness, not performance.
2. `apps/forgejo/base/storage/database-postgres.yaml:16-17` carries
   `athanor.io/velero-backup: snapshot-daily` +
   `athanor.io/rustfs-backup: bucket-sync` alongside Barman, against
   ADR-082 "no byte twice". `docs/guides/labels-taxonomy.md:74-75`
   records both as `reserved-pending` with zero readers — dead labels.
3. "Velero owns VSS" was overturned by upstream research (T1): Velero
   owns transient CSI snapshots only (cascade-delete on backup delete,
   data-movement required for offsite bytes); Longhorn owns
   persistent/ops VSS. Normative rule now lives in
   `docs/guides/storage-management.md` §5.3 (SPLIT + 5-lane WHEN table).

Related fixes already landed: linkding VSS → `longhorn-snap` and atuin
Barman floor, commit `053ba20a` (T4).

## Decision

1. `longhorn-postgres` is the SOLE class for CNPG `storage` + `walStorage`.
   `longhorn-strict-local` stays for single-node sqlite/canonical file
   state only. Velero volumePolicies match exactly `longhorn-postgres`
   for the CNPG skip rule.
2. Remove both forgejo-db dead labels (no readers, Barman owns the bytes).
   Never re-add intent labels without a wired reader.
3. Ownership = SPLIT, per guide §5.3 (binding reference, not restated):
   Velero+Kopia → objects + owned file PVCs offsite (transient CSI only);
   Longhorn → local rollback (`longhorn-snap`) + on-demand/weekly S3
   (`longhorn-bak`); Barman → sole Postgres PITR. No byte twice.
4. Migration `strict-local` → `longhorn-postgres` follows guide §5.8
   (PVCs immutable: Barman-verified PITR restore into new volumes,
   cutover, then delete old PVC/PV; `existingClaim`-first per ADR-098).
5. `velero-backup-track` promotion (T4b) implements the Velero half;
   this ADR does not author Backup/Schedule manifests.

## Consequences

### Positive

- One class name for the skip rule; governance matches manifests.
- Dead labels gone; taxonomy `reserved-pending` stops leaking into manifests.
- Transient-vs-persistent VSS confusion closed by reference to §5.3.

### Negative / Trade-offs

- Migration needs one Barman PITR per app (3× restore drill, single-node I/O stagger).
- Partial supersession adds a chain entry to maintain (INDEX + §2 links).

## Related ADRs

- **Partially supersedes:** [ADR-023](023-dedicated-longhorn-storage-class-for-postgresql-cnpg.md)
  (class-governance half; its strict-local/1-replica performance rationale survives)
- **Related:** [ADR-082](082-velero-kopia-backup-plane.md) (no-byte-twice + Kopia;
  refined, not replaced), [ADR-052](052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md)
  (Barman lane), [ADR-047](047-rustfs-s3-buckets-naming-convention.md) (buckets),
  [ADR-098](098-helm-managed-pvc-lifecycle-keep.md) (migration hygiene)
- **Assembled in:** `docs/guides/storage-management.md` §5.3, §5.8
