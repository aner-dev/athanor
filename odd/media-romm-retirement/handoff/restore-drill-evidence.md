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
