# ADR-082: Velero with Kopia as the Offsite File-Backup Plane

## Status

Accepted

- **Date:** 2026-10-15 (accepted 2026-11-25 after live proof; see the acceptance note below)
- **Supersedes:** none — related to ADR-047/052/067/104/145 (see Related ADRs)
- **Deciders:** Aner
- **Technical Domain:** Storage

## Context

No binding record explains the backup engine choice. The only prior note is a two-line TODO:

- `TODO.md:23-24` — `set up kopia on velero` / `restic was discarded; I'll use kopia in velero`

The as-built Velero release is not functional:

- `infrastructure/controllers/extended/storage/velero/base/helm-release.yaml:23` sets `uploaderType: kopia` with a `TODO: configure & set up kopia` comment above it — declared but never configured.
- `helm-release.yaml:32` points the BackupStorageLocation at `http://s3.athanor.home`, which has no Blocky mapping (ADR-073 notes it as likely unresolvable; backups suspect).
- `helm-release.yaml:60-61` commits literal `<YOUR_KEY>` / `<YOUR_SECRET>` placeholders instead of ESO credentials.
- `deployNodeAgent` is unset (chart default `false`), so Kopia/Restic data movement never runs.
- `helm-release.yaml:42-46` pins a CSI plugin initContainer at `velero-plugin-for-csi:v1.10.0`, a tag that does not exist, and the plugin has been merged into Velero core since 1.14.
- `infrastructure/controllers/extended/storage/velero/values-velero.yaml` (777 lines) vendors upstream values, against ADR-065 runtime-lookup rule.
- Live proof (2026-10-15 session): RustFS holds zero buckets, BSL unreachable, `velero-s3-creds` ExternalSecret shape (`token` key) does not match the HelmRelease `secretContents` shape.

The surrounding planes are already decided: Barman owns Postgres PITR to `s3://athanor-backups/<app>/` (ADR-052), buckets follow the ADR-047 4-bucket taxonomy, per-app credentials follow ADR-035, CNPG data lives on `longhorn-postgres` (ADR-023), and the Velero BSL is the workload-data offsite SSOT with Longhorn S3 target on-demand only (velero-backup-track Q3 decision).

Two questions must be locked before T2 implementation: (A) why Velero over every alternative, and (B) why Kopia over Restic.

## Decision

1. **Velero is the single offsite file-backup plane.** Kubernetes objects plus owned file PVCs go to RustFS via the Velero BackupStorageLocation. Barman keeps owning Postgres PITR; Longhorn keeps owning fast local rollback (snapshots) plus on-demand S3 for pre-upgrade and self-DR. No byte backed up twice.
2. **Kopia is the file-system data mover.** `uploaderType: kopia` stays. Restic as a Velero uploader is rejected. The T2 fix (node-agent on with resources, BSL to the canonical RustFS endpoint, ESO credentials, CSI initContainer removal, vendored values deletion) implements this decision; it does not revisit it.
3. **Schedules stay staggered for single-node I/O.** Barman 10:00, Velero 11:00, TTL 30d. Existing 02:00 schedules migrate at execution time after live verification.
4. **Revisit only on named triggers.** A Velero replacement lands upstream with S3-compatible CSI+FSB parity and a Flux-manageable chart; or Kopia is removed/deprecated by Velero upstream; or measured restore failures trace to the mover. Until then, alternatives stay rejected.

## Implementation note (2026-11-24)

The live Schedule cron was moved from `0 11 * * *` to `30 14 * * *` because the single node reboots in the 11:00–12:00Z window; all 22 Failed scheduled Backups landed 1–10 min after a boot (DNS/S3 refused). This is a timing mitigation, not a change to Decision item 3: ownership, mover and the 30-day TTL are untouched. The host reboot root cause stays tracked in `odd/tasks/velero-daily-schedule-reliability.md`. Historical Failed CRs must age out of the harness window or the check narrowed by an explicit follow-up; they are never deleted to hide the signal.

## Implementation note — acceptance (2026-11-25)

Status moves `Proposed` → `Accepted` on measured proof of Decision items 1-2, not on intent. Evidence: `uploaderType: kopia` with `deployNodeAgent: true` and no CSI initContainer; BackupStorageLocation `default` `Available`; node-agent Ready; a Completed `PodVolumeBackup` carrying a real Kopia `snapshotID`; `BackupRepository` Ready; restore drill in which restored bytes were read back from the scratch namespace (`PRAGMA integrity_check = ok`); CNPG PVCs excluded at resource level so Barman keeps sole Postgres ownership. The repeatable check is `tests/scripts/test-velero-kopia-plane.sh` (`fail=0`; its warnings are tracked in `docs/guides/velero-kopia-verification.md`, not hidden).

Acceptance covers the *decision*, not the plane's operational maturity. Three risks stay open and are tracked outside this ADR: the cluster-wide schedule is still pilot-scoped (one namespace), no "zero successful backups in 24h" alert exists yet, and the object-storage target shares the node's single NVMe, so it protects against deletion and corruption but not against losing the disk or the host (ADR-047's offsite mirror has no implementing manifest). The binding per-deployment rules that operationalize this decision live in `docs/conventions/backup-lanes.md`.

## Considered Options

### A. Velero vs alternatives

| Option | Verdict | Why |
|---|---|---|
| Velero + S3 BSL (chosen) | Accept | Free OSS CNCF, S3-compatible BSL to RustFS, CSI snapshots + pod-volume FSB in one controller, `Backup`/`Restore`/`Schedule` CRDs manageable by Flux, namespace/label filtering, namespace remap on restore, pre/post hooks for app-consistent backups |
| Veeam Kasten K10 | Reject | Commercial, paid support tiers, second operator + UI/DR machinery for a single node; nothing it buys (immutable exports, multi-cluster DR) is needed here |
| Trilio for Kubernetes | Reject | Same class as Kasten: enterprise continuous-restore and multi-tenancy, license cost, extra control plane; overkill against one-node RTO |
| Portworx PX-Backup | Reject | Tied to the Portworx storage ecosystem; cluster runs Longhorn, not Portworx |
| CloudCasa (SaaS for Velero) | Reject | External SaaS dependency for a plane that must work LAN-local; free tier is a UI over the same Velero+Kopia primitives |
| Longhorn `backupTarget` to S3 alone | Reject as primary | Kept on-demand only per Q3: no Kubernetes object backup, no cross-namespace filtering, no schedule/TTL CRDs; complements Velero, does not replace it |
| Plain restic/kopia cronjobs | Reject | File bytes only; no object backup, no CRD lifecycle, no restore remap; rebuilds what Velero already orchestrates |

### B. Kopia vs Restic inside Velero

| Axis | Kopia | Restic |
|---|---|---|
| Upstream direction | Default uploader since 1.10; Restic path deprecated and disabled for new backups from 1.15 | Dying path; staying means fighting upstream |
| Many small files (sqlite `/data`, configs — this homelab) | ~2x faster; repo 80 MB vs 3.3 GB in the 4M-empty-file case (parallelism 4-16 threads) | Slower, repo bloat from per-file overhead |
| Large datasets (10 GB / 900 GB) | Less time and less CPU in Velero perf guide | Needs 4x CPU to close the gap; timeouts at 1c2g on 900 GB |
| Single giant file (1 TB in 1 file) | Slower (no intra-file multipart; ~10.5h vs ~4h) | Wins this edge case |
| Memory at 2M files / 1c1g | OOM (needs node-agent resources, fixed in T2) | Survives at 904 MB but with 3.2 GB repo |

The single-giant-file edge case is not this cluster's workload. Owned canonical data here is thousands of small files (sqlite, linkding bookmarks, atuin history), where Kopia wins by up to 4x on multi-file throughput. The `TODO.md` one-liner was directionally right; this ADR makes it binding and records the trade.

## Consequences

### Positive

- **One offsite throat to choke:** BSL `s3://athanor-backups/<app>/velero/` per ADR-047 is the auditable SSOT; Barman and Longhorn lanes stop overlapping it.
- **Upstream-aligned mover:** Kopia default tracks Velero maintenance instead of a deprecated path.
- **GitOps-manageable:** CRD schedules, ESO credentials, and canonical endpoint keep the plane declarative and reviewable with L1-L4 gates plus a live backup+restore proof.

### Negative / Trade-offs

- **Node-agent cost:** Kopia needs real DaemonSet resources (OOM proven at 2M files on 1c1g); defaults are unsafe.
- **No at-rest encryption in Velero itself:** relies on RustFS/S3 provider options; ransomware immutability needs bucket policy/object-lock work later.
- **No GUI:** day-to-day is CLI (`velero` binary) until a UI need forces a revisit under the triggers above.
- **Single-file pathology:** a future single-multi-TB-file workload would favor Restic mechanics; reopen only with measured evidence.

## Related ADRs

- **Superseded reference:** the Context mention of `longhorn-postgres` (ADR-023) is superseded by [ADR-145](145-one-strict-local-stateful-storage-class.md): `longhorn-strict-local` is the single stateful class and CNPG PVCs opt out of Velero via `velero.io/exclude-from-backup: "true"` on `inheritedMetadata.labels`. The Context and Decision above stay as the immutability record.
- **Related:** [ADR-047](047-rustfs-s3-buckets-naming-convention.md) (4-bucket taxonomy), [ADR-052](052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md) (Barman lane we do not duplicate), [ADR-035](035-rustfs-s3-credentials-kvv2-path-standardization.md) (per-app credential paths), [ADR-023](023-dedicated-longhorn-storage-class-for-postgresql-cnpg.md) (CNPG exclusion class), [ADR-012](012-longhorn-storage-bind-mount.md) (Longhorn substrate), [ADR-065](065-retire-vendored-upstream-values.md) (no vendored values), [ADR-067](067-core-vs-extended-controller-tiers.md) (velero as extended capability), [ADR-073](073-path-standardization-family.md) (endpoint suspects), [ADR-079](079-headscale-storage-sqlite-over-postgres.md) (sqlite precedent lane)

## References

- Velero File System Backup Performance Guide (Kopia vs Restic matrices): https://velero.io/docs/v1.10/performance-guidance/
- CloudCasa Restic vs Kopia data-movement analysis (parallelism, 4x multi-file result): https://cloudcasa.io/blog/comparing-restic-vs-kopia-for-kubernetes-data-movement/
- Velero alternatives feature comparison (Kasten, Portworx, Trilio, CloudCasa): https://trilio.io/kubernetes-disaster-recovery/velero-alternatives/
- `TODO.md:23-24` — prior one-line kopia-over-restic note this ADR promotes to binding
- `infrastructure/controllers/extended/storage/velero/base/helm-release.yaml:17-61` — BSL endpoint, placeholder creds, CSI pin evidence
- `odd/tasks/velero-backup-track.md:57-76` — T1-T6 execution track (Q2 window, Q3 SSOT decisions)
