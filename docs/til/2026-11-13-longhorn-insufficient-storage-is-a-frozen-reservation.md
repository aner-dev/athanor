# TIL: Longhorn "insufficient storage" is a frozen reservation, not free disk

**2026-11-13.** A 60 GiB volume could not be scheduled on a disk with **273 GiB free**. `df -h` says one thing, Longhorn's scheduler says another, and the difference is not a bug — it is two numbers that only look like accounting:

```
disk /var/lib/longhorn  → 810 GiB maximum, 313 GiB storageAvailable
spec.disks[default-disk-…].storageReserved = 260916992409   # 243 GiB, FROZEN
storage-minimal-available-percentage = 25
=> schedulable window = 313 − 243 = 70 GiB
=> floor demands (available − request) ≥ 810 × 25% = 202 GiB  → unsatisfiable at any size
```

`longhorn-manager` reports it as `Precheck failed for creating new replica … insufficient storage … with size 64424509440`, which reads like "the volume is too big for this free space" and sends you looking at the volume's history instead of at the policy.

## The three things worth knowing

1. **`storageReserved` is resolved once, in the Node spec, and does not follow the setting.** `storage-reserved-percentage-for-default-disk` seeds the value when the disk is added; changing the setting afterwards moves nothing. Patch the disk (`spec.disks.<name>.storageReserved`) or re-add the disk. Declaring the setting in the Longhorn chart is necessary and *not sufficient* after a rebuild.
2. **`storageScheduled` is provisioned bytes, and it only grows.** The window is `storageAvailable − storageReserved`, and the floor is a percentage of `storageMaximum`; neither term knows or cares that replicas are sparse. A fleet that provisions PVCs steadily will close the window on itself while the disk still looks half empty. That is exactly what happened here: the same claim was sized to 60 GiB on 2026-11-10 to fit inside a ~89 GiB window, and by 2026-11-13 `storageScheduled` had reached 535 GiB and the window was shut.
3. **"Delete the orphan replicas" is the wrong first move, and it is measurable.** `du -xh -d1 /var/lib/longhorn/replicas` on this node: **29 GiB across 39 replica directories**, while 22 replica CRs were `started: false` and looked like waste. Twenty-nine GiB would not have reopened a window that needed ~230 GiB. Measure before deleting; the number you need is the shortfall against the *window*, not against `df`.

## The order that worked

1. `kubectl -n longhorn-system logs -l app=longhorn-manager --since=30m | grep <volume-id>` — the label selector, because `logs deploy/longhorn-manager` matches nothing.
2. Read the node's spec **and** status: `.spec.disks[].storageReserved`, `.status.diskStatus[<disk>].storageAvailable/storageMaximum/storageScheduled`.
3. Read the two settings (`storage-minimal-available-percentage`, `storage-reserved-percentage-for-default-disk`) — the floor is the one that makes small volumes fail too.
4. Do the arithmetic **before** touching anything, and state the rollback numbers in the plan.
5. Only then patch: the settings for the desired state, the per-disk `storageReserved` for the disk that exists today.

## Measured result

`storageReserved` 243 → 40.5 GiB, floor 25 → 10 %, reservation setting 30 → 5 %: the replica scheduled on the first retry (volume `faulted` → `unknown` in 40 s, then `attached`/`healthy`). No data was deleted and no Longhorn CR was touched.

Home of the doctrine: `docs/guides/storage-management.md`; the recurrence evidence is in `apps/media/qbittorrent/base/storage/pvc-data.yaml:33-41` and `odd/tasks/media-volume-recovery.md`.
