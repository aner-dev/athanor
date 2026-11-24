# ADR-145: One Strict-Local StorageClass for Stateful Workloads

## Status

Accepted

- **Date:** 2026-11-24
- **Deciders:** Aner
- **Technical Domain:** Storage
- **Supersedes:** ADR-104 (CNPG Class Governance + Backup Ownership Arbiter)
- **Related ADRs:** ADR-023 (historical dedicated-class rationale), ADR-041 (anti-sprawl), ADR-082 (no-byte-twice backup boundary), ADR-098 (PVC lifecycle and rollback)

## Context

ADR-023 created `longhorn-postgres` as a dedicated class for CNPG data and WAL. ADR-104 partially superseded its governance half, kept its performance rationale, and made the class name the key for a Velero skip rule. The owner reversed that direction on 2026-11-24:

> "si es lo mas optimo convertir a strict-local, hagamos eso, no importa que requiera cambios across many workloads. Lo que importa es tomar la decision mas robusta y logica de storage management standard, asi que con ese criterio decidi e implementá"

The evidence map (`odd/tasks/storage-class-convergence.md`, T1) measured:

- `longhorn-postgres` (`infrastructure/crds/system/storage-classes/storage-classes.yaml:95-104`) is field-for-field identical to `longhorn-strict-local` (`:63-72`): `driver.longhorn.io`, `Retain`, `WaitForFirstConsumer`, expansion enabled, one replica, `ext4`, `dataLocality: strict-local`, revision counter off. A separate name therefore carries no different behaviour.
- ADR-023 names a global `longhorn` baseline that is not in the StorageClass SSOT, and its two "deviations" already exist on `longhorn-strict-local`. ADR-104 is `Proposed`, conflicts with Accepted ADR-041's anti-sprawl rule, and the guide records the reason as "governance + Velero skip-rule correctness, not performance" (`docs/guides/storage-management.md:275-276`).
- No `volumePolicies` ConfigMap, flag, or CRD field exists in the repo. The skip rule is comment-only (`storage-classes.yaml:89-91`, `file-daily.yaml:17`), so retiring the class name does not remove a working control.
- Only Miniflux declares `storageClass: longhorn-postgres` (`apps/miniflux/base/storage/cluster-postgresql.yaml:13,17`); Forgejo, Linkding and Atuin already use `longhorn-strict-local`.
- The live Miniflux CNPG has 5Gi data + 3Gi WAL PVCs on `longhorn-postgres`, but declares no Barman stanza, no backup payload and no `ScheduledBackup`. There is no restorable source for a PITR cutover yet.

## Decision

1. `longhorn-postgres` is retired. Delete the StorageClass object and repoint every CNPG `storage` and `walStorage` stanza to `longhorn-strict-local`. One class name covers single-node sqlite, file state and CNPG volumes; distinctions live in PVC names, namespaces and backup ownership, not in duplicate parameters.
2. The class-name Velero skip rule is withdrawn. CNPG PVCs are excluded from Velero filesystem backups with `velero.io/exclude-from-backup: "true"` propagated through each CNPG Cluster's `inheritedMetadata.labels`. This is a real label consumed by Velero, unlike the comment-only `volumePolicies` claim.
3. Barman remains the sole Postgres PITR plane and the "no byte backed up twice" rule of ADR-082 stays authoritative. Longhorn owns local rollback; Velero owns objects and owned file PVCs.
4. Existing Miniflux volumes are not rewritten in place: PVC classes are immutable. Cutover requires a verified Barman backup and restore into fresh `longhorn-strict-local` volumes, consumer-path verification, then deletion of old PVC/PV objects per guide §5.8 and ADR-098. Until a Miniflux backup payload and restore proof exist, the live migration is blocked; manifest convergence and this decision land first.
5. ADR-023 remains load-bearing history and is not edited. ADR-104 is superseded by this record; the INDEX chain is `023 → 104 → 145`.

## Consequences

### Positive

- One class to reason about; no duplicate parameter profiles and no sprawl tax.
- The backup exclusion is an actual label on the objects, auditable with `kubectl`, instead of a comment about a ConfigMap that does not exist.
- Reversing the migration direction removes the need for three planned PITR cutovers that had no backup source.

### Negative / Trade-offs

- Miniflux must receive a human-approved backup payload and one restore drill before its live PVCs can move; until then the repo declares `strict-local` while the live PVCs still say `longhorn-postgres`, a documented transient drift.
- Deleting the StorageClass object before that cutover would leave future PVCs Pending; deletion order is part of the execution gate, not an afterthought.
- Research and task documents that used the class name as a plan assumption need factual updates; their historical logs stay untouched.

### Post-implementation note (2026-11-24)

The Context above records the pre-cutover state and is preserved per ADR-053 §3. It was subsequently resolved: a bucket-scoped Barman payload was approved, `miniflux-barman-proof` completed, a scratch restore matched the source row counts, and the canonical Miniflux PVCs were recreated on `longhorn-strict-local` before the old ones were deleted. The app is 1/1 Running; new WALs use `s3://athanor-backups/miniflux/converged/`. The `flux-system` root Kustomization stays suspended until this decision reaches `forgejo/main`.
