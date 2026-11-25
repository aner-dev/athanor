---
name: velero-backup
description: >
  Trigger: velero, kopia, backup failed, BackupStorageLocation unavailable,
  PVB, PodVolumeBackup, BackupRepository, restore drill, exclude a PVC from
  backup, is this workload backed up, backup coverage gap, node-agent.
  Operate and verify the Velero + Kopia plane on the athanor homelab: prove
  the plane, prove one workload's bytes, take an on-demand backup, run a
  restore drill, exclude a PVC correctly, and read a failure. The binding
  rules live in `docs/conventions/backup-lanes.md`; the layer-by-layer
  harness mapping lives in `docs/guides/velero-kopia-verification.md`.
license: Apache-2.0
---

# Velero + Kopia backup plane

Split of authority (read the owner, never restate it):

| Question | Home |
| --- | --- |
| Which lane owns this workload's bytes? Which rules bind a deployment? | `docs/conventions/backup-lanes.md` |
| Which lane/class/vehicle for a specific app? | `docs/guides/storage-management.md` §5.2-§5.6 |
| Is the *plane* healthy end to end? | `tests/scripts/test-velero-kopia-plane.sh` + `docs/guides/velero-kopia-verification.md` |
| What this skill answers | how to operate and read the plane without guessing |

## Hard rules

- **Never print a secret.** Credentials live in the ESO-projected Secret and
  OpenBao; read `ExternalSecret` *names and refs* only.
- **The `velero` CLI is not installed here.** Every operation in this skill goes
  through `kubectl` against `velero.io/v1` CRs. Do not invent CLI flags; if a
  procedure needs one, add the CR shape instead.
- **Never delete a Failed backup CR to make a check green.** Failures are
  signal; they age out through the 30-day TTL or the harness check is narrowed
  explicitly with a recorded reason.
- **Live cluster is post-merge single-writer.** Read-only diagnosis from a
  feature worktree is fine; creating Backups, Restores or Restarting the
  controller is a live mutation — say what you will create, then do it.
- **A Completed Backup is not proof of recoverability.** Proof is a
  `PodVolumeBackup` with a real `snapshotID` plus bytes read back from a restore.

## 1. Is the plane done?

```bash
tests/scripts/test-velero-kopia-plane.sh           # read-only invariants
tests/scripts/test-velero-kopia-plane.sh --probe   # + a real temporary Backup
tests/scripts/test-velero-kopia-plane.sh --strict  # WARN counts as failure (exit 2)
```

`fail=0` means every hard invariant holds. `warn>0` means the plane can back up
and restore while an operational risk remains — never reported as a pass.
`--probe` creates a `Backup` with `athanor.io/purpose: velero-doneness`, waits
for a Kopia PVB, then deletes its objects.

## 2. Is *this workload* actually backed up?

Work backwards from the PVC, not from the Schedule's intent:

```bash
# 1. Does the workload's namespace appear in any Schedule?
kubectl get schedule -n velero -o json | jq -r '.items[] | .metadata.name + " -> " + (.spec.template.includedNamespaces|join(","))'

# 2. Is the PVC excluded at resource level? (any non-null value excludes it)
kubectl get pvc -n <ns> -o custom-columns='NAME:.metadata.name,EXCLUDED:.metadata.labels.velero\.io/exclude-from-backup'

# 3. Did a real PodVolumeBackup move its bytes? PVB names are derived from the backup name.
kubectl get podvolumebackup -n velero | rg '^<backup-name>'
```

A namespace is covered only when 1 lists it, 2 shows the PVC not excluded, and 3
shows a `Completed` PVB with a `snapshotID`. Anything less is a gap, not a
coverage opinion.

## 3. On-demand backup before a change

```yaml
apiVersion: velero.io/v1
kind: Backup
metadata:
  name: <workload>-pre-<change>
  namespace: velero
spec:
  includedNamespaces: [<ns>]
  includeClusterResources: false
  defaultVolumesToFsBackup: true   # file/volume data via the Kopia mover
  snapshotVolumes: false           # transient CSI only; never the durable copy
  storageLocation: default
```

Apply it, wait for `status.phase: Completed`, confirm the PVB has a
`snapshotID`, and record the object names in the workload's verdict. Ask before
deleting the object and its RustFS data later — TTL is 30d.

## 4. Restore drill (the only real proof)

```yaml
apiVersion: velero.io/v1
kind: Restore
metadata:
  name: drill-<workload>-<date>
  namespace: velero
spec:
  backupName: <backup-name>
  namespaceMapping: { <ns>: drill-<workload>-<date> }
  existingResourcePolicy: none
```

Then: wait for `Completed`, replace/schedule a reader that mounts the restored
PVC, and **read the bytes** (sqlite `PRAGMA integrity_check`; database
`pg_dump`/`pg_restore`). Delete the scratch namespace and the drill objects
afterwards. Known trap: the restored pod may be unschedulable on the single node
(`Insufficient cpu`) — use a lightweight reader instead of the app image, and
patched `PodVolumeRestore` status may stay empty while the data is already
present (a Velero reporting defect, not a data defect).

## 5. Excluding a PVC from Velero (when another lane owns the bytes)

Exclude at **resource** level so the bytes never enter two lanes:

```yaml
# CNPG: propagate from the Cluster (ADR-145)
spec:
  inheritedMetadata:
    labels:
      velero.io/exclude-from-backup: "true"
```

Do **not** try to exclude a volume with `backup.velero.io/backup-volumes-excludes`
alone: with `defaultVolumesToFsBackup: true` that annotation **reroutes the
volume to a snapshot instead of skipping it**, so the bytes still get copied.
Then re-run the harness — the exclusion invariant is a GATE there.

## 6. Reading a failure

| Symptom | Read this | Known cause / fix |
| --- | --- | --- |
| Backup `Failed`, `connection refused` / DNS error | `status.message`, and the node's container restarts | Object storage unreachable during a node-level restart. Timing, not corruption |
| `error to build maintenance job: Deployment.apps "velero" not found` | `kubectl get backuprepository -n velero -o wide` | Velero hardcodes the maintenance Deployment name `velero`; the chart release must keep `fullnameOverride: velero` |
| Backups created but no `.status` and no new controller logs | `kubectl logs deploy/velero -n velero --tail=50` | Controller stall (observed after mass PVR/Backup deletion). `kubectl rollout restart deployment/velero -n velero` — the single documented recovery |
| PVB `Failed` with no bytes | node-agent logs, `kubectl get pvb -n velero` | Mover resources too small (Kopia OOMs at ~2M files on 1c1g) or volume excluded |
| BackupRepository not `Ready` | `kubectl get backuprepository -n velero -o yaml` | Repository not initialised / BSL unreachable; verify BSL `Available` first |

## Evidence to return

Per operation: the command, the object names and phases observed, the PVB
`snapshotID` when bytes moved, the drift against
`docs/conventions/backup-lanes.md` (which rule was violated), and any warning you
did not fix. Never report "backed up" from a `Schedule`'s existence.

## References

- `docs/conventions/backup-lanes.md` — R1-R9, gates, RPO/RTO classes, failure domains
- `docs/guides/velero-kopia-verification.md` — 13 invariants, warnings, restore proof on record
- `docs/guides/storage-management.md` §5.3, §5.5 — lane ownership, minimal CNPG stanza
- `docs/adr/082-velero-kopia-backup-plane.md` — accepted decision (Kopia mover, no byte twice)
- `infrastructure/controllers/extended/storage/velero/base/` — HelmRelease, BSL, Schedule
