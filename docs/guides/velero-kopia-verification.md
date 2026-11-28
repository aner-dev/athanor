# Velero + Kopia done-ness verification

Status: Accepted runbook. Date: 2026-11-24.
Audience: operator deciding whether the backup plane is ready, and reviewer checking that claim.

**Answer:** run `tests/scripts/test-velero-kopia-plane.sh`. `fail=0` means every hard invariant of the plane holds. `warn>0` means the plane can back up and restore, but an operational risk remains; `--strict` turns warnings into a non-zero exit.

This harness is the Velero-specific **L6 post-reconcile behavioral check** defined by [Testing & Validation](testing-and-validation.md). It does not replace L1–L4 validation or the pre-PR testing contract; it answers what only a cluster can answer once `main` has reconciled. Its hard invariants are **GATE**; its two current WARNs are **SIGNAL** until their own lanes close.

## Where this fits in the cluster testing standard

| Cluster layer / gate | Velero + Kopia application | Owner | Status here |
| --- | --- | --- | --- |
| L1 syntax + extended | YAML and Flux fields of the HelmRelease, Schedule, CRDs and ESO overlays | `validate-yaml.sh` | covered upstream by the repo gate; not re-run by this harness |
| L2 render | `kustomize build` of `infrastructure/crds/system`, velero controller and app overlays | `validate-kustomize.sh` | GATE in CI; the harness reads the rendered live object instead |
| L3 schema | rendered `Backup`, `Schedule`, `PodVolumeBackup`, `BackupRepository` CRs | `validate-kubeconform.sh` | GATE in CI; 13 vendored `velero.io` CRDs checked live |
| L4 policy | privileged PSS on the velero namespace, S3 lane labels, no dead capability labels | CCNP + namespace contract | **GATE** in this harness (PSS, labels, CCNP valid) |
| L6 server-side | `kubectl apply --dry-run=server` pre-merge; live objects post-merge | Flux / live cluster | pre-merge substitute; post-merge this harness reads `status` and behavior |
| L6 backup behavioral | did bytes reach object storage, and can they be read back? | this script + documented restore drill | **GATE** for a Completed Backup with a Kopia PVB; **SIGNAL** for reliability warnings |
| Envelope pre-PR (`testing:contract`) | `mise run testing:contract` with the lane's declared `CONFORMANCE_CLUSTER` | lane | `INCOMPLETE` offline is fail-closed, **not** a pass; k3d/live halves are required for `PASS` |
| Plan pre-PR (`testing:workload`) | `mise run testing:workload` for `odd/<feat>/testing-plan.md` | lane | `FILLED` means a filled plan exists, never that the workload passed |

Fail-closed reading: an `INCOMPLETE` contract verdict cannot be reported as green, and `fail=0 warn=2` here cannot be reported as “fully done”. The lane order lives in `docs/conventions/verifier-registry.md` §“Where the testing contract runs”.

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
| Schedule | `headscale-daily-file-offsite` Enabled at `30 14 * * *` | Cron lane is wired, staggered after Barman 10:00 and moved off the node-reboot window |
| Exclusion | every CNPG PVC has `velero.io/exclude-from-backup=true` | Barman keeps sole ownership of Postgres bytes |

## Warnings (not fake PASS)

| Warning | Measured evidence | Meaning |
| --- | --- | --- |
| Failed Backup CRs | 22 Failed vs 7 Completed in the current cluster | Daily schedule is not reliable yet: failures are `HeadObject` DNS/connection-refused during node-level restarts. A manual backup works; the cron does not. |
| Maintenance job errors | `BackupRepository.status.message` was `error to build maintenance job: Deployment.apps "velero" not found` | Root cause: Velero 1.14 hardcodes the maintenance Deployment name `velero`, while the Flux HelmRelease rendered `velero-velero`. Fixed by `fullnameOverride: velero`; both repositories now show `<none>` and their maintenance jobs complete. |
| Restore proof | Recorded below, not a live CR (probe deletes its objects) | Restores were proven by drill, but no Restore object is kept as a permanent artifact. |
| Controller stall | Observed twice when many PVR/Backup objects were deleted in sequence | New Restore CRs sat with no `.status` and no logs until `kubectl rollout restart deployment/velero -n velero`. |

`fail=0 warn=0` is the only honest “fully done” state. Today this cluster is **operationally capable but not fully done**: backup and restore work; the repository-maintenance warning was closed by `fullnameOverride: velero` (harness now `fail=0 warn=1`), while schedule reliability remains open.

Both warnings have their own fix lane and testing plan: `odd/tasks/velero-daily-schedule-reliability.md` (node-level DNS/RustFS outage) and `odd/tasks/velero-kopia-maintenance-job.md` (deployment-name mismatch, closed by `fullnameOverride: velero`). Do not close a warning with a prose note; close it with a `--strict` run that reaches `fail=0 warn=0`.

Observed run on 2026-11-24 after the storage-convergence merge: `fail=0 warn=2`; the probe Backup completed and produced 4 Completed Kopia PVBs with `uploaderType: kopia`. The two warnings are the ones listed above and are deliberately not hidden. A previous probe run failed only because the Velero server had stalled; `kubectl rollout restart deployment/velero -n velero` cleared it. That stall is itself part of the reliability warning.

## Restore proof on record (2026-11-24)

- Backup `headscale-postmerge-proof`: `Completed`, 58/58 items, with four Completed Kopia PVBs (`data`, `socket`, and two `certs`) carrying snapshot IDs.
- Restore `headscale-postmerge-restore` into scratch namespace `velero-verify-final`: the `data-headscale-sample-0` volume contained `db.sqlite`, `db.sqlite-shm`, `db.sqlite-wal`, `derp_server_private.key` and `noise_private.key`.
- SQLite check on the restored files: `integrity ok`; tables include `database_versions`, `migrations`, `users`, `pre_auth_keys`, `api_keys`.
- An earlier `headplane` drill proved the same pattern with `hp_persist.db` (65536 bytes, `integrity ok`) after the Velero controller was restarted.
- Scratch objects were deleted after each drill; no application data was overwritten.

## The offsite leg's restore drill (B2 + rclone crypt)

This is the drill `docs/conventions/backup-classes.md` **B9** requires and
`docs/conventions/cloud-storage-transport.md` T13/T14 make possible: **decrypt
one object from B2 on a fresh device, using only the air-gapped copy of the
passphrase.** It is a GATE for the offsite leg (not for Velero): a ciphertext
copy whose key has never opened an object is a copy nobody has proven, and a
wrong paper copy fails at exactly the moment the cluster is gone.

**Run it at the flip, quarterly, and after any key change.** The quarterly slot
aligns with rung 2's budget — one object, not the prefix
(`docs/conventions/cloud-storage-transport.md` §9.2).

| Stage | On the fresh device | Expected |
| --- | --- | --- |
| 1 — isolation | a machine that has never held the cluster's `rclone.conf`, OpenBao token or SSH key; the air-gapped copy in hand, nothing typed from a transcript | no credential from the cluster is present |
| 2 — binary | install the pinned rclone (`rclone version` prints the build the mirror runs, 1.76.0) | a version, not a package manager's latest |
| 3 — key, locally | `read -s "PW?passphrase: "; printf '%s' "$PW" \| rclone obscure -` — obscure the paper copy **on this device**, never fetch the obscured value from OpenBao | an obscured value in this shell only (`unset PW`) |
| 4 — destination | configure the `crypt` remote **and** the `b2` remote from `RCLONE_CONFIG_*` variables (T10): `REMOTE=<b2 remote>:<bucket>`, `FILENAME_ENCRYPTION=standard`, `DIRECTORY_NAME_ENCRYPTION=false`, `PASSWORD=<stage 3>`; the B2 credential is one with `readFiles` — the human-held pruner key, since the cluster's mirror key is not exported | `rclone listremotes` shows both; no config file is written |
| 5 — key opens the bucket | through the wrapper if the repo is present (`scripts/cloud-transport.sh lsf <crypt>:/ --dirs-only`), `<crypt>:<date>/` | the dated prefixes list, and the names **decrypt** — a wrong passphrase fails here, loudly, instead of at restore time |
| 6 — one object, read back | `scripts/cloud-transport.sh copy <crypt>:<date>/<one object> /tmp/drill/` (a human read-only read; if the device has no repo, say so in the record and use `rclone copy` read-only) | the object lands at its plaintext name and size |
| 7 — the object opens | `<plaintext name>` actually opens: `gzip -t`, `file`, `sqlite3 … .tables`, or the dump's own tool — **not** "it exists and is the right size" | the content verdict, in one line |

Record on the drill line: date, device (not a hostname that identifies the
cluster), the object's plaintext path, its ciphertext and plaintext sizes, the
stage-7 verdict, and "key: air-gapped copy". **Never record the passphrase, its
obscured form, or the B2 key.**

What it does not prove: that the whole prefix restores, or that every producer's
key is still held (a Kopia restore additionally needs the Kopia password —
double encryption means two keys, `docs/conventions/cloud-storage-transport.md`
§9.1). A full-prefix restore is a separate drill under `backup-lanes.md` R5.

Failure fingerprints, and none of them is ambiguous:

| Symptom | Meaning |
| --- | --- |
| `Failed to decrypt` on every name | the paper copy is wrong, or `password2` was set on the remote and is not in the copy |
| names decrypt, one object fails to open | the provider mangled that object — read the rung-2 result for that prefix before assuming the key |
| `401`/`403` from B2 | the credential, not the key: the drill is testing the wrong thing and must be restarted |
| the prefix lists but is empty | the mirror wrote nothing under that date; a failed run, not a bad key |

## Next step

The host/root cause is still open: the node reboots almost daily in the 11:00–12:00Z window, which is why the cron moved to 14:30 as a GitOps mitigation (`odd/tasks/velero-daily-schedule-reliability.md`). Durable close needs host journal/timer evidence, seven consecutive Completed scheduled Backups, and zero Failed CRs in the harness window — the 22 historical Failed CRs must age out of the 30-day TTL or the check must be narrowed by an explicit follow-up; never delete them to hide the signal. The maintenance warning is a separate lane (`odd/tasks/velero-kopia-maintenance-job.md`) and must also be closed before `warn=0`. Then rerun with `--strict`; only that result should be reported as “everything done”.
