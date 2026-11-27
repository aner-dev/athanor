# Storage Management Guide

Assembled standard, not a new decision. Every rule below already exists in
the cited source; this guide only collects the scattered pieces into one
place. Where sources contradict, the drift is named explicitly and the
authoritative source wins until the owning ADR resolves it (T3).

Authority order: ADRs → this guide → conventions → skills.
This guide never invents class names, schedules, or endpoints.

## 1. StorageClasses (SSOT)

Source: `infrastructure/crds/system/storage-classes/storage-classes.yaml`
(7 classes). Class names come only from that file — never bare names, never
invented (skill rule: `.agents/skills/workload-decision-review/SKILL.md`).

| Class | Provisioner | Reclaim | Binding | Parameters | Use for |
|---|---|---|---|---|---|
| `local-path-retain` | rancher.io/local-path | Retain | WaitForFirstConsumer | — | Caches/ephemerals where the bytes must survive pod churn but need no snapshots |
| `local-path-delete` | rancher.io/local-path | Delete | WaitForFirstConsumer | cluster default (`storageclass.kubernetes.io/is-default-class: "true"`) | Ephemerals only. NEVER for primary data (Delete reclaim is a footgun — ADR-079 §2) |
| `longhorn-distributed` | driver.longhorn.io | Delete | Immediate | replicas 1, ext4, dataLocality disabled | Reconstructible data that wants Longhorn snapshots but no locality pinning |
| `longhorn-media-xfs` | driver.longhorn.io | Delete | Immediate | replicas 1, xfs, best-effort | Reproducible media and download queues (re-downloadable) |
| `longhorn-media-retain` | driver.longhorn.io | Retain | Immediate | replicas 1, xfs, best-effort | Owned irreplaceable personal libraries, Audiobookshelf |
| `longhorn-strict-local` | driver.longhorn.io | Retain | WaitForFirstConsumer | replicas 1, ext4, strict-local, revision counter off | Stateful single-node canonical sqlite, file state and CNPG data/WAL (ADR-145); OpenBao (ADR-041 storage option 2) |
| `longhorn-rwx-shared` | driver.longhorn.io | Delete | Immediate | replicas 1, ext4, disabled locality, NFS 4.1 | One writer + RO readers across layers (`subPath` for RO readers only — a writing importer needs the whole volume, or `link(2)` returns EXDEV) |

`longhorn-postgres` is retired (ADR-145): never declare it for a new PVC.
CNPG data and WAL use the single `longhorn-strict-local` class, and
CNPG-generated PVCs carry `velero.io/exclude-from-backup: "true"` via
`inheritedMetadata.labels`.

Reference template (parameter catalog, never applied directly):
`infrastructure/crds/system/storage-classes/storage-classes-reference.yaml`
(`longhorn-complete-reference`: TRIM/noatime mount options, topology,
encryption, over-provisioning, `recurringJobSelector`, migratable flags).
Consult it when tuning a class; change the real classes only via a new ADR.

Single-node note: this cluster is one node. Every CNPG Cluster runs
`instances: 1` with `enablePDB: false` and no anti-affinity
(`apps/forgejo/base/storage/database-postgres.yaml`, ADR-079 §Context), so
CNPG buys zero HA here — replication lives at the application layer for a
future multi-node day, not today. Longhorn likewise buys zero HA on one
node and pays small userspace-engine IOPS overhead; accepted because the
backup strategy depends on Longhorn snapshots, which `local-path` cannot
provide (ADR-079 §2).

## 2. ADRs that govern storage

- **ADR-023** (`docs/adr/023-dedicated-longhorn-storage-class-for-postgresql-cnpg.md`):
  created dedicated `longhorn-postgres` (strict-local + 1 replica). It is
  load-bearing history, not the current binding target; ADR-145 supersedes
  its class-governance half.
- **ADR-145** (`docs/adr/145-one-strict-local-stateful-storage-class.md`):
  binding convergence. `longhorn-postgres` is retired; every CNPG `storage`
  and `walStorage` uses `longhorn-strict-local`, and CNPG-generated PVCs
  carry `velero.io/exclude-from-backup: "true"` via `inheritedMetadata.labels`.
- **ADR-041** (`docs/adr/041-standardization-of-intra-namespace-network-policy-baseline.md`,
  storage option 2): reuse `longhorn-strict-local` (Retain, revision counter
  off) instead of provisioning per-app encrypted classes; no triple-layer
  encryption tax on single node.
- **ADR-079** (`docs/adr/079-headscale-storage-sqlite-over-postgres.md`): sqlite-over-CNPG
  precedent — small single-writer control-plane data stays on sqlite
  (`5Gi` on `longhorn-strict-local`), WAL-safe file copies
  (`sqlite3 .backup`, never naive `tar` of the live WAL-mode file),
  Longhorn snapshots + Velero for DR, revisit only on named triggers
  (>~50 nodes, real HA need, PITR/audit need).
- **ADR-082** (`docs/adr/082-velero-kopia-backup-plane.md`): Velero + Kopia is the
  single offsite file-backup plane (BSL to RustFS); schedules staggered;
  Kopia over Restic (upstream default, multi-small-file win); node-agent
  needs real resources.
- **ADR-098** (`docs/adr/098-helm-managed-pvc-lifecycle-keep.md`): every helm-managed
  PVC template MUST carry `helm.sh/resource-policy: keep` (Helm 4 SDK
  prunes on upgrade); chart switches MUST diff the release resource set;
  `existingClaim`-first; pre-window proof; Released PVs are manual-recovery
  objects. Procedure: `docs/conventions/storage-pvc-lifecycle.md`.

Related (referenced, not restated): ADR-047 (4-bucket taxonomy:
`athanor-backups`, `athanor-vault`, `athanor-media`, `athanor-public`),
ADR-052 (Barman S3 strategy for CNPG), ADR-035 (per-app S3 credential
paths), ADR-012 (Longhorn substrate), ADR-065 (no vendored values).

## 3. PVC lifecycle (ADR-098 procedure)

Normative checklist: `docs/conventions/storage-pvc-lifecycle.md` — paste
the evidence into the PR; a storage PR without it does not merge.

One-line version: **no `keep`, no data guarantee.** Any change touching a
helm-managed PVC (chart switch, values reshaping volumes, StorageClass
moves, new stateful workload) runs the pre-change read-only gates
(resource-set diff, `keep` audit, ownership map, pre-window proof), watches
the first reconcile, and confirms the live binding afterwards.

## 4. Storage + backup triage (Q0–Q2)

From `.agents/skills/workload-decision-review/SKILL.md` (triage section).
Class + backup lane are always decided together; never emit storage
without a backup verdict.

- **Q-1 Intent pasted?** Trust `docs/conventions/deployment-intent.md`
  answers for Q0–Q2, skip rediscovery; unknowns stay explicit.
- **Q0 Stateless?** Ordered chain, stop at first hit: chart truth
  (`helm show values` at pin for `persistence.*`) → upstream docs semantics
  (cache vs canonical) → live + repo SSOT (7 allowed names; live
  `kubectl get pvc,helmrelease -n <ns>` or cached `apps/<app>/base/storage/` (pattern: substitute the app name),
  cached-only = PROVISIONAL). Contradiction (Q0 stateless but PVC Bound)
  STOPS and asks. No persistent state → NO PVC, NO backup, STOP.
- **Q1 CNPG-managed Postgres?** Force `longhorn-strict-local` for `storage` +
  `walStorage` (ADR-145) and propagate
  `velero.io/exclude-from-backup: "true"` through `inheritedMetadata.labels`;
  force Barman `barmanObjectStore` to `s3://athanor-backups/<app>/` via
  cluster-local RustFS endpoint; set `athanor.io/requires-s3: "true"` with
  ns `s3-client`. Do NOT use Velero per-DB or VolumeSnapshot as primary.
  STOP, skip Q2.
- **Q2 Native file/data?** Sub-gates (Navidrome reference case): Q2a
  producer-vs-consumer ownership; Q2b reconstructible (snapshots only, never
  S3) vs canonical (RustFS lane required); Q2c shared mount
  (`longhorn-rwx-shared` or existingClaim RO, never owned RW over producer
  data); Q2e single-volume constraint (one volume, and **`subPath` only for
  READERS**: a writer that imports into the same pipeline — download client,
  library manager — MUST mount the whole volume, because a `subPath` mount is a
  separate filesystem view and `link(2)` across it returns `EXDEV`, silently
  turning a hardlink import into a 2x copy that orphans the seed;
  `incomplete/` no backup, `complete/` snapshots only, library Retain); Q2d
  class + size. NEVER `local-path-delete` for primary data.

HOW (authoring) lives with the owner skills; this guide owns WHAT.

## 5. Gap closures (the 8 genuine gaps)

### 5.1 PVC sizing methodology

Size = chart default (or measured live usage) + growth headroom, recorded
in the verdict. Precedents (all `storage.size` + `walStorage.size` where
present):

- Minimal CNPG: atuin `2Gi`, no separate WAL volume
  (`apps/atuin/base/storage/cluster-postgresql.yaml`).
- Small app DB: miniflux `5Gi` + `3Gi` WAL
  (`apps/miniflux/base/storage/cluster-postgresql.yaml`).
- Large app DB: forgejo `60Gi` + `20Gi` WAL (check live file; ADR-079 cites
  an older `60Gi + 10Gi` — live manifest wins for numbers).
- Small sqlite: headscale `5Gi` single PVC holding DB + keys
  (`apps/headscale/base/headscale-server.yaml`).

Rule: start from the closest precedent above, adjust for measured data +
retention window (Barman `retentionPolicy: "30d"` bounds WAL growth),
record the reasoning. Never copy a size without naming the precedent.
Expansion is allowed (`allowVolumeExpansion: true` on all Longhorn
classes); shrinking is not — size up deliberately.

### 5.2 CNPG vs sqlite vs local-path matrix

| Workload shape | Engine | Class | Backup lane | Precedent |
|---|---|---|---|---|
| Multi-table relational, needs PITR / audit / concurrent writers | CNPG Cluster (`instances: 1`, PDB off, no anti-affinity on single node) | `longhorn-strict-local` (storage + walStorage, ADR-145) | Barman to `s3://athanor-backups/<app>/` (§5.5 minimum); CNPG PVCs excluded from Velero | miniflux, forgejo, atuin (not deployed) |
| Small single-writer control-plane state (nodes/users/keys, history, bookmarks engine needs PG but data is tiny) | sqlite file on a PVC | `longhorn-strict-local` | Longhorn snapshots + Velero file offsite; WAL-safe `.backup` copies, never live `tar` | headscale (ADR-079, binding) |
| Cache, queues, re-downloadable pipelines | Files, no DB engine | `longhorn-media-xfs` or `longhorn-distributed` | Snapshots only, never S3 | Q2b rule |
| Ephemerals, throwaway scratch | Files | `local-path-delete` (default) or `local-path-retain` if survival across churn matters | None | ADR-079 §2 |

`local-path` is valid for caches/ephemerals, never for the canonical
control-plane DB (no snapshots voids the backup strategy — ADR-079 §2).

### 5.3 Ownership arbiter: Velero vs Longhorn vs Barman vs kopia

SPLIT rule (ADR-082 §Decision-1, "no byte backed up twice"):

- **Velero (+Kopia data mover)**: Kubernetes objects + owned file PVCs →
  offsite to RustFS BSL. Transient CSI snapshots only (data-movement path);
  never the durable copy.
- **Longhorn**: fast local rollback (volume snapshots, `longhorn-snap`) +
  on-demand S3 (`longhorn-bak`) for pre-upgrade and self-DR. Persistent/ops
  plane.
- **Barman**: CNPG point-in-time recovery → `s3://athanor-backups/<app>/`
  (WAL archiving + `ScheduledBackup` CRs). The ONLY
  Postgres backup plane.
- **Velero + kopia file offsite**: owned canonical file data (sqlite,
  bookmarks, history) → RustFS, on schedule.

WHEN table (which lane fires when):

| Lane | Trigger | Mechanism | Destination |
|---|---|---|---|
| Barman WAL + base | Continuous + scheduled (`ScheduledBackup`; miniflux precedent `0 0 10 * * *`, the 10:00 norm) | CNPG `barmanObjectStore` | `s3://athanor-backups/<app>/` |
| Velero file offsite | Scheduled `30 14 * * *` (after Barman 10:00; ADR-082 implementation note moved it off the 11:00 reboot window) + pre-upgrade on demand, TTL 30d | Velero Backup/Schedule + Kopia mover | RustFS BSL `s3://athanor-backups/velero/` (single shared *prefix* — one BSL cannot express per-app prefixes; never collides with Barman `<app>/` keys; split into per-app BSLs when a 2nd pilot lands). Repositories are **per namespace** under that prefix (`velero/kopia/<ns>`; measured 2026-11-25: two `BackupRepository` objects, each `Ready`), so "one repository" is never the right mental model — see `docs/research/kopia-engine-architecture.md` §4 |
| Longhorn daily snapshot | Scheduled daily (`0 3 * * *`, retain 7 — `docs/conventions/longhorn-recurring-jobs.md`) | RecurringJob `task: snapshot`, per-app group | Local NVMe (`longhorn-snap` class) |
| Longhorn weekly S3 | Scheduled weekly (`0 4 * * 0`, retain 4) | RecurringJob `task: backup` | `s3://athanor-backups/longhorn` (cluster defaultBackupStore, no per-job wiring) |
| Pre-upgrade / pre-change | On demand, before any storage-touching reconcile | Manual `VolumeSnapshot` (`snap`) or `bak` + verified restorable backup per §3 | Local, then S3 for `bak` |

CNPG is EXCLUDED from Velero per-DB coverage: Q1 forces Barman and
prohibits Velero per-DB or VolumeSnapshot as primary. CNPG-generated PVCs
opt out explicitly with `velero.io/exclude-from-backup: "true"` propagated
through each Cluster's `inheritedMetadata.labels` (ADR-145); no
`volumePolicies` ConfigMap exists. Snapshot lane split
(on-demand CSI vs scheduled Longhorn retention) is ADR-108; this section
states ownership only.

Longhorn-S3 is ON-DEMAND ONLY as a primary offsite story (ADR-082: Longhorn
`backupTarget` rejected as primary — no object backup, no filtering, no
schedule CRDs); its only scheduled S3 presence is the weekly RecurringJob
above, which complements Velero rather than replacing it.

**Coverage reality (2026-11-25):** the live Velero `Schedule` is pilot-scoped to
`headscale-system` only, so the Velero file lane does NOT yet cover any other
namespace. The binding per-deployment rules — one declared lane per workload, no
byte in two lanes, RPO/RTO classes, exclusion mechanics, what Velero does not
cover — live in `docs/conventions/backup-lanes.md`; the measured gap list lives
in `odd/tasks/velero-backup-coverage.md`. This section states lane ownership and
mechanics only.

### 5.4 VolumeSnapshotClass naming (canonical)

Exactly two classes, defined in
`infrastructure/controllers/core/storage/longhorn/base/storage/snapshot-class.yaml`:

- `longhorn-snap` (`type: snap`) — in-cluster local snapshot on NVMe.
- `longhorn-bak` (`type: bak`) — ships block deltas to the S3 backupTarget;
  deleting the VS prunes S3 blocks (`deletionPolicy: Delete`).

`longhorn-snapshot-vsc` does not exist. Any manifest citing it is drift:
both classes are defined in
`infrastructure/controllers/core/storage/longhorn/base/storage/snapshot-class.yaml`,
and app-level wiring on `longhorn-snap` is the same shape for any workload —
the historical example lived in `apps/linkding/base/`, which is excluded from
current doctrine (deployment under review). Grep for the class name before
authoring any snapshot manifest.

### 5.5 Minimal-CNPG backup minimum

Every CNPG Cluster ships, at minimum, the miniflux-shaped backup stanza
(`apps/miniflux/base/storage/cluster-postgresql.yaml` — additive, safe):

```yaml
backup:
  retentionPolicy: "30d"
  barmanObjectStore:
    destinationPath: "s3://athanor-backups/<app>/"
    endpointURL: "http://rustfs.rustfs.svc.cluster.local:9000"
    s3Credentials:
      accessKeyId: {name: <app>-backup-secret, key: S3_ACCESS_KEY}
      secretAccessKey: {name: <app>-backup-secret, key: S3_SECRET_KEY}
```

Floor (atuin precedent, `apps/atuin/base/storage/cluster-postgresql.yaml`):
`2Gi`, `retentionPolicy: "30d"`, destination + endpoint + credentials —
compression/wal tuning optional. A Cluster without `barmanObjectStore`
does not merge. (T4 adds exactly this shape to atuin where missing.)

### 5.6 Longhorn-S3 schedule standard

Automated volume protection follows
`docs/conventions/longhorn-recurring-jobs.md` (jobs live in
`longhorn-system`, per-app groups, never `default` group, never
class-wide selectors on shared classes):

- Daily local snapshot `0 3 * * *`, retain 7; weekly S3 backup
  `0 4 * * 0`, retain 4; `concurrency: 1`.
- Cross-plane stagger (single-node I/O): Barman base backups 10:00,
  Velero file backups 14:30, TTL 30d. A pre-existing `02:00` schedule migrates
  to the stagger at execution time after live verification — never silently.
  (Every CNPG `ScheduledBackup` today already runs at 10:00 UTC: miniflux
  `apps/miniflux/base/storage/backup-pg.yaml`.)
- Longhorn S3 stays the on-demand + weekly-complement lane (§5.3); the
  offsite SSOT is the Velero BSL.

### 5.7 Class decision tree

```
Q0 stateless? ──yes──▶ NO PVC, NO backup. STOP.
│
no (persistent state)
│
Q1 CNPG Postgres? ──yes──▶ longhorn-strict-local (storage + walStorage, ADR-145) + Barman + velero.io/exclude-from-backup label. STOP.
│
no
│
Q2 shared mount (writer + RO readers)? ──yes──▶ longhorn-rwx-shared (subPath for RO readers only; writers mount the whole volume — EXDEV)
│
no
│
Reconstructible (cache/queue/re-downloadable)? ──yes──▶ longhorn-media-xfs (or longhorn-distributed) + snapshots only, never S3
│
no (canonical / irreplaceable)
│
Media library shape? ──yes──▶ longhorn-media-retain
│
no
└──▶ longhorn-strict-local (single-node sqlite / stateful canonical)
     NEVER local-path-delete for primary data. NEVER bare names.
```

Sizes via §5.1; backup vehicle paired per §5.3.

### 5.8 Converged rule: one stateful class (`longhorn-strict-local`)

ADR-145 retires `longhorn-postgres`. Every CNPG `storage` and `walStorage`
stanza declares `longhorn-strict-local`, and CNPG-generated PVCs carry
`velero.io/exclude-from-backup: "true"` through `inheritedMetadata.labels`.
The old `strict-local` → `longhorn-postgres` governance migration is
withdrawn; no new CNPG volume is provisioned on the deleted class.
Distinctions live in PVC names, namespaces and backup ownership, not in
duplicated class parameters.

**Cutover completed (2026-11-24):** Miniflux's 5Gi data + 3Gi WAL PVCs were
recreated on `longhorn-strict-local` after a verified Barman restore; the old
`longhorn-postgres` PVCs were deleted only after that proof. PVC
`storageClassName` is immutable — there is no in-place class change. New WALs
archive under `s3://athanor-backups/miniflux/converged/` while the recovery
source remains the original `Backup` object. Deleting a StorageClass object
before its consumers are reprovisioned would still leave future PVCs Pending
(ADR-145).

Cutover path, once a verified Barman backup exists:

1. Verify latest restorable Barman backup for the app (§3 pre-window
   proof: backup verified, PV Retain confirmed, rollback names the PV).
2. Provision the replacement Cluster (or replacement storage stanza)
   on `longhorn-strict-local` in a staging namespace/overlay — already the
   declared repo shape after ADR-145.
3. Recover via Barman: full PITR restore from `s3://athanor-backups/<app>/`
   into the new volumes (CNPG recovery stanza), verify data through the
   consumer path.
4. Cut over the workload, observe, then delete the old PVC/PV objects only
   after confirming nothing binds them (stray-`Released`-PV hygiene per
   `storage-pvc-lifecycle.md` post-change).
5. Never template a fresh empty PVC over live data (`existingClaim`-first,
   ADR-098 D3); never assume rollback rebinds (ADR-098 D5).

## 6. Velero target (documented, not manifested here)

No live Velero `Backup`/`Schedule` manifests are authored by this guide —
the plane itself is pre-merge work tracked elsewhere
(`odd/tasks/velero-backup-track.md`, ADR-082 T2 fix list). Documented
target so file-backup authors aim at the same place:

- BSL: RustFS via canonical in-cluster endpoint
  `http://rustfs.rustfs.svc.cluster.local:9000`, bucket `athanor-backups`
  per ADR-047 taxonomy (`s3://athanor-backups/velero/` — single shared
  prefix; per-app `<app>/velero/` is the target shape once a 2nd pilot
  forces per-app BSLs).
- Mover: Kopia (`uploaderType: kopia`), node-agent on with real resources.
- What goes in: Kubernetes objects + owned file PVCs. What stays out:
  CNPG data (Barman owns it, §5.3 exclusion).
- Reference (as-built, reconciled by this branch):
  `infrastructure/controllers/extended/storage/velero/base/helm-release.yaml`
  (chart `velero 7.1.0`: Kopia mover, canonical RustFS BSL with single
  `velero/` prefix, node-agent on with resources, ESO `velero-backup`
  creds; no vendored values file) now reconciled via `./velero/production`
  in `infrastructure/controllers/extended/storage/kustomization.yaml`.
  Still pending post-merge: live BSL/backup proof (velero-track T4 owns it),
  not a repair of the ADR-082 Context defects.

## 7. ntfy state: NONE

There is deliberately no backup alerting in ntfy today. The alerts
pipeline (`docs/guides/alerts-pipeline.md`, ADR-071) routes cluster
alerts to ntfy, but no backup-completion/failure signal feeds it — backup
verification is manual per §3 pre-window proof and the per-app RecurringJob
checklist (`docs/conventions/longhorn-recurring-jobs.md` verification
section). Wiring backup outcomes into ntfy is future work, explicitly not
claimed here. An untested backup is a wish (ADR-079 §4); an un-alerted one
is a drill-cadence problem, not a monitoring gap to paper over.
