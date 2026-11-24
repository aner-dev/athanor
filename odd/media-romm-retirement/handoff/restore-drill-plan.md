# ROMM restore drill plan — owner shell only

No command in this file was executed by the agent. `docs/guides/vaultwarden-restore-drill.md:6-14` requires owner-shell for restore work; the agent prepared the plan only.

Claims: `romm-data` (saves/state, irreplaceable) and `romm-db-data` (catalog DB, renewable but still verified) in namespace `media`. Backup group `romm`; Longhorn target `s3://athanor-backups@us-east-1/longhorn/`.

## 1. Preflight

- `date -u +%FT%TZ`
- `kubectl config current-context` — must be the intended cluster.
- Resolve identity, never from memory:

```sh
kubectl -n media get pvc romm-data -o jsonpath='{.spec.volumeName}{" "}{.spec.storageClassName}{" "}{.spec.resources.requests.storage}{"\n"}'
kubectl -n media get pvc romm-db-data -o jsonpath='{.spec.volumeName}{" "}{.spec.storageClassName}{" "}{.spec.resources.requests.storage}{"\n"}'
```

Record both volume UUIDs in the handoff. If they differ from the manifest, use the resolved values.

## 2. Offsite backup objects

Create one `longhorn-bak` `VolumeSnapshot` per claim (class from `infrastructure/controllers/core/storage/longhorn/base/storage/snapshot-class.yaml:14-21`), names `romm-data-bak-YYYYMMDD` and `romm-db-data-bak-YYYYMMDD`. Wait for `readyToUse=true` and record timestamps and snapshot UIDs. These objects are retained; do not delete them during cleanup because deletion prunes S3 blocks.

## 3. Local drill snapshots

Create `longhorn-snap` `VolumeSnapshot` objects named `romm-data-drill-snap-YYYYMMDD` and `romm-db-data-drill-snap-YYYYMMDD`. The guide explicitly forbids using `longhorn-bak` for the restore drill (`vaultwarden-restore-drill.md:62-80`). Wait for `readyToUse=true`.

## 4. Isolated restore targets

Create NEW PVCs in `media`, never reuse the production claims:

- `romm-data-drill-restore-YYYYMMDD`
- `romm-db-data-drill-restore-YYYYMMDD`

Each uses `spec.dataSource` with `apiGroup: snapshot.storage.k8s.io`, `kind: VolumeSnapshot`, and the matching drill snapshot name; `storageClassName`, size and `accessModes` come from step 1. Wait for `Bound`; if Pending, record BLOCKED rather than forcing.

## 5. Read-only verification pods

Create temporary pods mounting only the restored PVCs with `readOnly: true`, `runAsUser/runAsGroup/fsGroup = 568` (the media UID from ADR-133), and an already-approved shell image. No production pod is touched.

Verify for `romm-data`: canonical save directory set, file count, and `sha256sum` manifest of the restored set. Verify for `romm-db-data`: DB file present, numeric ownership `568:568`, and a read-only integrity command if the image provides one; otherwise record `db_integrity=NOT-RUN (no in-repo command)` — do not invent `ok`.

Never print file contents, only names, counts, ownership and digests.

## 6. Evidence required before any delete

Paste back: source volume UUIDs, both `bak` snapshot names/UIDs/timestamps, both drill snapshot names/ready timestamps, both restored PVC names and Bound timestamps, file counts and SHA-256 manifest verdict, DB integrity result or named gap, driver/image used, and RTO from preflight to verdict.

## 7. Cleanup

Delete only the drill PVCs, drill snapshots and reader pods after evidence is captured. Keep the `bak` snapshots. Verify no `*-drill-*` objects remain and that the original `romm-data`/`romm-db-data` claims are untouched. Every delete is its own authorized operation; no cascade flag.

## 8. Hard gate

No Flux removal that deletes the original PVCs may merge until this handoff is updated with the step 6 evidence and a human-authorized delete gate is recorded in `odd/tasks/romm-retirement.md`.
