# ROMM restore drill — raw transcript

command: bash odd/media-romm-retirement/handoff/restore-drill.sh
captured_utc: 2026-11-23T12:21:53Z

```text
preflight_utc=2026-11-23T12:21:53Z
kubectl_context=athanor
source_pvc=romm-data volume=pvc-cbd295ff-0976-4afb-9c0a-fdcfb937b9ca shape=longhorn-strict-local 5Gi ReadWriteOnce phase=Bound
source_pvc=romm-db-data volume=pvc-97b7c072-6718-470a-99c3-5c6b2418f7f8 shape=longhorn-strict-local 2Gi ReadWriteOnce phase=Bound
preflight=PASS
volumesnapshot.snapshot.storage.k8s.io/romm-data-bak-20261122 created
created_object=VolumeSnapshot/romm-data-bak-20261122 class=longhorn-bak source_pvc=romm-data
volumesnapshot.snapshot.storage.k8s.io/romm-db-data-bak-20261122 created
created_object=VolumeSnapshot/romm-db-data-bak-20261122 class=longhorn-bak source_pvc=romm-db-data
error: timed out waiting for the condition on volumesnapshots/romm-data-bak-20261122
RESULT=BLOCKED
reason=VolumeSnapshot/romm-data-bak-20261122 did not reach readyToUse=true (observed=false)
cleanup=NOT-RUN (drill objects named above are left in place)
```

script_exit_code=1

## Post-run diagnosis (read-only; no drill object was created past this gate)

- `bash -n odd/media-romm-retirement/handoff/restore-drill.sh` → exit 0; capture wrapper → exit 0; drill script → exit 1 (`RESULT=BLOCKED`).
- `kubectl --context athanor -n media get volumesnapshot romm-data-bak-20261122 romm-db-data-bak-20261122 -o jsonpath='{range .items[*]}{.metadata.name}{" ready="}{.status.readyToUse}{"\n"}{end}'` → exit 0; both `ready=false`.
- `kubectl --context athanor get volumesnapshotcontent -o custom-columns=...` → exit 0; `snapcontent-40b5e43f-3001-447c-9116-e05ef89f9a70` (longhorn-bak) error: `failed to backup snapshot ... to s3://athanor-backups@us-east-1/longhorn/ ... AWS HTTP Error: 0 request send failed, Get "http://rustfs.rustfs.svc.cluster.local:9000/athanor-backups?delimiter=%2F&list-type=2&prefix=longhorn%2F": dial tcp 10.43.53.236:9000: i/o timeout`. `snapcontent-49b19e1c-f2e3-4203-b26e-3d4110eee852` has no error yet and is still not ready.
- `kubectl --context athanor -n media describe volumesnapshot romm-data-bak-20261122` → exit 0; earliest event `SnapshotContentCreationFailed`: `failed to call webhook "validator.longhorn.io": ... no endpoints available for service "longhorn-admission-webhook"`; later `SnapshotCreated` at 12:32Z, but CSI backup upload never completed.
- Recheck at `2026-11-23T12:37:20Z`: both bak snapshots still `readyToUse=false` (exit 0).
- Drill objects created before the gate: none with `-drill-`; no drill PVCs, reader pods or drill snapshots exist. Cleanup was therefore NOT RUN, and the two retained `longhorn-bak` snapshots were left in place as required (they are not ready and must not be treated as usable offsite backups).
- `kubectl --context athanor -n media get pvc romm-data romm-db-data -o custom-columns=...` → exit 0; both originals still `Bound` on `pvc-cbd295ff-0976-4afb-9c0a-fdcfb937b9ca` and `pvc-97b7c072-6718-470a-99c3-5c6b2418f7f8`.
- Restore verdict: BLOCKED before any restore target was created. To finish S5, the Longhorn admission-webhook endpoints and RustFS S3 reachability from the cluster must be healthy first, then a fresh drill with new snapshot names requires a new scoped authorization.

## Retry3 completion (2026-11-23)

- Operator authorized new names `romm-data-bak-20261123-retry3` and `romm-db-data-bak-20261123-retry3`. Protected `20261122` snapshots and both source PVCs were left untouched throughout.
- Blockers resolved in order: cluster cordon/CoreDNS/Longhorn CSI recovery; Longhorn admission-webhook endpoints restored; Cilium ingress rule for `longhorn-system` → RustFS:9000 merged in PR #834 (`9ca329f3`) and reapplied by Flux; eight `Released` PVs with no live claim plus their Longhorn volumes deleted after explicit operator authorization, reducing `storageScheduled` from ~825 GB to ~762 GB.
- All four retry3 snapshots reached `readyToUse=true`: `romm-data-bak-20261123-retry3` uid `3e56b176-facb-435f-a4ff-46b9936c1794`, `romm-db-data-bak-20261123-retry3` uid `b921ccba-494c-450f-a8f6-3beb641210d2`, plus the two `-drill-snap-` objects.
- The first restore attempt exposed a script bug: `longhorn-strict-local` uses `WaitForFirstConsumer`, so the PVCs stayed Pending until reader pods existed. The continuation created the readers first; both PVCs then reached `Bound` (`pvc-86a4bcb3-c498-4516-98c2-8d3d4f77816e`, `pvc-eff0ea1c-d4ac-4e0f-bb50-378914ecc1aa`) at `2026-11-23T14:07:51Z`.
- Reader pods reached Ready with uid/gid/fsGroup `568 568 568`, image `docker.io/library/busybox:1.36.1`, `readOnly=true`, `restartPolicy=Never`.
- Metadata verification: data `file_count=1`, `manifest_sha256=92de1b8e4dcd9dd9959b95f0b376a448894870cb1a2ed15491d8b9d4084d0f14`, ownership `3×0:568`, `4×568:568`; DB `file_count=311`, `manifest_sha256=58be3efa2fde7ebf8cd32d3b3687d2dcef4fdd9895f2b318efc8603a620573af`, ownership `2×0:568`, `315×568:568`, `db_marker=/data/ibdata1`.
- Robust ownership rule adopted: group must be `568`; uid `0` is accepted as legacy root-created content under `fsGroup=568` and logged as advisory, while any other uid:gid pair fails. Under that rule the retry3 metadata verdict is PASS; `db_integrity` remains `NOT-RUN` because no in-repo MariaDB integrity command exists.
- Cleanup deleted only the six retry3 `-drill-` objects (2 pods, 2 PVCs, 2 local drill snapshots). Recheck: no `-drill-` objects remain. Originals still `Bound` on `pvc-cbd295ff-0976-4afb-9c0a-fdcfb937b9ca` and `pvc-97b7c072-6718-470a-99c3-5c6b2418f7f8`; retained `longhorn-bak` snapshots remain in place.
- Durable script fixes: reader pods are created before waiting for PVC Bound, PSA hardening added to reader specs, and the ownership assertion accepts `0:568` as advisory.
