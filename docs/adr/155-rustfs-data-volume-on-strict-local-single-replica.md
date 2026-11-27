# ADR-155: RustFS Data Volume Moves to `longhorn-strict-local`, One Replica, by Cutover

## Status

Proposed

- **Date:** 2026-11-27
- **Deciders:** Aner
- **Technical Domain:** Storage / S3 (RustFS) — class choice, replica count, migration shape
- **Related ADRs:** ADR-012 (Longhorn bind-mount substrate), ADR-041 (anti-sprawl, storage option 2), ADR-047 (bucket taxonomy), ADR-079 (why `local-path` is not acceptable behind canonical data), ADR-082 (Velero/Kopia plane and its RustFS BSL), ADR-097 (rustfs chart lineage), ADR-098 (`keep`, prune-on-upgrade, `existingClaim`), ADR-114 (replica 1 = one copy), ADR-131 (lifecycle classes and membership), ADR-145 (one strict-local stateful class), ADR-152 (storage mutations are cutovers), ADR-154 (B2 offsite destination — unimplemented)

## Context

`rustfs-data` is the single 100Gi volume behind the cluster's S3 surface. It holds
the buckets of ADR-047, including `athanor-vault` (Ente photo objects — `apps/ente/base/helm-release.yaml:69`)
and `athanor-backups`, which is simultaneously the write target of five CNPG
Barman stanzas (`apps/forgejo/base/storage/database-postgres.yaml:83`,
`apps/linkding/base/storage/database-postgres.yaml:60`,
`apps/miniflux/base/storage/cluster-postgresql.yaml:30`,
`apps/ente/base/storage/cluster-postgresql.yaml:53`,
`apps/atuin/base/storage/cluster-postgresql.yaml:52`), the Longhorn backup target
(`s3://athanor-backups@us-east-1/longhorn/`,
`infrastructure/controllers/core/storage/longhorn/base/helm-release.yaml:137`)
and the Velero/Kopia BSL (ADR-082). It is the most irreplaceable object in the
fleet that is not an application database, and it is the least protected.

The owner's instruction (2026-11-27):

> "primero hay que cambiar RustFs Data a una longhorn storage class pero sin que
> tenga data replication en tres lugares diferentes; analizar que storage class
> cambiamos y elegimos para RustFs Data y crear la documentation file
> justificando ese cambio ya que es un AD change de punta a punta"

Measured state, from the repository (this ADR was authored without cluster access;
every live number below is flagged as unmeasured and is re-measured in step 3 of
the migration):

- The volume is provisioned by `local-path-retain` — `Retain`,
  `WaitForFirstConsumer`, no parameters
  (`infrastructure/crds/system/storage-classes/storage-classes.yaml:1-7`).
  `local-path` supports neither `VolumeSnapshot` nor `allowVolumeExpansion`, and
  the volume belongs to no Longhorn recurring-job group because it is not a
  Longhorn volume at all. There is no snapshot, no expansion, and no local
  rollback for the vault bucket.
- **The class value in the HelmRelease is inert.**
  `storageclass.name: local-path-retain` (`infrastructure/controllers/extended/storage/rustfs/base/helm-release.yaml:164`)
  renders nothing, because `mode.standalone.existingClaim.dataClaim: "rustfs-data"`
  (`:44-45`) makes the chart emit no PVC template at all — established from stored
  release manifests in ADR-098 §Context ("the new chart with
  `existingClaim.dataClaim: "rustfs-data"` renders **no PVC at all**; `templates/pvc.yaml`
  is gated on an empty `dataClaim`"). Editing that value to a Longhorn class
  therefore changes nothing and produces an empty-diff PR that reads as a fix. The
  claim itself is a live object nobody in Git owns: the only manifest-shaped slot
  for it, `infrastructure/controllers/extended/storage/rustfs/base/storage/pvc.yaml`,
  is a **0-byte file** (a rename artifact from `ac1f3ab18`), referenced by
  `infrastructure/controllers/extended/storage/rustfs/base/storage/kustomization.yaml:5`.
- `local-path-retain` saved this volume once already: the 2026-10-27 chart switch
  deleted the helm-managed PVC on 3/3 upgrades and the bytes survived only because
  the PV was `Retain` and went `Released` (ADR-098 §Context). `Retain` is a
  non-negotiable property of whatever class holds it now.
- The cluster is one node. Every Longhorn class in the SSOT already runs
  `numberOfReplicas: "1"` (`storage-classes.yaml:22,36,50,63,77`), ADR-114 records
  why ("Replica 1 is one copy: there is no 2x disk cost"), and the storage guide's
  single-node note states that Longhorn buys zero HA here. A 3-replica request is
  not a durability setting on this cluster; it is a permanently degraded volume.
- One constraint is specific to this volume and changes the backup lane: its data
  *is* the backup plane. `s3://athanor-backups/longhorn` lives inside it, and the
  Velero/Kopia repositories live inside it, so a Longhorn `backup` task on this
  volume would ship its blocks back into the same PVC. The offsite copy that would
  break that circularity is ADR-154's B2 mirror, which is **unimplemented** — and
  `docs/conventions/backup-lanes.md` §7.1 already names the consequence: "offsite
  is currently a fiction".

## Decision

### 1. The target class is `longhorn-strict-local`

`longhorn-strict-local` (`storage-classes.yaml:63-72`) is the class for
`rustfs-data`: `driver.longhorn.io`, `numberOfReplicas: "1"`, `Retain`,
`WaitForFirstConsumer`, `fsType: ext4`, `dataLocality: strict-local`,
`disableRevisionCounter: "true"`, `allowVolumeExpansion: true`. In terms of what
this volume needs it delivers exactly four things `local-path-retain` cannot:
snapshots (the `longhorn-snap` / `longhorn-bak` classes exist and are proven),
in-place growth, membership in a lifecycle class (ADR-131), and the strictest
locality contract in the SSOT.

It is also the class ADR-145 already decided for stateful canonical data. ADR-145
retired `longhorn-postgres` on the ground that a second class with identical
parameters "carries no different behaviour"; creating a `longhorn-rustfs` class
with the same body would re-open exactly that. No StorageClass is created,
renamed or re-parameterised by this record.

### 2. `numberOfReplicas` stays at 1 — and the reason is not cost

- **Replicas are node-failure protection, and there is one node.** Longhorn places
  one replica per node; with a single node, a request for 3 yields one scheduled
  replica and a volume that reports degraded forever. The rebuild loop it triggers
  is pure churn. Nothing about requesting 3 produces three copies of these bytes.
- **Copies on the same node share one failure domain.** Disk loss, host loss,
  controller or PSU loss take every copy on that node together — the rule
  `docs/conventions/backup-lanes.md` R3 already states ("same-disaster-domain
  copies are rollback, not backup"). Replicas on one NVMe would buy protection
  against replica-level corruption only, at N× the provisioned capacity of the
  irreplaceable plane.
- **This migration is not a durability upgrade, and must not be sold as one.** It
  buys local rollback (snapshots), growth and lifecycle membership. Survival of
  disk or host loss still depends exclusively on the offsite lane, which does not
  exist yet (ADR-154, decision 4 below).
- Trade-off accepted: a silent bit-level corruption in the single replica is
  detectable by Longhorn's checksums but not repairable from a sibling copy.
  Snapshots are the first line; the B2 mirror is the real one.

`dataLocality: strict-local` is the right knob rather than `best-effort`: it
forbids the engine from attaching a volume whose replica is not on the consuming
node, so if the cluster ever grows, a mis-placed replica fails loudly instead of
quietly being served across the network. `disableRevisionCounter` removes a write
per I/O cycle that only exists to order multi-replica rebuilds. `WaitForFirstConsumer`
delays binding until a consumer is scheduled, so the volume is created on the node
that will actually mount it (on one node this also avoids minting a volume nothing
uses; it means a `Pending` claim is expected until the consumer pod exists — see
`docs/conventions/storage-pvc-lifecycle.md`, restore-drill gate 3).

### 3. The class change is a cutover, never an in-place edit

`spec.storageClassName` is immutable (ADR-152 decision 1; `local-path` volumes
cannot even grow). The migration is therefore the ADR-152 / `.agents/skills/pvc-mutation/SKILL.md`
sequence, adapted to the two facts that make this volume harder than a normal
cutover: `local-path` offers no pre-cutover snapshot, and there is no independent
copy of the bytes to fall back on.

1. **Classify.** "different class" → cutover. Nothing is edited in place; the
   `storageclass.name` value in the HelmRelease is inert (Context) and stays
   untouched by the migration commit.
2. **Snapshot first — impossible here, stated rather than skipped.** ADR-152
   decision 4 is explicit that `local-path-*` volumes are migrated with the
   consumer quiesced and that the limitation is declared in the plan, not
   discovered during it. The retained old volume *is* the snapshot; that is why
   step 9 is the point of no return.
3. **Measure before touching anything (read-only).** Used bytes per bucket
   (`du -sb`, object counts, or the S3 API's own listing), the live PVC/PV UIDs and
   the PV's `reclaimPolicy`, and who owns the claim today (chart revision vs a
   Kustomization inventory — `storage-pvc-lifecycle.md` pre-change "Ownership map").
   If the ownership map shows the claim is chart-owned with
   `helm.sh/resource-policy: keep`, that is re-verified, not assumed.
4. **Quiesce, then copy file-level.** Scale the RustFS deployment to 0 (the writer
   must be gone before the copy — `pvc-mutation` hard rule), then run one copy Job
   in `rustfs` mounting the old claim read-only and the new claim read-write, using
   `rsync -aHAX --numeric-ids` (hardlinks, ACLs, xattrs and numeric ownership are
   mandatory: the workload runs as uid/gid 1001 and an ownership shift is a
   corrupted store, not a cosmetic difference). `ReadWriteOnce` is node-scoped, so
   the copy pod can mount the local-path volume once the RustFS pod is gone — that
   is the only window in which it can.
5. **Verify bytes, then the application.** `du -sb` plus file count on both sides,
   and a second `rsync --checksum --dry-run` pass (or an sha256 manifest) to catch
   silent truncation that totals cannot see. Record the numbers. "Copy finished"
   and "pod Running" are not verification (ADR-152 decision 5).
6. **Switch through Git.** The new claim is authored in the empty
   `infrastructure/controllers/extended/storage/rustfs/base/storage/pvc.yaml` — this migration is also the moment the repo
   finally owns the claim instead of leaving it to chart history — carrying
   `helm.sh/resource-policy: keep` (ADR-098) and `storageClassName: longhorn-strict-local`,
   and `mode.standalone.existingClaim.dataClaim` is repointed at it. No live patch
   (the freeze rule in `storage-pvc-lifecycle.md` applies). Verify the binding names
   the **expected** PV: the new claim's UID is young and its `spec.volumeName` is a
   Longhorn PV, not the old local-path one.
7. **Verify every consumer path.** Bucket-by-bucket object-count and byte totals
   against step 3; one known-key GET from `athanor-vault` and one from
   `athanor-backups/longhorn`; Ente Museum serving photos (`/ping` is its only health
   route — `.agents/skills/ente-operator/SKILL.md`); Velero `BackupStorageLocation`
   `available: true` and the next scheduled `Backup` `Completed`; a Barman
   `ScheduledBackup` completing, or `barman-cloud-backup-list` through the API
   listing the pre-migration backups.
8. **Soak one reconcile and one backup cycle**, old claim still present.
9. **Delete the old claim last.** The `Retain` PV goes `Released` and the bytes stay
   on node disk; deleting the PV object and the host directory reclaims the space
   and is a separate, destructive, human-authorized step. After the switch and
   before deletion, the new volume also receives its lifecycle label
   (`irreplaceable-local`, decision 4) on the Longhorn `Volume` CR — one imperative
   label, one volume, one authorized step (ADR-131 §3), never in this record.

**Rollback** is "repoint `existingClaim.dataClaim` back and reconcile" — valid only
while the old claim and PV exist, and it costs every write made after the switch.
Once the old PV is deleted, rollback becomes a restore from the offsite copy, which
does not exist. That is the risk, not a footnote.

### 4. Backup lane: snapshots only (`irreplaceable-local`), never a class S3 backup

`rustfs-data` is `irreplaceable` under ADR-131 §1 (losing it loses Ente photos and
the Barman history that the CNPG plane's recovery depends on; nothing re-derives
it). It takes the **local-only** group: `irreplaceable-local` (`0 3 * * *`, retain
7, no `backup` task — the job already exists at
`infrastructure/controllers/core/storage/longhorn/base/storage/class-recurring-jobs.yaml:68-80`).

The reason is structural, not stylistic: the `irreplaceable` group's weekly
`backup` task ships blocks to `s3://athanor-backups/longhorn`, which is *inside* the
volume being snapshotted. A backup of the backup target, written into itself,
protects against nothing and doubles the space it occupies. ADR-131 §2's carve-out
covers volumes whose offsite copy belongs to an owning plane; here the owning plane
is the ADR-154 B2 mirror, so this ADR records `irreplaceable-local` as the intended
class and leaves the label application to its own authorized step. ADR-131 §6's
census does not contain this volume today because the census is Longhorn-scoped;
after the cutover it belongs in that table, and the next census update adds it.

No Velero lane covers it, verified: exactly two `Schedule` instances exist
(`file-daily.yaml`, `includedNamespaces: headscale-system`; `media-canonical-daily.yaml`,
`includedNamespaces: media`) and neither includes `rustfs`, so there is no
double-lane violation to exclude today (ADR-082 R2). Any future `rustfs` Schedule
must carry `velero.io/exclude-from-backup: "true"` on this claim, because the Kopia
mover's only BSL is this same volume.

### 5. What this ADR does not cover

- **The offsite lane.** ADR-154's B2 mirror is unimplemented and this migration does
  not make a single copy leave the host. Moving `local-path` → `longhorn-strict-local`
  with one replica changes nothing about disk or host loss. Nothing in this record
  may be read as satisfying ADR-047's offsite claim.
- **A restore drill.** `backup-lanes.md` R5: an unexercised backup is a wish. No
  drill exists for `rustfs-data`, and this record does not create one; it only makes
  one possible (a snapshot exists to restore from).
- **The live label, the recurring-job membership and the deletion of the old PV.**
  Each is a separate human-authorized step (`ADR-131 §3`, `pvc-mutation` §7).
- **Sizing policy beyond the current 100Gi.** Growth becomes an in-place operation
  after this change, and any decision to grow is a separate one.
- **Bucket taxonomy, credentials, and the RustFS chart lineage** (ADR-047/035/088/097).

## Considered Options

| Class | Verdict | Why |
| --- | --- | --- |
| `longhorn-strict-local` (chosen) | **Accept** | The only class that is `Retain`, replicas 1, snapshot-capable, expandable, `strict-local` and already the SSOT's single stateful class (ADR-145) |
| `local-path-retain` (status quo) | **Reject** | No snapshot, no expansion, no lifecycle membership: the vault bucket has zero local rollback, and a full 100Gi volume forces another migration. Kept as the *source* of the cutover |
| `local-path-delete` | **Reject** | The cluster default; `Delete` reclaim on canonical data is the ADR-079 §2 footgun |
| `longhorn-distributed` | **Reject** | `Delete` reclaim (`storage-classes.yaml:22-30`) — a deleted PVC is a wipe. `dataLocality: disabled` also gives up the placement guarantee |
| `longhorn-media-xfs` | **Reject** | `Delete` reclaim, and the xfs/`best-effort` media-library profile (ADR-114) is not the canonical-state profile |
| `longhorn-media-retain` | **Reject** | It would work mechanically (`Retain`, replicas 1, expandable), but it is the media-library class by its own comment and ADR-114; `best-effort` locality is a weaker contract than `strict-local`, and xfs buys no measured benefit for an object store while adding a second file-system profile to the canonical lane |
| `longhorn-rwx-shared` | **Reject** | NFS 4.1 + `Delete` reclaim: RustFS is the single writer of its own filesystem, and an NFS hop in front of the S3 data plane is added latency plus a second failure mode for no sharing benefit |
| A new dedicated `longhorn-rustfs` class | **Reject** | Its body would duplicate `longhorn-strict-local` field for field — precisely what ADR-145 retired `longhorn-postgres` for, and contrary to ADR-041's anti-sprawl rule |
| Keep `local-path` + an app-level replication job | **Reject** | Reimplements snapshots, expansion and lifecycle in a CronJob; still no `VolumeSnapshot`, still no class membership, and adds a second source of truth |

## Consequences

### Positive

- The vault bucket gains a local rollback lane it has never had: `longhorn-snap`
  snapshots at `0 3 * * *` retain 7 under `irreplaceable-local`.
- `allowVolumeExpansion: true` replaces "a second full migration when the store
  fills", which was the only growth path under `local-path-retain`.
- The claim becomes a Git object with `keep`, closing the hole ADR-098 documents
  and removing the "who owns `rustfs-data`?" question that the 0-byte placeholder
  left open.
- The volume joins the ADR-131 taxonomy, so "how protected is this?" has a queryable
  answer instead of an implicit "not at all".
- No new StorageClass, no new retention profile, no new class name to keep in sync.

### Negative / Trade-offs

- **A maintenance window with the S3 API down.** During the copy every consumer
  path is offline: five CNPG clusters cannot archive WAL, Velero/Kopia cannot reach
  the BSL, Longhorn has no backup target, Ente serves no photos, and the offsite
  mirror (once implemented) has nothing to read. The window is proportional to the
  used bytes — 100Gi is the *request*; the used size is measured in step 3.
- **WAL headroom bounds the window.** PostgreSQL retains WAL segments until they
  archive, so a bounded outage costs space, not PITR continuity — but the space is
  finite: `forgejo-db-1-wal` is 20Gi with ~14.6Gi in use at the last census
  (ADR-131 §6) and the other four are 3Gi/3Gi/2Gi. Exceeding headroom stalls writes
  on those primaries. Schedule away from the 10:00 Barman base backups, the 14:30
  Velero window and the 03:00 snapshot window, and take a fresh base backup
  immediately before the window so the archive gap is bounded by a known-good base.
- **The copy is a one-shot data operation with no snapshot behind it.** A bug in the
  copy or verification step is not recoverable from a Longhorn snapshot; the old
  volume is the only copy until step 9 completes.
- **Deleting the old PV is irreversible** and, with the offsite lane still a
  fiction, leaves `athanor-vault` on exactly one NVMe copy.
- **A large volume joins the busiest class.** `longhorn-strict-local` already carries
  the stateful fleet; an engine or node-level fault in that engine now also takes
  the S3 data plane down with everything else.
- **Single replica cannot self-heal corruption** from a sibling copy, as stated in
  decision 2.

## Revisit triggers

- **The B2 mirror lands (ADR-154).** Re-read decision 4: once a real offsite copy
  exists, this volume's lane argument changes, and the `irreplaceable-local`
  choice must be re-justified rather than inherited.
- **The cluster gains a second node.** Replicas become a real durability setting;
  the choice of 1 is then a new decision, not a default (and `strict-local` starts
  costing attach failures).
- **The 100Gi request approaches full.** Growth is now in place, but the resize and
  the filesystem-grew verification are their own step (ADR-152).
- **The first restore drill from this volume** either passes (then record it as the
  R5 proof) or fails (then the lane, not the class, is the suspect).
- **Longhorn grows a first-class volume-migration API** — the copy step shortens;
  the ordering does not (ADR-152 revisit trigger).

## References

- `infrastructure/crds/system/storage-classes/storage-classes.yaml:1-7,22-30,36-44,50-58,63-72,77-86` — all seven classes, measured field by field
- `infrastructure/controllers/extended/storage/rustfs/base/helm-release.yaml:44-45,163-165` — `existingClaim.dataClaim: "rustfs-data"` plus the inert `storageclass.name` / `dataStorageSize` values
- `infrastructure/controllers/extended/storage/rustfs/base/storage/pvc.yaml` — 0-byte placeholder, the slot the Git-owned claim lands in
- `infrastructure/controllers/core/storage/longhorn/base/helm-release.yaml:137` — `backupTarget: s3://athanor-backups@us-east-1/longhorn/`, i.e. inside this volume
- `infrastructure/controllers/core/storage/longhorn/base/storage/class-recurring-jobs.yaml:68-80` — the `irreplaceable-local` snapshot-only job
- `docs/conventions/storage-pvc-lifecycle.md` — cutover contract, `keep` audit, ownership map, restore-drill gates
- `.agents/skills/pvc-mutation/SKILL.md` — the agent-facing procedure this ADR's step list follows
- `docs/conventions/longhorn-recurring-jobs.md` — membership is a live `Volume` label, never a PVC label
- `docs/conventions/backup-lanes.md` R2/R3/R5, §7.1 — one byte one lane, same-domain copies are rollback, offsite-is-fiction
- `docs/guides/storage-management.md` §1, §5.8 — class SSOT table and the single-stateful-class rule
