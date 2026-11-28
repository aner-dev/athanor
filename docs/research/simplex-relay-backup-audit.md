# SimpleX relay backup-strategy audit

Backup coverage of the SimpleX relay pair in the `simplex` namespace (`smp-server` message
relay, `xftp-server` file relay): which of its volumes are irreplaceable, which lane covers
each today, what losing each one costs in re-onboarding, the restore-drill gate that would
make a restore believable, and the concrete repo shape a fix would take.

The answer is a verdict, not a plan: **the namespace is covered by no lane at all** — not
Velero, not Longhorn, not a snapshot ever taken. This document measures that, prices it, and
names the shape that would close it. It applies no change; the lane is
`odd/tasks/simplex-relay-hardening.md` S2/S5 (docs only, no cluster mutation).

Method: read-only `kubectl` against the live cluster on 2026-11-28 (branch
`docs/simplex-relay-hardening`, base `forgejo/main` be979de74), plus the full set of Velero
schedule manifests in Git. Every claim about the deployed state below carries the command
that produced it or the `path:line` that records it. Where a thing could not be measured it
is called `unknown` rather than assumed healthy — S6 of the lane.

Doctrine this audit applies, never restates: `../conventions/backup-lanes.md` (R1-R10,
RPO/RTO classes, the two Schedule shapes), `../guides/storage-management.md` §5.3-§5.7 (lane
arbiter, class decision tree), `../adr/131-longhorn-lifecycle-classes.md` (lifecycle class
decides membership), `../adr/152-storage-mutations-are-cutovers.md` (the cutover contract),
`../adr/153-dedicated-per-service-ca-and-tailnet-static-vip.md` (CA custody),
`../conventions/certificate-authority-classes.md` §5,
`../adr/082-velero-kopia-backup-plane.md` (no byte twice),
`.agents/skills/storage/SKILL.md` §9 and `.agents/skills/velero-backup/SKILL.md` §2-§5.

## 1. Verdict

| PVC | Class (`spec.storageClassName`) | What it is | Velero offsite lane | Longhorn recurring lane | Ever snapshotted | Verdict |
| --- | --- | --- | --- | --- | --- | --- |
| `smp-data` | `longhorn-strict-local` (Retain) | append-only queue store: every queue of every contact | **no** — `simplex` in no schedule | **no** — volume carries only the inert `default` group | **no** | **not covered** |
| `smp-config` | `longhorn-strict-local` (Retain) | `smp-server.ini` (queue password inside), `ca.crt`, `server.crt`/`server.key`, `fingerprint` | **no** | **no** | **no** | **not covered** |
| `xftp-data` | `longhorn-distributed` (**Delete**) | 48 h file chunks, 5 GB quota | **no** | **no** | **no** | **not covered** (loss acceptable by class, §4) |
| `xftp-config` | `longhorn-distributed` (**Delete**) | `file-server.ini`, `ca.crt`, `server.crt`/`server.key`, `fingerprint` | **no** | **no** | **no** | **not covered — highest severity** (§3.6) |

Offsite RPO for all four volumes today is **undefined, i.e. infinite**: no copy of any of
them exists anywhere except the live Longhorn replica on this one node. Local RPO is equally
undefined: no `Snapshot` for any `simplex` volume exists.

Two further findings that are not "coverage" but change what a fix must look like:

- **The two config volumes are on opposite reclaim policies.** `smp-config` is on a
  `Retain` class; `xftp-config` is on `longhorn-distributed`, whose `reclaimPolicy` is
  `Delete` (`infrastructure/crds/system/storage-classes/storage-classes.yaml:22-25`), and
  neither config PVC carries `helm.sh/resource-policy: keep`
  (`apps/simplex/base/smp/helm-release.yaml:221-231`,
  `apps/simplex/base/xftp/helm-release.yaml:190-199`). A Helm prune of
  `simplex-xftp` therefore deletes the pinned identity of the file relay with **nothing**
  left behind, while the same prune against `simplex-smp` merely strands a `Released` PV.
- **The CA private key is not on either volume** (measured, §3.7), so no backup of these
  volumes is *itself* a CA leak — but the free space on them may still hold the deleted
  key's blocks, which forbids block-level offsite copies (§6.4).

## 2. What is irreplaceable

Three different things are routinely conflated under "the relay's state". They have three
different owners and three different restore semantics.

### 2.1 The `smp` queue store — `smp-data`

**What it is.** An append-only log (`smp-server-store.log`, 85 804 B live on 2026-11-28
12:24Z, plus rotated segments of 64 727 / 107 295 / 86 178 B) holding the queues of every
contact, i.e. the store-and-forward payload the relay exists for. Measured directory total
`du -sh /var/opt/simplex` = 1.7M, of which 1.4M is the `www/` static assets re-created by
`init`; the message state proper is the log. `status.actualSize` of the Longhorn volume is
160 833 536 B (block-level usage, not file bytes).

**Why it is irreplaceable.** Nothing in Git and nothing else in the cluster reproduces it.
It is not a projection of declarative state, not a cache, and not re-derivable from the
client side once a message has been accepted and its sender has moved on. By the
recoverability taxonomy it is **canonical** (`storage-recoverability-taxonomy.md` §1: "the
only copy of something a human would have to redo by hand"); by ADR-131 §1 it is
`irreplaceable`.

**What a restore of it recovers and what it does not.**

- *Recovers*: every queue that existed at the moment of capture, with the undelivered
  messages inside them, so those contacts keep receiving without re-adding anything.
- *Does not recover*: messages accepted **after** the capture (bounded by RPO, §6.2), and —
  because `expire_messages_days` keeps the upstream 21-day default
  (`../guides/simplex-relay.md` §9) — a capture older than 21 days is worth little even if
  it restores cleanly.
- *Does not recover* anything about the relay's identity. The identity is the CA
  fingerprint, and it lives in `smp-config` plus the host plane, not here.

### 2.2 The `xftp` file store — `xftp-data`

**What it is.** Padded encrypted chunks for file transfers, retention 48 h, quota 5 GB
(`xftp-server init -p /var/opt/simplex-xftp/files -q 5gb`,
`apps/simplex/base/xftp/helm-release.yaml:92`). Measured on 2026-11-28: `files/` contains
**0 files / 4.0 KiB**; the volume's `status.actualSize` is 165 826 560 B (the 3.4M `www/`
tree plus filesystem metadata, not chunks).

**What a restore of it recovers and what it does not.** Restoring a capture recovers only
the chunks that were (a) present at capture time and (b) still inside their 48 h window at
restore time — i.e. essentially a transfer that was already in flight and that the operator
happened to restore within two days. It recovers no history, because there is no history:
the sender can delete a chunk at will and the daemon expires it. What it does **not**
recover: a transfer whose chunks had already aged out, and any transfer whose sender moved
on during the outage. The practical recovery for a lost chunk store is *the sender
re-uploading*, which is exactly the `renewable`/scratch test in ADR-131 §1 — and this
volume's class choice (`longhorn-distributed`, the "re-generable" leaf of
`../guides/storage-management.md` §5.7) already says so.

### 2.3 The CA material — outside the cluster, in the OpenBao host plane

**Where it already is.** The per-service CA private key is custody material, not cluster
state. ADR-153 §2 puts it "outside the cluster, in the OpenBao host plane, with offline
custody as the fallback… never a Kubernetes Secret"; the ceremony that creates it deletes it
from the pod volume (`../conventions/certificate-authority-classes.md` §5: "it is never on
the pod volume after the init ceremony … so a running pod cannot read it and a volume
snapshot cannot capture it"). The concrete target is recorded in the pilot's tasks T5/T6 —
`secret/host/simplex-smp` and `secret/host/simplex-xftp` in the **host** KV plane, not the
`k8s/` tree — and the export procedure is
`../guides/simplex-relay.md` §3 step 3 (`odd/tasks/smp-relay-pilot.md` S4/T5/T6). The
secret contract restates it as FORMA: "The CA private key of either relay NEVER enters
OpenBao's `k8s/` tree nor the cluster" (`contracts/contract.yaml:955-958`).

**What a "restore" of that material does and does not do.** Restoring `ca.key` from the host
plane does **not** by itself bring a relay back: it lets you re-issue a **server**
certificate from the same CA, which is invisible to clients because the pinned fingerprint
does not change (ADR-153, "Re-issuing the server certificate from the surviving CA is
invisible to clients"). It does not restore the queue store, the `ini`, or the `ca.crt`
copy on the volume — and if the volume's `ini` is gone, a fresh `init` mints a **new** CA
and strands every client, which is the one failure ADR-153 calls an incident rather than
routine maintenance. Losing the host-plane copy without losing the volume is survivable only
until the server certificate needs re-issuing.

**The rule this creates for every backup lane**: the CA private key must never land in the
cluster's backup bucket — not as a file, not as a block. Because a client pin is a statement
about one key, a leaked `ca.key` lets its holder mint a certificate the operator's own
devices will accept as that relay.

## 3. Live census, read-only

All commands below are read-only. Nothing in this section mutates the cluster.

### 3.1 Velero schedules — the complete set

```
$ kubectl -n velero get schedules
NAME                           STATUS    SCHEDULE      LASTBACKUP   AGE     PAUSED
headscale-daily-file-offsite   Enabled   30 14 * * *   19m          26d
media-canonical-daily          Enabled   45 14 * * *   4m           2d19h
```

Two schedules, and Git declares exactly those two — the schedules directory holds no other
manifest (`infrastructure/controllers/extended/storage/velero/base/schedules/kustomization.yaml:4-6`):

| File | Schedule | `includedNamespaces` | Does it cover `simplex`? |
| --- | --- | --- | --- |
| `infrastructure/controllers/extended/storage/velero/base/schedules/file-daily.yaml:16-17` | `headscale-daily-file-offsite`, `30 14 * * *` | `headscale-system` | **no** |
| `infrastructure/controllers/extended/storage/velero/base/schedules/media-canonical-daily.yaml:29-30` | `media-canonical-daily`, `45 14 * * *` | `media` | **no** |

**Explicit answer: no schedule's `includedNamespaces` covers `simplex`.** The two files above
are the whole set (the directory contains `file-daily.yaml`, `media-canonical-daily.yaml`,
`kustomization.yaml` and nothing else), the live objects match Git name for name, and the
live `spec.template.includedNamespaces` lists are `[headscale-system]` and `[media]`
(`kubectl -n velero get schedules -o yaml`). This confirms by full census the suspicion
recorded in the lane's Log L3, which had only searched for the string.

Coverage per `.agents/skills/velero-backup/SKILL.md` §2 requires all three of: namespace
listed, PVC not excluded, and a `Completed` `PodVolumeBackup` with a real `snapshotID`. The
first already fails.

### 3.2 Object store and repositories

```
$ kubectl get backupstoragelocations -A
NAMESPACE   NAME      PHASE       LAST VALIDATED   AGE   DEFAULT
velero      default   Available   9s               26d   true

$ kubectl -n velero get backuprepositories
NAME                                   PHASE
headplane-default-kopia-knk6d          Ready
headscale-system-default-kopia-vfngs   Ready
media-default-kopia-rzz8x              Ready
```

The plane itself is healthy: `Available`, `Ready`. The repository list is the useful part —
Velero keeps **one Kopia repository per namespace** under `velero/kopia/<ns>`
(`../guides/storage-management.md` §5.3), so those three names are the complete set of
namespaces Velero has *ever* moved bytes for. `simplex` is not among them. The 26 live
`PodVolumeBackup` objects likewise carry only `headscale-system` and `media` workloads
(`headscale-sample-0`, `headscale-haproxy-*`, `mylar3-*`). No `Backup` object exists in
`velero` today (they age out on the 30-day TTL); the PVBs and repositories are the durable
evidence of what the lane has touched.

### 3.3 The relays' PVCs

```
$ kubectl get pvc -n simplex -o wide
NAME          STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS            AGE   VOLUMEMODE
smp-config    Bound    pvc-1a56d095-e95a-4358-93a2-24035ea47b4b   1Gi        RWO            longhorn-strict-local   2d    Filesystem
smp-data      Bound    pvc-84e74e78-6d0e-4145-8de6-d5746050e719   5Gi        RWO            longhorn-strict-local   2d    Filesystem
xftp-config   Bound    pvc-cc225d36-0a9a-44e4-90c0-45b1051dd481   1Gi        RWO            longhorn-distributed    2d    Filesystem
xftp-data     Bound    pvc-8ea1812a-8b2f-4556-934b-3fb51f63822e   5Gi        RWO            longhorn-distributed    2d    Filesystem
```

StorageClass per relay PVC, with the reclaim policy that decides what survives a claim
deletion (`infrastructure/crds/system/storage-classes/storage-classes.yaml:22-25` for
`longhorn-distributed` → `Delete`; `:63-72` for `longhorn-strict-local` → `Retain`):

| PVC | StorageClass | PV reclaim | `helm.sh/resource-policy` | Consequence of deleting the HelmRelease |
| --- | --- | --- | --- | --- |
| `smp-config` | `longhorn-strict-local` | `Retain` | none (`apps/simplex/base/smp/helm-release.yaml:221-231`) | claim deleted, PV `Released`, bytes recoverable by re-binding |
| `smp-data` | `longhorn-strict-local` | `Retain` | `keep` (`apps/simplex/base/smp/helm-release.yaml:239-240`) | claim kept — the Helm prune does not touch it |
| `xftp-config` | `longhorn-distributed` | **`Delete`** | none (`apps/simplex/base/xftp/helm-release.yaml:190-199`) | **claim and PV both deleted — identity gone** |
| `xftp-data` | `longhorn-distributed` | **`Delete`** | none (`apps/simplex/base/xftp/helm-release.yaml:203-208`) | claim and PV deleted — acceptable by class |

No PVC carries a Velero exclusion, so nothing is even *declaratively* excluded:

```
$ kubectl get pvc -n simplex -o custom-columns='NAME:.metadata.name,EXCLUDED:.metadata.labels.velero\.io/exclude-from-backup'
NAME          EXCLUDED
smp-config    <none>
smp-data      <none>
xftp-config   <none>
xftp-data     <none>
```

### 3.4 Longhorn recurring jobs and volume membership

```
$ kubectl -n longhorn-system get recurringjobs
```

42 jobs across legacy per-app groups plus the ADR-131 class jobs
(`irreplaceable-daily-snapshot`, `irreplaceable-local-daily-snapshot`,
`irreplaceable-weekly-backup`, `renewable-daily-snapshot`). **No job targets the `default`
group**, which is the whole point of ADR-131 §4.

The relays' Longhorn volumes carry exactly one group label each, and it is the inert one:

```
$ kubectl -n longhorn-system get volumes.longhorn.io -o custom-columns='NAME,PVC,GROUPS'
pvc-1a56d095-…   smp-config   map[… recurring-job-group.longhorn.io/default:enabled …]
pvc-84e74e78-…   smp-data     map[… recurring-job-group.longhorn.io/default:enabled …]
pvc-8ea1812a-…   xftp-data    map[… recurring-job-group.longhorn.io/default:enabled …]
pvc-cc225d36-…   xftp-config  map[… recurring-job-group.longhorn.io/default:enabled …]
```

This is precisely the silent-failure shape ADR-131 §4 was written against: a job whose group
matches no volume never fails, and a volume whose only group has no job is never
snapshotted. Both look green in every dashboard. The class jobs *do* work for other
workloads — seven volumes are enrolled in `irreplaceable` today
(`kubectl -n longhorn-system get volumes.longhorn.io -l recurring-job-group.longhorn.io/irreplaceable=enabled`)
— so this is missing membership, not broken plumbing.

Snapshots and Longhorn backups for these volumes: none.

```
$ kubectl -n longhorn-system get snapshots.longhorn.io | rg -i 'smp|xftp'
(no output)
```

(The fleet does have a working Longhorn S3 plane — 9 `Backup` CRs and 3 `BackupVolume` CRs
in `longhorn-system`, `default` target) — so, again, the gap is membership.

### 3.5 Storage classes and snapshot classes available to a fix

- `longhorn-strict-local`: `Retain`, one replica, `dataLocality: strict-local`,
  `WaitForFirstConsumer` (`storage-classes.yaml:63-72`) — the canonical/stateful leaf of
  `../guides/storage-management.md` §5.7.
- `longhorn-distributed`: `Delete`, one replica, `dataLocality: disabled` (`:22-25`) — the
  re-generable leaf.
- `VolumeSnapshotClass` objects: exactly two, `longhorn-snap` and `longhorn-bak`
  (`infrastructure/controllers/core/storage/longhorn/base/storage/snapshot-class.yaml:1-20`).
  **Only `longhorn-snap` carries `velero.io/csi-volumesnapshot-class: "true"`** (measured on
  the live object), which is what Velero's CSI path requires; Velero's
  `defaultSnapshotMoveData: true` + `EnableCSI` are already configured
  (`infrastructure/controllers/extended/storage/velero/base/helm-release.yaml:55-58`).
  No new snapshot class is needed for this workload.

### 3.6 The `xftp-config` reclaim trap (highest severity)

`xftp-config` holds the *pinned identity* of the file relay — `ca.crt`, `server.crt`,
`server.key`, `fingerprint`, and `file-server.ini` (3 268 B, which records the file path and
the 48 h/5 GB retention). Losing it means a second `init`: new CA, new fingerprint, and every
client must re-add the XFTP server. That is `irreplaceable` content
(ADR-131 §1 member test: "losing the volume means reconstructing state that is neither in Git
nor re-derivable automatically"), sitting on the class ADR-131 assigns to `renewable` content
and on a `Delete` reclaim policy with no `keep` annotation. The class was chosen for the
*chunk store* and inherited by the *identity store*
(`apps/simplex/base/xftp/helm-release.yaml:186-208`; the reasoning comment covers the data
claim — "No `keep`: the chunk claim owns retention, and a kept config volume is CA residue"
— which is true of the CA *key* and false of the *identity*). Reclaim is not theoretical: it
is one `helm.sh/resource-policy` edit or one Flux prune away, and no backup lane would be
there to catch it.

### 3.7 The CA key is not on either volume (measured, names only)

Directory listings inside the running pods show the file set without reading any content
(columns condensed to names only; sizes and timestamps omitted):

```
$ kubectl -n simplex exec deploy/smp -- ls -la /etc/opt/simplex
ca.crt  ca.srl  fingerprint  openssl_ca.conf  openssl_server.conf
server.crt  server.csr  server.key  smp-server.ini
$ kubectl -n simplex exec deploy/xftp -- ls -la /etc/opt/simplex-xftp
ca.crt  ca.srl  file-server.ini  fingerprint  openssl_ca.conf  openssl_server.conf
server.crt  server.csr  server.key
```

No `ca.key` in either listing, which is the *deletion* half of the ADR-153 §2 ceremony
having run. Whether the *export* half reached `secret/host/simplex-smp` /
`secret/host/simplex-xftp` is a declared unknown (§8.1): confirming it needs an authorized
OpenBao unlock, and the value is never printable, so the audit cannot assert it.

Consequence for backup: a **file-level** copy of these volumes is CA-free by construction.
A **block-level** copy is not — `../guides/simplex-relay.md` §3 step 3 records that
"unlinking is not erasure: the blocks stay on the volume until the filesystem reclaims them,
which is acceptable only because the volume never leaves this node — if it ever does, rotate
the CA rather than shipping it". An offsite block copy is precisely the volume leaving the
node.

## 4. Loss cost, per volume

### 4.1 `smp-data` (queue store) lost

Concrete steps for every paired contact, in the order they are felt:

1. The daemon starts against a missing store and replays nothing (`restore_messages` on an
   empty log). Nothing is expected to error — the upstream shape is "an empty relay" — which
   is the silent failure `odd/tasks/smp-relay-pilot.md` S7 describes; the durable proof that
   a *restored* log is served as the same state is T7, still open.
2. Every message that was accepted but not yet downloaded is gone. The sender's client shows
   a delivery problem and the recipient never sees those messages on any device.
3. Queues referenced by the contact pairs no longer exist on the relay. Whether the clients
   re-create them automatically or need manual action is **unknown** (§8.3) — the honest
   statement is that delivery is broken until each pair re-establishes a queue, and the
   operator cannot shortcut that from the server side.
4. The identity is unaffected: fingerprint, address and the other contacts stay valid, so
   this is not a re-onboarding event — it is a *history* loss plus a delivery outage.

### 4.2 `smp-config` lost (and the relay re-initialised)

1. The `init-once` guard finds the state incomplete and wipes both mounts, then runs
   `smp-server init` again (`apps/simplex/base/smp/helm-release.yaml:78-91`).
2. `init` mints a **new** CA → **new fingerprint** → the `smp://<fingerprint>:<password>@…`
   address every device holds is now wrong.
3. Every client must re-add the server and every contact must exchange the new address out
   of band. `../guides/simplex-relay.md` §7 names this as the incident shape, not a retry.
4. The queue store on `smp-data` is *also* wiped by the same guard (step 1 deletes
   `/var/opt/simplex` too), so losing the config volume without a restore takes the queues
   with it.
5. The queue password is lost with the `ini` unless it is re-read from
   `simplex-secrets`/`k8s/simplex/simplex` — recoverable, because the password is
   *generated into* OpenBao and only *captured* in the `ini`
   (`contracts/contract.yaml:933-954`).

### 4.3 `xftp-config` lost

Same shape as §4.2 for the file relay: second `init`, new CA, new `xftp://` fingerprint,
every device re-adds the server. Nothing on `xftp-data` survives the same guard's wipe either
(`apps/simplex/base/xftp/helm-release.yaml:87-91`). Because of the `Delete` reclaim policy
this is one prune away (§3.6) and it is the loss with **no backup lane and no orphaned PV**
behind it.

### 4.4 `xftp-data` lost

1. Chunks for transfers in flight are gone; those transfers fail mid-download or mid-upload.
2. The sender re-sends. Nothing durable is lost: retention is 48 h, the sender can delete a
   chunk at will, and the store measured **0 files** on 2026-11-28. This is the one volume
   whose loss the class table already accepts (ADR-131 §1 `renewable`;
   `../guides/simplex-relay.md` §5 "the XFTP volume is transient by class").

### 4.5 What is *not* lost in any of those scenarios

- **The CA private key** — it is not on any volume (§3.7) and, by rule, never in the backup
  bucket (§2.3). It survives any in-cluster loss, subject to the custody unknown (§8.1).
- **The address and VIP allocation** — `192.168.100.246` (SMP) / `192.168.100.247` (XFTP) are
  declared in Git (`apps/simplex/base/smp/helm-release.yaml:186-194`,
  `apps/simplex/base/xftp/helm-release.yaml:168-175`) and re-created by Flux. Note ADR-153's
  caveat: the *address string* is a credential and changing it re-onboards clients.
- **Everything else in the cluster.** The relay is its own namespace with its own volumes,
  its own CA and no CNPG plane; no other workload's bytes are at risk from a relay restore.
- **The clients' own message history** already delivered lives on the devices, not on the
  relay. The relay is a transport with a 21-day window, not an archive.
- **The queue password** — recoverable from OpenBao (§4.2 step 5), not from a backup.
- **The Kubernetes objects** (Deployments, Services, CNPs, ExternalSecret) — a projection of
  Git, restored by `flux reconcile`, never by Velero.

## 5. Restore-drill gate

A restore is proven only by a drill that reads the bytes back and asks the application
whether they are its own state (`.agents/skills/velero-backup/SKILL.md` §4;
`../conventions/backup-lanes.md` R5: "`Backup Completed` proves nothing about
recoverability"). For this workload a drill must prove all of the following; anything less
is not a pass.

**Before the drill**

1. An on-demand `Backup` exists and reached `Completed`, and a `PodVolumeBackup` per intended
   volume carries a real Kopia `snapshotID`
   (`.agents/skills/velero-backup/SKILL.md` §2-§3). A `Schedule`'s existence is not evidence.
2. The capture is *whole-identity*: `smp-config` must be restored as a set — `ini` + `ca.crt`
   + `server.crt` + `server.key` + `fingerprint`. The `init-once` guard treats any partial
   state as "wipe and re-initialise" (`apps/simplex/base/smp/helm-release.yaml:78-86`), so a
   partial restore does not degrade, it **re-inits and strands every client**. The drill must
   assert all five files exist post-restore, before starting the daemon.
3. The capture is CA-free by construction: the restore target must show no `ca.key`
   (file-level mover), and the drill records that the restored volume is still inside the
   custody rule of `../conventions/certificate-authority-classes.md` §5.

**During the drill**

4. Restore into a **different** namespace with `namespaceMapping`
   (`.agents/skills/velero-backup/SKILL.md` §4; R9). Two things must be neutralised in the
   drill or it is not a drill but an outage: the restored `Service` objects must not request
   `192.168.100.246`/`.247` (the live relays already hold those LB IPAM addresses — the
   duplicate request stays `Pending` and looks like a restore failure), and the scratch
   namespace must not carry the `simplex` CNP scope.
5. For `longhorn-strict-local` (`WaitForFirstConsumer`) **create the reader pod first**, then
   wait for `Bound` (`.agents/skills/storage/SKILL.md` §9). Check the Longhorn `Node` CR's
   `storageAvailable`/`storageReserved`/`storageScheduled` before concluding anything about
   `insufficient storage`; ownership checks expect gid 568 and accept uid 0 or 568.
6. **Application-level verification, not `Bound` and not `Running`.** For SMP the gate is the
   `start` log's queue line — `notifications stored: …, queues: …` with a non-zero queue
   count (`../guides/simplex-relay.md` §5) — which is the only statement that the log the
   relay was restored *from* is the log it now serves. For XFTP the gate is that the daemon
   creates its files directory, starts, and still reports the configured retention/quota from
   the restored `ini`; a healthy-looking TLS handshake against an empty `files/` proves
   nothing (that exact false negative is recorded in `../guides/simplex-relay.md` §7).
7. A **byte-level** check on the store log before the app check
   (ADR-152 §5: "Proof is a byte comparison … plus the application's own integrity check").
   The log is append-only and compacted on start, so the comparison is size + head/tail
   digest, not a live `tar`.

**After the drill**

8. Delete the scratch namespace and the drill objects, and record the drill date next to the
   workload's verdict (R5). Record what the drill disproved as well as what it proved.
9. If the drill ever becomes a *live* restore, ADR-152 applies in full: it is a **cutover** —
   snapshot first, new claim beside the old, byte verification plus the application check,
   quiesce, switch through Git, soak one reconcile and one backup cycle, delete the old claim
   last. `kubectl edit pvc` on `storageClassName` is not an option (immutable), and
   `dataSource` restore is explicitly **unproven** in this repo (ADR-152 §7): the first drill
   that uses it must prove it, with a quiesced copy Job as the documented fallback.
10. The `keep` audit from `../conventions/storage-pvc-lifecycle.md` runs before any drill that
    touches a Helm-managed claim: a restored claim that Helm does not know about is a future
    prune.

## 6. Recommendation

The shape, in the repo's own terms. Nothing here is applied by this document (lane S5).

### 6.1 A Velero Schedule for `simplex` — the mixed shape, not the uniform one

`simplex` is **not** a uniform namespace: it holds three canonical volumes next to one
transient chunk store. That is the `media` composition, so the shape is the opt-in one
(`../conventions/backup-lanes.md` §4 "Two Schedule shapes"; precedent
`infrastructure/controllers/extended/storage/velero/base/schedules/media-canonical-daily.yaml`),
not the `headscale-daily-file-offsite` shape.

Proposed file: a new Schedule manifest named `simplex-file-daily` in
`infrastructure/controllers/extended/storage/velero/base/schedules/` (extension elided here
because the file does not exist yet and the link checker is not a planning tool), added to
that directory's `kustomization.yaml`. Same `spec.template` as the media precedent —
`defaultVolumesToFsBackup: false`, `snapshotVolumes: false`, `ttl: 720h`,
`storageLocation: default`, `excludedResources: [clusters.postgresql.cnpg.io,
scheduledbackups.postgresql.cnpg.io]` (kept for uniformity even though this namespace has no
CNPG) — with `includedNamespaces: [simplex]` and a cron staggered after the existing pair:
Barman 10:00 · headscale 14:30 · media 14:45 → **`0 15 * * *`** (single-node NVMe I/O,
`../conventions/backup-lanes.md` §5).

Membership is then per pod, by annotation, exactly as `mylar3` opts in:

| Pod | `backup.velero.io/backup-volumes` | Bytes that leave the node |
| --- | --- | --- |
| `smp` | `config,data` | the queue store and the identity/ini |
| `xftp` | `config` | the file relay's identity/ini |
| `xftp` | *(not `data`)* | nothing — the chunk store is class-excluded |

Why **file-level** and not `snapshotVolumes: true`: the Kopia mover reads live files; a block
snapshot of a config volume can still carry the unlinked `ca.key` blocks (§3.7). The
`snapshotVolumes: false` half of the mixed shape is therefore not an optimisation here, it is
the CA custody rule.

### 6.2 Longhorn: a label, not a new job — and no S3 task for the relays

The class jobs already exist and already fire (§3.4), so ADR-131 §3's ordering is satisfied
(jobs first, then labels, then a firing). What is missing is one imperative label per volume
(ADR-131 §3: membership is the Longhorn-native group label on the live `Volume` CR; a PVC
label does not enrol, measured 2026-11-13). The decision:

| Volume | Class | Group | Lane |
| --- | --- | --- | --- |
| `smp-data` | `irreplaceable` | `irreplaceable-local` | daily snapshot only — **no** S3 |
| `smp-config` | `irreplaceable` | `irreplaceable-local` | daily snapshot only — **no** S3 |
| `xftp-config` | `irreplaceable` | `irreplaceable-local` | daily snapshot only — **no** S3 |
| `xftp-data` | `renewable` | `renewable` | daily snapshot only, no S3 |

`irreplaceable-local` is ADR-131 §2's carve-out group: `0 3 * * *` / retain 7, **no `backup`
task**, for volumes whose offsite copy belongs to another plane. Using it for these three is
a deliberate extension of that carve-out — ADR-131 §2 names Barman and the OpenBao raft cron
as the offsite owners, and here the offsite owner would be the Velero/Kopia lane of §6.1 —
so the extension is a reason recorded next to the census rows plus an ADR-131 §2 amendment,
not a fourth group (ADR-131 §3: "the escape hatch is a reason recorded next to the census
row, not a new group").

Why **not** the plain `irreplaceable` group (which would add the weekly `backup` to
`s3://athanor-backups/longhorn`): a `task: backup` is a block-level copy. Of a config volume
that may still hold the unlinked CA key's blocks, and of a queue store that would then exist
in two offsite lanes (R2, ADR-082 "no byte twice"). One offsite owner per byte: Velero for
`simplex`, Longhorn for local rollback only. The snapshot is a **rollback**, never a backup —
it dies with the NVMe (R3).

`xftp-data` is the one arguable row: `renewable` (snapshot only) and `queue-or-ephemeral`
(nothing) both pass the member test and they agree on the thing that matters — no offsite
spend on re-acquirable bytes (`../guides/storage-management.md` §5.7; ADR-131 §1). Labelling
it `renewable` costs one ≤5 GiB snapshot and saves a 2 GiB in-flight re-upload; recording it
as `queue-or-ephemeral` costs nothing and loses only that convenience. Either is defensible;
what is not defensible is leaving it in the inert `default` group.

### 6.3 No new `VolumeSnapshotClass`, no new lane

`longhorn-snap` already carries `velero.io/csi-volumesnapshot-class: "true"` (measured,
§3.5), `longhorn-bak` deliberately does not, and the Velero server already has `EnableCSI` +
`defaultSnapshotMoveData: true`. A fix adds one Schedule file and four volume labels. It does
not add a bucket, a second BSL, a snapshot class, or a CronJob.

### 6.4 The CA rule this recommendation must not break

**CA private keys never enter the cluster's backup bucket.** Not as a file (they are not on
the volumes, §3.7) and not as a block (which is why §6.1 is file-level and §6.2 forbids the
block-level `backup` task for config volumes). Where the keys already are, and stay:

- `secret/host/simplex-smp` and `secret/host/simplex-xftp` in the **OpenBao host plane**
  (`odd/tasks/smp-relay-pilot.md` T5/T6; `../guides/simplex-relay.md` §3 step 3), never the
  `k8s/` tree (`contracts/contract.yaml:955-958`);
- with **offline custody** as the fallback the decision names (ADR-153 §2;
  `../conventions/certificate-authority-classes.md` §5).

Two consequences the fix must state rather than discover:

- **Restoring a config volume does not restore the CA, and restoring the CA does not restore
  a volume.** The CA restored from the host plane does not bring back the queue store. The
  two are separate recovery procedures with separate owners, and the drill in §5 tests them
  separately.
- **The `smp` queue password travels with `smp-config`.** The generated `ini` carries it in
  clear text (`../guides/simplex-relay.md`, §3 note; `contracts/contract.yaml:942-954`), so
  any offsite copy of that volume — including the file-level one recommended above — puts
  the queue-creation password in `s3://athanor-backups/velero/…`. That is a *declared* cost,
  not a surprise: the value is already in OpenBao, the bucket is in the same failure domain
  today (`../conventions/backup-lanes.md` §7.1: "offsite is currently a fiction"), and
  whoever holds the bucket can create queues on the relay with it. The mitigation, if one is
  wanted later, is to store the `ini` in the bucket as ciphertext or to exclude `config` from
  offsite and recover the identity from the host plane plus the ceremony — a decision, not a
  default.

### 6.5 The one thing to fix regardless of the lane

`xftp-config` should stop inheriting the chunk store's storage decision (§3.6): its content is
`irreplaceable` and its reclaim policy is `Delete` with no `keep`. Changing the class is a
**cutover**, not an edit (ADR-152: `storageClassName` is immutable; snapshot → new claim
beside the old → byte verification → switch through Git → soak → delete the old last), and
adding `helm.sh/resource-policy: keep` is a one-line manifest change that the same PR can
carry. Both are live mutations in a later lane; this document only names the defect and its
fix shape.

## 7. Per-volume lifecycle class

ADR-131 is explicit that the lifecycle class decides whether a volume is even **eligible**
for a lane, and that every volume gets exactly one class (ADR-131 §Decision: "Longhorn
membership is chosen by lifecycle class, not by app, and every volume gets exactly one
class"). Applied to the four relay volumes:

| Volume | Member test, applied | Class | Eligible mechanisms | Today |
| --- | --- | --- | --- | --- |
| `smp-data` | Losing it means reconstructing state that is in neither Git nor re-derivable from the app: the undelivered queues of every contact (§2.1) | `irreplaceable` | `file-offsite` (Velero/Kopia) + `volume-snapshot` rollback | no lane, no snapshot |
| `smp-config` | Losing it re-runs `init` and re-mints the CA: a full re-onboarding on every device, with no other copy of the `ini` outside the volume (§4.2) | `irreplaceable` | same, minus any block-level offsite (CA-free-block rule) | no lane |
| `xftp-config` | Same identity test — the file relay's `ca.crt`/`server.key`/`fingerprint`/`ini` (§3.6) | `irreplaceable` | `file-offsite` + `volume-snapshot` rollback; **and** a class/`keep` cutover | no lane, on a `Delete` policy |
| `xftp-data` | The app re-creates its content and the sender can resend; measured empty; 48 h retention (§2.2) | `renewable` (or `queue-or-ephemeral` — same lane verdict, §6.2) | `volume-snapshot` at most, never S3 | no lane |

RPO/RTO class per `../conventions/backup-lanes.md` §5: these are **class B — canonical app
data** (RPO ≤ 24 h, RTO ≤ 2 h, "`kopia-velero` daily + Longhorn daily snapshot"). Today's
satisfied RPO is *undefined*; after §6.1/§6.2 it becomes ≤ 24 h with a measured RTO from the
drill in §5, never assumed. A useful ceiling bounds the value of that RPO: the SMP store
expires messages at 21 days and XFTP at 48 h, so a capture older than the window restores an
empty window even when the restore itself is perfect.

Two census-hygiene notes for whoever lands the labels:

- ADR-131 §3 forbids **overlapping memberships** (two groups = two daily snapshots and, where
  both carry `backup`, the same blocks twice). All four volumes carry only `default` today,
  so the class label is a clean add, not a swap — but `default` must stay inert (ADR-131 §4).
- The class jobs exist and the volume does not know: this is the mirror image of the ADR-131
  §4 failure. Verify by **firing**, not by label: after the label, the next `0 3 * * *` must
  produce a `Snapshot` per volume (ADR-131 "Verification gates"; ADR-131 Consequences:
  "A label is not evidence; the firing is").

## 8. Declared unknowns

Honest gaps, each with why it could not be measured here.

1. **Whether the CA key export actually landed in the host plane.** The volumes show no
   `ca.key` (§3.7), so the deletion half of the ceremony ran; the export half
   (`secret/host/simplex-smp`, `secret/host/simplex-xftp`) needs an authorized OpenBao unlock
   and only *existence* could be listed even then — the value is never printable. Until it is
   confirmed, the custody story of §2.3 is a documented procedure, not a measured fact.
2. **Whether the deleted `ca.key` bytes are still in the volumes' free space.** Not
   measurable without reading raw blocks, which would print CA material and is forbidden. The
   consequence is doctrinal rather than measured: treat any *block-level* copy of the config
   volumes as a possible CA leak (§3.7, §6.4), which is why the recommendation is file-level.
3. **What a queue store loss actually does to the clients.** Whether each contact pair
   re-creates its queue automatically or needs manual action is upstream behaviour nobody has
   measured here. Only the drill (T7 in `odd/tasks/smp-relay-pilot.md`, still open) can
   answer it; §4.1 states the safe version ("delivery is broken until each pair
   re-establishes a queue") instead of a guess.
4. **The current queue count.** Log L3 of the lane records 0 → 4 when the operator's clients
   were configured; there is no in-image CLI that enumerates queues, and reading
   `smp-server-store.log` would print queue/contact metadata into a transcript. The drill's
   `start`-log line is the measurement to use, not this document.
5. **Whether a Velero file-level capture of the live store log is application-consistent.**
   The log is append-only and compacted on `start`, so a crash-consistent file copy is
   *likely* sufficient — but "likely" is not evidence, and the drill in §5 is what turns it
   into one.
6. **Whether the file copies restore cleanly into a different namespace.** R9 requires
   portability and the LB IPAM / CNP collisions in §5 step 4 are predicted, not observed.
7. **The durability of the destination itself.** `../conventions/backup-lanes.md` §7.1
   records that "offsite" is currently a fiction — RustFS is one replica on the same NVMe as
   Longhorn. Not re-measured here; it caps the value of any offsite lane this document
   recommends, and its owner is a storage lane, not this one.
8. **Whether `longhorn-distributed` volumes restore into `longhorn-strict-local`** (the
   cutover in §6.5 depends on it). ADR-152 §7 already flags `dataSource` as unproven; the
   first `xftp-config` cutover must prove it and record the result.
