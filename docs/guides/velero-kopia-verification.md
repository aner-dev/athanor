# Velero + Kopia done-ness verification

Status: Accepted runbook. Date: 2026-11-24.
Audience: operator deciding whether the backup plane is ready, and reviewer checking that claim.

**Answer:** run `tests/scripts/test-velero-kopia-plane.sh`. `fail=0` means every hard invariant of the plane holds. `warn>0` means the plane can back up and restore, but an operational risk remains; `--strict` turns warnings into a non-zero exit.

## Quick path

```sh
# Read-only invariant check
tests/scripts/test-velero-kopia-plane.sh

# Same plus a temporary live Backup that must produce a Kopia PVB
tests/scripts/test-velero-kopia-plane.sh --probe

# Treat every warning as a blocker (CI-style)
tests/scripts/test-velero-kopia-plane.sh --strict
```

The probe creates a `velero-doneness-probe-*` Backup of `headscale-system`, waits for `Completed`, asserts at least one `PodVolumeBackup` with `uploaderType: kopia`, and deletes the probe. It never creates a Restore or touches application data.

## Hard invariants (FAIL)

| Layer | Assertion | Why |
| --- | --- | --- |
| Storage location | `backupstoragelocation/default` is `Available`; at least one VSL exists | Control plane can reach object storage |
| Controllers | Velero deployment 1/1 Ready; node-agent DS Ready on every node | Server and data mover are running |
| CRDs | ≥13 `velero.io` CRDs | Offsite plane objects can be reconciled |
| Secret + network | ESO `velero-backup` Ready; Velero pods and namespace carry S3 lane labels; RustFS egress CCNP valid | Credentials and egress path exist without printing values |
| Manifest | `uploaderType: kopia`, `deployNodeAgent: true`, no CSI initContainer, `upgradeCRDs: false` | Kopia is the mover and CRDs are owned by GitOps |
| Data mover | ≥1 Completed `PodVolumeBackup` with a `snapshotID` and uploader `kopia` | Bytes actually moved, not just object metadata |
| Repository | ≥1 `BackupRepository` in `Ready` | Kopia repository is usable |
| Schedule | `headscale-daily-file-offsite` Enabled at `0 11 * * *` | Cron lane is wired and staggered before 12:00 |
| Exclusion | every CNPG PVC has `velero.io/exclude-from-backup=true` | Barman keeps sole ownership of Postgres bytes |

## Warnings (not fake PASS)

| Warning | Measured evidence | Meaning |
| --- | --- | --- |
| Failed Backup CRs | 22 Failed vs 7 Completed in the current cluster | Daily schedule is not reliable yet: failures are `HeadObject` DNS/connection-refused during node-level restarts. A manual backup works; the cron does not. |
| Maintenance job errors | `BackupRepository.status.message` was `error to build maintenance job: Deployment.apps "velero" not found` | Root cause: Velero 1.14 hardcodes the maintenance Deployment name `velero`, while the Flux HelmRelease rendered `velero-velero`. Fixed by `fullnameOverride: velero`; both repositories now show `<none>` and their maintenance jobs complete. |
| Restore proof | Recorded below, not a live CR (probe deletes its objects) | Restores were proven by drill, but no Restore object is kept as a permanent artifact. |
| Controller stall | Observed twice when many PVR/Backup objects were deleted in sequence | New Restore CRs sat with no `.status` and no logs until `kubectl rollout restart deployment/velero -n velero`. |

`fail=0 warn=0` is the only honest “fully done” state. Today this cluster is **operationally capable but not fully done**: backup and restore work; the repository-maintenance warning was closed by `fullnameOverride: velero` (harness now `fail=0 warn=1`), while schedule reliability remains open.

Observed run on 2026-11-24 after the storage-convergence merge: `fail=0 warn=2`; the probe Backup completed and produced 4 Completed Kopia PVBs with `uploaderType: kopia`. The two warnings are the ones listed above and are deliberately not hidden. A previous probe run failed only because the Velero server had stalled; `kubectl rollout restart deployment/velero -n velero` cleared it. That stall is itself part of the reliability warning.

## Restore proof on record (2026-11-24)

- Backup `headscale-postmerge-proof`: `Completed`, 58/58 items, with four Completed Kopia PVBs (`data`, `socket`, and two `certs`) carrying snapshot IDs.
- Restore `headscale-postmerge-restore` into scratch namespace `velero-verify-final`: the `data-headscale-sample-0` volume contained `db.sqlite`, `db.sqlite-shm`, `db.sqlite-wal`, `derp_server_private.key` and `noise_private.key`.
- SQLite check on the restored files: `integrity ok`; tables include `database_versions`, `migrations`, `users`, `pre_auth_keys`, `api_keys`.
- An earlier `headplane` drill proved the same pattern with `hp_persist.db` (65536 bytes, `integrity ok`) after the Velero controller was restarted.
- Scratch objects were deleted after each drill; no application data was overwritten.

## Next step

Close the remaining warning by fixing the host/node restarts that break the 11:00 schedule. Then rerun with `--strict`; only that result should be reported as “everything done”.
