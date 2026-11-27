# Handoff — diagnosis (T1, T2, T3)

Phase: read-only diagnosis of the faulted media volume, 2026-11-13. No mutation in this phase.

## Commands that produced the evidence

```sh
kubectl -n media get pods | describe pod                         # names the VOLUME, not the PVC
flux get helmreleases -n media                                   # which consumers are failed
kubectl -n longhorn-system get volumes.longhorn.io <vol> -o json # state/robustness/conditions
kubectl -n longhorn-system logs -l app=longhorn-manager --since=30m | grep <vol>
kubectl -n longhorn-system get nodes.longhorn.io athanor-node-01 -o json
kubectl -n longhorn-system exec <longhorn-manager-pod> -- sh -c 'df -h /var/lib/longhorn; du -xh -d1 /var/lib/longhorn/replicas | sort -h | tail'
kubectl -n longhorn-system get setting.longhorn.io <name> -o jsonpath='{.value}'
kubectl -n longhorn-system get backups.longhorn.io / snapshots.longhorn.io   # 0 and 0 for this volume
```

Two traps worth keeping: `kubectl logs deploy/longhorn-manager` returns nothing — the label selector works; and the decision-relevant reservation is `spec.disks[].storageReserved` (Node spec), not the `storageReserved` status field, which is absent.

## Verdict (T1)

The gate is the **frozen per-disk reservation**, not free space and not the volume's history:

```
storageAvailable 313 GiB − storageReserved 243 GiB = 70 GiB schedulable
floor: (available − request) ≥ 810 GiB × 25 % = 202 GiB   → unsatisfiable for any request size
```

## Restore point (T2)

`backups.longhorn.io` filtered by the volume: **0**. `snapshots.longhorn.io`: **0**. Backup target `s3://athanor-backups@us-east-1/longhorn/`: `available: true`. Verdict: **no restore point**; after the peer recreate (see the plan's L8) the original content is unrecoverable from the cluster.

## Cleanup verdict (T3)

`du` on the node: **29 GiB across 39 replica directories**, while 39 replica CRs existed (22 `started: false`). The shortfall against the schedulable window was ~230 GiB. Verdict: **cleanup was not the fix**; no volume or replica CR was deleted, and none should have been.
