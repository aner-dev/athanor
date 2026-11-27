---
name: storage
description: >
  Trigger: storage class choice, PVC sizing, CNPG vs sqlite decision,
  backup lane (Barman/Velero/Longhorn), VolumeSnapshotClass selection,
  Longhorn RecurringJob authoring, CNPG storage convergence (ADR-145), minimal-DB
  backup floor, PVC lifecycle gates. Split-HOW owner for storage authoring;
  WHAT lives in docs/guides/storage-management.md (never duplicated here).
  Referenced from workload-decision-review triage Q0-Q2.
license: Apache-2.0
---

# Storage

Scope: homelab repo only. HOW-only skill: this file authors manifests;
WHAT (rules, matrices, decision tree) lives in
`docs/guides/storage-management.md` and is referenced, never restated.
No secret MATERIAL anywhere (contract FORMA only: secret names + key names,
never values). No push/PR/merge without an explicit order.

## Authority order

ADRs → `docs/guides/storage-management.md` → conventions → this skill.
Class names only from
`infrastructure/crds/system/storage-classes/storage-classes.yaml`
(never bare names, never invented). Guide section links below are
normative; this skill only shows how to write the YAML.

## Recoverability classification (before choosing any lane)

The criterion the whole backup layer turns on. Full rationale and sources:
`docs/research/storage-recoverability-taxonomy.md`.

| Category | Test | Permitted mechanism |
| --- | --- | --- |
| **canonical** (a.k.a. system of record) | the only copy; loss = irreplaceable manual redo | `app-native-export` / `database-pitr` / `file-offsite` |
| **reconstructible** | a *derived* process or a *projection of declarative state* regenerates it | `volume-snapshot` at most, often `none` with the procedure written |
| **cache / ephemeral** | correct when empty | `none` |
| **substrate** | it is the store the backups are written into | `redundancy` only — never a backup target |
| **orphan** | no owning workload, no manifest | neither protected nor deletable by policy: escalate |

Four questions, in this order: **what is in it (measured) → is there another source
(set? automatic, or a projection of Git/SOPS?) → what does recovery cost in minutes
of human work → which mechanism does that category permit given the volume's class**
(`local-path` has no VolumeSnapshot; a Block volume has no filesystem to copy).

Two failure modes this catches: a **small canonical** volume dismissed as
negligible (a 264 KB watchlist), and a **large non-canonical** one protected as if
it were precious (a 60 GiB re-downloadable library). Neither is decided by size.

## HOW pieces (one per guide gap; guide owns the rule)

0. **`subPath` is for readers, not for writers** (guide Q2e, measured 2026-11-15):
   a `subPath` mount is a separate filesystem view, so `link(2)` across it
   returns `EXDEV` — an import that should hardlink silently becomes a 2x copy
   and the seeded/queued source is orphaned, with no error surfaced anywhere.
   A writing importer (download client, library manager) mounts the **whole**
   volume; a RO consumer may take a subpath (a player mounting `media/music`),
   and backup scoping uses subpaths too. Verification: inside the pod, hardlink
   across the two paths and compare `stat -c '%d %i'` — same device, same inode.

1. **Sizing** (guide §5.1): start from the closest precedent
   (atuin `2Gi` minimal / linkding `5Gi+3Gi` WAL / forgejo `60Gi+20Gi` WAL /
   headscale `5Gi` sqlite), adjust for measured data + retention window,
   record the precedent name in the verdict. Expansion allowed
   (`allowVolumeExpansion: true` on all Longhorn classes); shrinking is not.
2. **CNPG-vs-sqlite matrix HOW** (guide §5.2): CNPG → full `Cluster`
   baseline per `assets/cnpg-backup-stanza.yaml` (storage + walStorage on
   `longhorn-strict-local` + backup stanza; CNPG-generated PVCs carry
   `velero.io/exclude-from-backup: "true"` via `inheritedMetadata.labels`
   (ADR-145). Sqlite → single PVC on `longhorn-strict-local` + WAL-safe
   `.backup` copies, never live `tar`.
   Cache/queue → `longhorn-media-xfs` / `longhorn-distributed`, snapshots
   only. Ephemeral → `local-path-delete` (default) or `local-path-retain`.
3. **Ownership arbiter SPLIT + 5-lane WHEN** (guide §5.3): Velero owns
   transient CSI snapshots only (data-movement path); Longhorn owns
   persistent/ops VSS; Barman is the ONLY Postgres plane; Velero+Kopia owns
   file offsite. Apply the WHEN table: Barman continuous+scheduled →
   `s3://athanor-backups/<app>/`; Velero file offsite 11:00 norm TTL 30d;
   Longhorn daily snapshot `0 3 * * *` retain 7; weekly S3 `0 4 * * 0`
   retain 4; pre-upgrade on demand. Never back up a byte twice (ADR-082).
4. **VSC selection** (guide §5.4): exactly two classes —
   `longhorn-snap` (local, pre-upgrade/rollback, Velero transient path) vs
   `longhorn-bak` (ships deltas to S3, deleting the VS prunes S3 blocks).
   Never `bak` for the Velero durable copy (Velero owns its transient
   snapshots). `longhorn-snapshot-vsc` does not exist — grep before
   authoring. Baseline: `assets/volumesnapshot.yaml`.
5. **CNPG class convergence HOW** (guide §5.8, ADR-145): target is
   `longhorn-strict-local` for every CNPG `storage` + `walStorage`; the
   `strict-local` → `longhorn-postgres` migration is withdrawn. PVCs are
   immutable — no in-place class change. The only live drift is Miniflux
   PVCs still on the deleted class until a verified backup/restore cutover.
   Verify latest restorable Barman backup (§3 pre-window proof) → provision
   replacement on `longhorn-strict-local` in a staging namespace/overlay →
   Barman PITR recovery stanza into the new volumes → verify via consumer
   path → cut over → delete old PVC/PV only after nothing binds them.
   `existingClaim`-first (ADR-098 D3); never assume rollback rebinds (D5).
6. **Minimal-DB backup floor** (guide §5.5): every CNPG Cluster ships the
   `assets/cnpg-backup-stanza.yaml` stanza (`retentionPolicy: "30d"`,
   destination + endpoint + credentials; compression/WAL tuning optional).
   A Cluster without `barmanObjectStore` does not merge.
   `ScheduledBackup` baseline: `assets/scheduledbackup.yaml`
   (10:00 stagger norm; pre-existing `02:00` migrates at execution time
   after live verification, never silently).
7. **Lifecycle-gate ownership** (guide §3, ADR-098): any change touching a
   helm-managed PVC runs `docs/conventions/storage-pvc-lifecycle.md`
   pre-change gates (resource-set diff, `keep` audit, ownership map,
   pre-window proof), watches the first reconcile, confirms the live
   binding. No `keep`, no data guarantee. Paste the evidence into the PR.
8. **Class decision tree HOW** (guide §5.7): walk the tree top-down
   (Q0 stateless → Q1 CNPG → Q2 shared → reconstructible → media →
   `longhorn-strict-local` fallback), then author with the asset matching
   the leaf. Sizes via piece 1; backup vehicle paired via piece 3, decided
   together — never emit storage without a backup verdict.
9. **Restore-drill HOW** (measured 2026-11-23): before running a restore
   drill, read the Longhorn Node CR (`storageAvailable`, `storageReserved`,
   `storageScheduled`) and the two floor settings; `insufficient storage`
   is usually the scheduled window, not free disk. Prove any orphan `Released`
   PV has no live claim before deleting it, and never touch Bound PVCs or
   protected snapshots. For `longhorn-strict-local` (`WaitForFirstConsumer`),
   create the reader pod before waiting for PVC Bound. Ownership checks must
   require gid 568 and accept uid 0 or 568, logging uid 0 as advisory.
   Evidence mold: `docs/research/postmortem-2026-11-23-romm-restore-drill.md`.

## Assets (baselines, repo defaults filled; secret names are refs only)

| Asset | Use |
|---|---|
| `assets/cnpg-backup-stanza.yaml` | Minimal CNPG Cluster: `longhorn-strict-local` storage+WAL, Velero opt-out label, Barman floor stanza |
| `assets/scheduledbackup.yaml` | `ScheduledBackup` daily base backup (10:00 stagger norm) |
| `assets/volumesnapshot.yaml` | On-demand `VolumeSnapshot` on `longhorn-snap` + VSC selection note |
| `assets/recurringjob.yaml` | Daily snapshot + weekly S3 `RecurringJob` pair (per-app group, `longhorn-system`) |
| `assets/velero-schedule.yaml` | **TARGET-STATE** — Velero Schedule mold; live manifests land in T4b, do not apply from skill |
| `assets/velero-bsl.yaml` | **TARGET-STATE** — Velero BSL mold (RustFS, Kopia); live manifests land in T4b, do not apply from skill |

Conventions: per-app RecurringJob group (never `default`), jobs in
`longhorn-system` via a pin-free overlay (guide §5.6 +
`docs/conventions/longhorn-recurring-jobs.md`); Longhorn S3 needs no
per-job wiring (cluster `defaultBackupStore`); Velero excludes CNPG data
(CNPG PVCs carry `velero.io/exclude-from-backup: "true"` via
`inheritedMetadata.labels`, ADR-145; there is no `volumePolicies` rule).

## References (norms, never duplicated)

- WHAT: `docs/guides/storage-management.md` (§5.1–§5.8)
- Procedure: `docs/conventions/storage-pvc-lifecycle.md`
- Schedules: `docs/conventions/longhorn-recurring-jobs.md`
- Snippet convention: `docs/conventions/skill-snippet-assets.md`
- Live precedents: `apps/linkding/base/storage/` (backup stanza,
  ScheduledBackup), `apps/atuin/base/storage/cluster-postgresql.yaml`
  (floor), `apps/headscale/storage/` (RecurringJob overlay mold)
