# Vaultwarden isolated restore drill — operator runbook (NOT EXECUTED)

**Status:** runbook only. This document does **not** claim a drill was run, and
the agent must not run any of these commands. It emits exact commands and
objects for the owner's shell. No credential value and no file content is
printed or pasted at any step.

**Hard execution boundary.** ADR-115 S-A (`docs/adr/115-agent-exec-lanes.md`)
and S-A of `odd/tasks/agent-live-verification-harness.md` are binding:
**pod creation and port-forwards stay in the user's shell**. The agent emits
commands and reads back the operator's pasted verdict; it never runs
`kubectl apply` for the drill pod, never creates a port-forward, and gains no
`pods/portforward` or `pods/exec` allowlist. Every mutating step below needs its
own scoped authorization naming the exact object and its rollback (ADR-115 §4):
one grant, one operation, no blanket permission.

**Doctrine status of the restore step.** The repo endorses an **on-demand CSI
`VolumeSnapshot`** for pre-change/rollback use
(`.agents/skills/storage/assets/volumesnapshot.yaml`,
`docs/guides/storage-management.md:177,203`, class `longhorn-snap`). There is
**no endorsed restore-to-new-PVC manifest in this repo**. The `spec.dataSource`
step below is the **standard Kubernetes VolumeSnapshot data-source shape**,
labelled as such — it is not house doctrine and must not be cited as an
approved house pattern. The live `readyToUse` proof for on-demand snapshots is
still recorded as pending in `docs/guides/storage-management.md:203`, which is
why step 3 is a hard gate. Never restore into a reused production claim.

**Measured identities (2026-11-22; re-resolve on every rebuild):**

| Item | Measured value |
|---|---|
| Source PVC / namespace | `vaultwarden` / `vaultwarden` |
| Volume behind it | `pvc-dde3e00e-f1a6-4502-ad89-bb12439a010c` |
| Storage class / size / mode | `longhorn-strict-local` / `5Gi` / `ReadWriteOnce` (RWO) |
| Pod identity on the data | `fsGroup=1000`, `runAsUser=1000`, `runAsGroup=1000` |

Never hardcode the `pvc-<uuid>` across rebuilds. The chart-managed claim is
declared in `apps/vaultwarden/base/helm-release.yaml`
(`persistence.data`), not hand-written here.

## Steps (owner shell only)

0. **Preflight, start the RTO clock.** Confirm you are on the intended
   cluster/context, confirm a per-operation authorization for the snapshot
   creation, and record a UTC start timestamp:

   ```sh
   date -u +%FT%TZ
   kubectl config current-context
   ```

1. **Resolve the volume by jsonpath** (never from memory):

   ```sh
   kubectl -n vaultwarden get pvc vaultwarden -o jsonpath='{.spec.volumeName}{"\n"}'
   kubectl -n vaultwarden get pvc vaultwarden -o jsonpath='{.spec.storageClassName} {.spec.resources.requests.storage} {.spec.accessModes}{"\n"}'
   ```

   Compare with the measured table. If it differs, record the new identity and
   use the resolved value; do not proceed on a stale UUID.

2. **Create a `VolumeSnapshot` with `longhorn-snap`** in namespace
   `vaultwarden` (house-endorsed on-demand shape). Use an original name such as
   `vaultwarden-drill-snap-<YYYYMMDD>`; do **not** use `longhorn-bak` (that
   class ships S3 deltas and deleting the snapshot prunes S3 blocks).

   ```sh
   printf '%s\n' 'apiVersion: snapshot.storage.k8s.io/v1' 'kind: VolumeSnapshot' 'metadata:' '  name: vaultwarden-drill-snap-YYYYMMDD' '  namespace: vaultwarden' 'spec:' '  volumeSnapshotClassName: longhorn-snap' '  source:' '    persistentVolumeClaimName: vaultwarden' | kubectl apply -f -
   ```

3. **Wait for `readyToUse=true`** with a bounded wait; record the timestamp
   when it turns true:

   ```sh
   kubectl -n vaultwarden wait --for=jsonpath='{.status.readyToUse}'=true volumesnapshot/vaultwarden-drill-snap-YYYYMMDD --timeout=10m
   kubectl -n vaultwarden get volumesnapshot vaultwarden-drill-snap-YYYYMMDD -o jsonpath='{.status.readyToUse}{"\n"}'
   date -u +%FT%TZ
   ```

   If it never turns true, stop and record `BLOCKED`; no restore is attempted.

4. **Create a NEW isolated PVC from `spec.dataSource`** — standard Kubernetes,
   not house doctrine. Use a new name such as
   `vaultwarden-drill-restore-<YYYYMMDD>`; never reuse `vaultwarden`, never
   point at the production volume by handle.

   ```sh
   printf '%s\n' 'apiVersion: v1' 'kind: PersistentVolumeClaim' 'metadata:' '  name: vaultwarden-drill-restore-YYYYMMDD' '  namespace: vaultwarden' 'spec:' '  storageClassName: longhorn-strict-local' '  accessModes:' '  - ReadWriteOnce' '  resources:' '    requests:' '      storage: 5Gi' '  dataSource:' '    apiGroup: snapshot.storage.k8s.io' '    kind: VolumeSnapshot' '    name: vaultwarden-drill-snap-YYYYMMDD' | kubectl apply -f -
   ```

   Wait for `Bound` before creating the reader. If the controller is absent or
   the claim stays `Pending`, record that gap instead of forcing a bind.

5. **Create a temporary read-only pod mounting only that PVC.** The mount is
   `readOnly: true`; the pod runs as `1000:1000` with `fsGroup: 1000`. Use an
   already-approved small image with a shell (the pinned workload image
   `docker.io/vaultwarden/server:1.37.5` is an acceptable first probe) and
   record the exact reference used. No production pod is touched.

   ```sh
   printf '%s\n' 'apiVersion: v1' 'kind: Pod' 'metadata:' '  name: vaultwarden-drill-reader' '  namespace: vaultwarden' 'spec:' '  restartPolicy: Never' '  securityContext:' '    runAsUser: 1000' '    runAsGroup: 1000' '    fsGroup: 1000' '  containers:' '  - name: reader' '    image: docker.io/vaultwarden/server:1.37.5' '    command: ["sleep", "infinity"]' '    volumeMounts:' '    - name: drill-data' '      mountPath: /data' '      readOnly: true' '  volumes:' '  - name: drill-data' '    persistentVolumeClaim:' '      claimName: vaultwarden-drill-restore-YYYYMMDD' | kubectl apply -f -
   ```

6. **Verify the canonical set and ownership** — names and numeric ownership
   only, never file contents. The required set is `db.sqlite3`, WAL/SHM if
   present, `attachments/`, `config.json`, `rsa_key*`
   (`apps/vaultwarden/base/storage/README.md:14-19`); all must be owned by
   `1000:1000`.

   ```sh
   kubectl -n vaultwarden exec vaultwarden-drill-reader -- sh -c 'test -f /data/db.sqlite3 && test -d /data/attachments && test -f /data/config.json && ls /data/rsa_key* >/dev/null'
   kubectl -n vaultwarden exec vaultwarden-drill-reader -- sh -c 'for p in /data/db.sqlite3 /data/db.sqlite3-wal /data/db.sqlite3-shm /data/attachments /data/config.json /data/rsa_key*; do if [ -e "$p" ]; then stat -c "%u:%g %n" "$p"; fi; done'
   ```

   First command must exit `0`. Second lists only names and `uid:gid`; check
   every line reads `1000:1000` (if `stat -c` is unavailable in the chosen
   image, use `ls -ln /data` and report that substitution). WAL/SHM are
   optional but if present they must be reported — a copy missing them can
   lose the newest writes.

7. **Integrity check, if available.** Probe for a `sqlite3` client in the pod;
   if present, run the read-only PRAGMA on the snapshot copy. It must print the
   single word `ok`:

   ```sh
   kubectl -n vaultwarden exec vaultwarden-drill-reader -- sh -c 'command -v sqlite3 || true'
   kubectl -n vaultwarden exec vaultwarden-drill-reader -- sqlite3 /data/db.sqlite3 'PRAGMA integrity_check;'
   ```

   If the image has no `sqlite3`, do **not** claim `ok`: record
   `integrity_check=NOT-RUN (no sqlite3 image)` as an explicit gap. If a
   read-only open cannot replay WAL state, record `BLOCKED` rather than
   remounting writable. A volume snapshot is crash-consistent; SQLite replays
   WAL on open, but that is not an integrity proof. This follows the volume+file backup layer of
   `docs/adr/079-headscale-storage-sqlite-over-postgres.md:34`, which also
   forbids naive live-file copies in WAL mode. No package install into the pod.

8. **Record RTO and evidence.** Stop the clock and paste back: resolved source
   volume name, snapshot name and `readyToUse` timestamp, drill PVC name,
   integrity result (`ok` or the named gap), canonical-set/ownership result,
   driver/image used, and RTO in seconds from step 0 to the integrity verdict:

   ```sh
   date -u +%FT%TZ
   ```

   No file content, no credential value, no key material.

9. **Clean up only drill resources** (each delete is its own authorized
   operation). Delete the temp pod, then the drill PVC, then the drill
   `VolumeSnapshot`. Rollback means deleting these drill objects and nothing
   else — **never** the production PVC, the production volume, or another
   workload's snapshot.

   ```sh
   kubectl -n vaultwarden delete pod vaultwarden-drill-reader --ignore-not-found
   kubectl -n vaultwarden delete pvc vaultwarden-drill-restore-YYYYMMDD --ignore-not-found
   kubectl -n vaultwarden delete volumesnapshot vaultwarden-drill-snap-YYYYMMDD --ignore-not-found
   kubectl -n vaultwarden get pvc -o custom-columns='NAME:.metadata.name,STATUS:.status.phase,VOLUME:.spec.volumeName'
   kubectl get pv -o custom-columns='NAME:.metadata.name,STATUS:.status.phase,CLAIMNS:.spec.claimRef.namespace,CLAIM:.spec.claimRef.name' | awk '$2=="Released" {print}'
   ```

   The last two commands must show no drill PVC and no `Released` PV for the
   drill. If a `Released` drill PV remains, name it and remove **only that PV**
   in a separately authorized step; report the production volume by name only
   and never delete it. Leave no `Released` strays.

## Evidence checklist to paste back

```text
Drill executed by owner: yes | no (this document itself proves nothing)
Source PVC / namespace / resolved volume / class / size / mode: ...
VolumeSnapshot name / class / readyToUse timestamp / readyToUse=true: ...
Drill PVC name / bind status (standard-Kubernetes dataSource, not house doctrine): ...
Reader pod name / image / readOnly mount confirmed: ...
Canonical set present (db.sqlite3, WAL/SHM if present, attachments/, config.json, rsa_key*): ...
Ownership 1000:1000 on every listed name: yes | no
integrity_check: ok | NOT-RUN (no sqlite3 image)
RTO (UTC start -> verdict, seconds): ...
Cleanup: pod/PVC/snapshot deleted; no Released drill PV: yes | no
No file contents or credential values in this report: yes
```

## References

- `docs/adr/115-agent-exec-lanes.md` S-A and
  `odd/tasks/agent-live-verification-harness.md` S-A — user-shell boundary.
- `.agents/skills/storage/assets/volumesnapshot.yaml` and
  `docs/guides/storage-management.md:177,203` — endorsed snapshot shape and
  class; no endorsed restore-to-new-PVC manifest exists.
- `apps/vaultwarden/base/storage/README.md:14-19,36-44,63-70` — canonical file
  set, live volume resolution, and the owed in-place restore contract.
- `docs/adr/079-headscale-storage-sqlite-over-postgres.md:34` — volume+file
  backup layer and WAL-mode copy rule.
- `docs/guides/vaultwarden-owner-gates.md` — the separate owner-only browser
  gates; not part of this drill.
