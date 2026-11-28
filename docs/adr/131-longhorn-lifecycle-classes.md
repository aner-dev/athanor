# ADR-131: Longhorn Lifecycle Classes Drive Backup Membership

- **Status:** Proposed
- **Date:** 2026-11-18
- **Deciders:** Aner
- **Technical Domain:** Storage / Longhorn — backup coverage and volume membership

## Context

The Longhorn protection plane was built per **app**: each workload that owns a
PVC ships a pair of `RecurringJob`s in its own group (`<app>-daily-snapshot`,
`<app>-weekly-backup`, `docs/conventions/longhorn-recurring-jobs.md`). Measured
read-only on the live cluster on 2026-11-18 (`kubectl get
volumes|recurringjobs|snapshots|backups -n longhorn-system`), that plane is
**scheduled but not protecting**:

- **46 `Volume`s** exist. **40 carry only
  `recurring-job-group.longhorn.io/default=enabled`** and belong to no group a
  job targets; **6 carry a per-app group** (`headscale` 1, `komga` 1,
  `qbittorrent` 1, `romm` 2, `chaptarr` 1).
- **38 `RecurringJob`s across 19 groups** (`authelia`, `chaptarr`, `forgejo`,
  `forgejo-runner`, `grafana`, `headplane`, `headscale`, `komga`, `lidarr`,
  `navidrome`, `openbao-transit`, `prowlarr`, `qbittorrent`, `qui`, `radarr`,
  `romm`, `slskd`, `victorialogs`, `victoriatraces`), all `snapshot 0 3 * * *
  retain 7` + `backup 0 4 * * 0 retain 4`, `concurrency: 1`. **Zero jobs
  target the `default` group.**
- **Fleet totals: 4 snapshots and 1 backup** across 46 volumes (snapshots on
  `pvc-55395abd` forgejo-data and `pvc-81e01195` qbittorrent-data; two
  not-ready snapshots on `pvc-1e033b0b` and `pvc-3848dcdf`; the single
  `Completed` incremental backup is `pvc-3848dcdf` headscale). The backup
  target `default` is `available: true`, so the missing protection is
  membership, not plumbing.
- **A `RecurringJob` whose group matches no volume does not fail.** It is
  listed, scheduled, and never red — the silent-failure shape this record
  exists to remove.
- **Git declares 20 group pairs; the cluster runs 19.** `linkding` still ships
  `apps/linkding/base/storage/recurring-jobs.yaml` with no deployed volume:
  per-app naming tracks application history, not data criticality, so the
  taxonomy drifts every time an app is added, renamed or removed.
- **23 of the 46 volumes are detached with `robustness: unknown`, and 22 of
  those are `Released` with no claim**: superseded StatefulSet/CNPG revisions
  and old-namespace leftovers (provisioned **345 GiB**, actual **6.41 GiB**).
  The 23rd is `media/qbittorrent`'s config volume (`pvc-b1687e73`), still
  `Bound` and merely unattached — detached is not the same as orphan. All of
  them inherit `default` like everything else, so any `default`-group job would
  snapshot them too.

Two invariants already decided are load-bearing here and are **not**
re-argued: ADR-129 names a fourth lifecycle class, `irreplaceable` (save-states,
BIOS/firmware, stateful app DBs are not re-acquirable), and ADR-047 holds the
bucket taxonomy. ADR-104 fixes the ownership arbiter (Barman is the only
Postgres plane) and ADR-108 the lanes (Longhorn scheduler owns scheduled
retention). What no record decides is **how a volume is chosen for
protection**, and today the answer is "whichever app happened to ship a group."

## Decision

**Longhorn membership is chosen by lifecycle class, not by app, and every
volume gets exactly one class.**

### 1. Three classes, three retention profiles

| Class | Membership test | Daily local snapshot | Weekly S3 backup | Group name |
|---|---|---|---|---|
| `irreplaceable` | Losing the volume means reconstructing state that is neither in Git nor re-derivable automatically | `0 3 * * *`, retain 7 | `0 4 * * 0`, retain 4 | `irreplaceable` (and `irreplaceable-local` for volumes whose offsite copy belongs to an app-owned plane — §2) |
| `renewable` | State is re-fetched or re-created by the app itself (index, cache, client DB, re-acquirable corpus) | `0 3 * * *`, retain 7 | **none** — S3 offsite is not spent on re-acquirable bytes (`docs/guides/storage-management.md` §5.7) | `renewable` |
| `queue-or-ephemeral` | No owner: detached volume with no bound claim, or a scratch/queue volume whose content is disposable | none | none | none |

Class names come from ADR-129 (`irreplaceable` is that record's fourth class,
adopted here fleet-wide, not redefined). `renewable` is the
re-downloadable/reconstructible class of ADR-047 taxonomy item 3.

### 2. Retention is a property of the class, not of the app

The daily-snapshot and weekly-backup norms of
`docs/conventions/longhorn-recurring-jobs.md` are unchanged
(`0 3 * * *`/7, `0 4 * * 0`/4, `concurrency: 1`); what changes is **how many
jobs exist**: three class jobs replace N app pairs. Retention may only be
changed by amending the class table in this record.

**Carve-out — the owning plane keeps its lane (ADR-104 §3, ADR-082 "no byte
twice").** A volume whose data already has a durable offsite copy from an
app-owned plane is `irreplaceable` for the *local rollback* lane only, and
takes **no** class S3 `backup`:

- CNPG `storage` + `walStorage` volumes (`forgejo/forgejo-db-1`,
  `forgejo/forgejo-db-1-wal`): Barman is the sole Postgres PITR plane.
- `openbao/data-openbao-openbao-0`: the OpenBao raft snapshot CronJob already
  ships to `s3://athanor-backups/openbao/`
  (`infrastructure/controllers/core/security/openbao/base/storage/openbao-cronjob-scheduled-backup.yaml`).

Those volumes take a **local-only** class group, `irreplaceable-local`
(`0 3 * * *`, retain 7, no `backup` task), so the class `backup` job cannot
enroll them: `pvc-d7f129be`, `pvc-1e033b0b`, `pvc-c47a45be`.

### 3. One imperative label per volume, one volume at a time

Membership is the Longhorn-native group label on the live `Volume` CR:

```bash
kubectl label volumes.longhorn.io <volume> -n longhorn-system \
  recurring-job-group.longhorn.io/<class>=enabled
```

The PVC label/annotation stays **intent only** — measured 2026-11-13, a PVC
label or annotation does not enroll the volume
(`docs/conventions/longhorn-recurring-jobs.md` step 1). Never a mass relabel:
42 mutations across 20 apps without a per-volume mapping is how a cluster is
broken in an afternoon. Never class-wide `recurringJobSelector` on a shared
StorageClass (22 of the 23 attached volumes share `longhorn-strict-local`).

**Ordering is part of the decision.** A label is only useful if a job exists to
read it, and the class jobs do not exist yet: the class `RecurringJob`s are
authored and applied first, then labels are applied per volume, then a firing
is observed. A label applied before its job is exactly as inert as today's job
with no volume.

**No overlapping memberships.** A volume that already carries a working app
group (`headscale`, `komga`, `chaptarr`, `qbittorrent`, `romm`) is not given a
class label in the same breath: a volume in both an app group and a class group
takes two daily snapshots (two × retain 7) and, where both carry a `backup` job,
ships the same blocks to S3 twice. For those volumes the class is recorded in
the census and the label move is deferred to the slice that retires the app
pair, so the label swap and the app-pair retirement land in one authorized
step.

### 4. No `default` catch-all — reaffirmed, with the cost measured

Every volume in the cluster carries
`recurring-job-group.longhorn.io/default=enabled`, and no job targets it. That
inertness is the point: a `default`-group job would enroll **all 46 volumes**,
including the 22 `Released` orphans and 24 claim-bearing volumes of unrelated
classes, at one retention
for all — dozens of volume snapshots × retain 7 on NVMe, to protect the wrong
data. ADR-114's single-filesystem rationale does not argue for a
single-retention fleet, and the convention already forbids the group.

### 5. Orphans are DO-NOT-LABEL until a deletion decision exists

The 22 `Released` volumes with no claim stay in no class group: no snapshot, no
backup, no new label. They are **deletion candidates**, not protection
candidates — snapshotting superseded revisions of a live volume preserves the
wrong bytes and keeps billing 345 GiB of provisioned space. Their disposition
(reclaim after a named check, or keep with a reason) is a separate authorized
step per volume; this record only classifies them. `detached` alone is not the
test: a volume detached because its pod is stopped stays classed and enrolled
(`pvc-b1687e73`, `media/qbittorrent` config).

### 6. Class census — the assignment SSOT (46 volumes, 2026-11-18)

`Grp` is the non-default group a volume carries now. Provisioned/actual sizes
are `spec.size`/`status.actualSize`.

| Volume | ns / PVC | Class (StorageClass) | Grp | Size / actual | Lifecycle class | Lane |
|---|---|---|---|---|---|---|
| `pvc-9ea6f0a5` | authelia/authelia-authelia | strict-local | — | 1 GiB / 50 MiB | `irreplaceable` | snapshot + S3 |
| `pvc-55395abd` | forgejo/forgejo-data-pvc | strict-local | — | 50 GiB / 3.8 GiB | `irreplaceable` | snapshot + S3 |
| `pvc-d7f129be` | forgejo/forgejo-db-1 | strict-local | — | 60 GiB / 1.4 GiB | `irreplaceable` | snapshot only, group `irreplaceable-local` (Barman owns offsite) |
| `pvc-1e033b0b` | forgejo/forgejo-db-1-wal | strict-local | — | 20 GiB / 14.6 GiB | `irreplaceable` | snapshot only, group `irreplaceable-local` (Barman owns offsite) |
| `pvc-c47a45be` | openbao/data-openbao-openbao-0 | strict-local | — | 15 GiB / 312 MiB | `irreplaceable` | snapshot only, group `irreplaceable-local` (raft cron owns offsite) |
| `pvc-ab7cd17e` | openbao/openbao-transit-pvc | strict-local | — | 1 GiB / 49 MiB | `irreplaceable` | snapshot + S3 |
| `pvc-b4eb8c46` | grafana/grafana-grafana | strict-local | — | 5 GiB / 459 MiB | `irreplaceable` | snapshot + S3 |
| `pvc-2f365adb` | victorialogs/server-volume-…-0 | strict-local | — | 10 GiB / 228 MiB | `irreplaceable` | snapshot + S3 |
| `pvc-889fe6c0` | victoriatraces/server-volume-…-0 | strict-local | — | 10 GiB / 228 MiB | `irreplaceable` | snapshot + S3 |
| `pvc-3848dcdf` | headscale-system/data-headscale-sample-0 | strict-local | `headscale` | 5 GiB / 149 MiB | `irreplaceable` | snapshot + S3 (already enrolled) |
| `pvc-59217243` | media/komga | strict-local | `komga` | 2 GiB / 101 MiB | `irreplaceable` | snapshot + S3 (already enrolled) |
| `pvc-de3a3f2c` | media/chaptarr | strict-local | `chaptarr` | 2 GiB / 110 MiB | `irreplaceable` | snapshot + S3 (already enrolled) |
| `pvc-9ba68d4e` | forgejo-runner/forgejo-runner | strict-local | — | 1 GiB / 49 MiB | `renewable` | snapshot only |
| `pvc-b92b09f0` | headplane/headplane-headplane | strict-local | — | 1 GiB / 49 MiB | `renewable` | snapshot only |
| `pvc-aacad982` | media/lidarr | strict-local | — | 5 GiB / 180 MiB | `renewable` | snapshot only |
| `pvc-a383b13d` | media/navidrome | strict-local | — | 2 GiB / 102 MiB | `renewable` | snapshot only |
| `pvc-88fb90fd` | media/prowlarr | strict-local | — | 1 GiB / 75 MiB | `renewable` | snapshot only |
| `pvc-9d7360b9` | media/qui | strict-local | — | 1 GiB / 51 MiB | `renewable` | snapshot only |
| `pvc-e1cce082` | media/radarr | strict-local | — | 5 GiB / 175 MiB | `renewable` | snapshot only |
| `pvc-936fb2fc` | media/slskd | strict-local | — | 2 GiB / 98 MiB | `renewable` | snapshot only |
| `pvc-81e01195` | media/qbittorrent-data | media-retain | `qbittorrent` | 60 GiB / 86 MiB | `renewable` | snapshot only (already enrolled; app pair currently also S3 — see consequences) |
| `pvc-cbd295ff` | media/romm-data | strict-local | `romm` | 5 GiB / 147 MiB | `renewable` | snapshot only (already enrolled; app pair currently also S3) |
| `pvc-97b7c072` | media/romm-db-data | strict-local | `romm` | 2 GiB / 132 MiB | `renewable` | snapshot only (already enrolled; app pair currently also S3) |
| `pvc-1a56d095` | simplex/smp-config | strict-local | `irreplaceable` | 1 GiB / 44 KiB | `irreplaceable` | snapshot + S3 |
| `pvc-84e74e78` | simplex/smp-data | strict-local | `irreplaceable` | 5 GiB / 1.7 MiB | `irreplaceable` | snapshot + S3 |
| `pvc-cc225d36` | simplex/xftp-config | distributed | `irreplaceable` | 1 GiB / 40 KiB | `irreplaceable` | snapshot + S3 |
| `pvc-8ea1812a` | simplex/xftp-data | distributed | `renewable` | 5 GiB / 3.4 MiB | `renewable` | snapshot only |
| `pvc-f5347932` | openbao/data-openbao-openbao-0 (stale rev) | — | — | 15 GiB / 0 B | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-1160a701` | openbao/data-openbao-openbao-0 (stale rev) | — | — | 15 GiB / 308 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-63286395` | openbao/data-openbao-openbao-0 (stale rev) | — | — | 15 GiB / 356 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-3c7a41c6` | openbao/data-openbao-openbao-0 (stale rev) | — | — | 15 GiB / 408 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-fad78408` | forgejo/forgejo-db-1-wal (stale rev) | — | — | 10 GiB / 228 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-eb6df0ab` | forgejo/forgejo-db-1-wal (stale rev) | — | — | 10 GiB / 228 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-ff50d4d7` | forgejo/forgejo-db-1-wal (stale rev) | — | — | 10 GiB / 628 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-b2b43d07` | forgejo/forgejo-db-1 (stale rev) | — | — | 60 GiB / 1.19 GiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-057724b8` | forgejo/forgejo-db-1 (stale rev) | — | — | 60 GiB / 1.19 GiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-c32f1ccf` | forgejo/forgejo-db-1 (stale rev) | — | — | 60 GiB / 1.23 GiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-77151e5f` | forgejo-runner/forgejo-runner-data | — | — | 1 GiB / 49 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-357fac15` | headscale-system/headscale-system-headplane | — | — | 1 GiB / 49 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-9a949d30` | headscale-system/drill-scratch | — | — | 1 GiB / 49 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-18feedbe` | openbao/openbao-transit-pvc (stale rev) | — | — | 1 GiB / 49 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-c9a3bd15` | openbao/openbao-transit-pvc (stale rev) | — | — | 1 GiB / 49 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-0a1e48a9` | openbao/openbao-transit-pvc (stale rev) | — | — | 1 GiB / 49 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-05704426` | openbao/openbao-transit-pvc (stale rev) | — | — | 1 GiB / 49 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-4bc24aa3` | openbao/openbao-transit-pvc (stale rev) | — | — | 1 GiB / 49 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-25c86ffb` | openbao/openbao-transit-pvc (stale rev) | — | — | 1 GiB / 49 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-b1687e73` | media/qbittorrent (config; unattached) | strict-local | — | 5 GiB / 148 MiB | `renewable` | snapshot only |
| `pvc-b6600605` | qbittorrent/qbittorrent (old ns) | — | — | 5 GiB / 150 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-be004cc8` | qbittorrent/qbittorrent-data (old ns) | — | — | 60 GiB / 64 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |
| `pvc-5f5fb4df` | qbittorrent/qui (old ns) | — | — | 1 GiB / 50 MiB | `queue-or-ephemeral` | none — DO NOT LABEL |

Totals: 23 attached + 1 bound-but-unattached = 24 claim-bearing volumes (12
`irreplaceable`, 12 `renewable`) / 22 `Released` orphans
(`queue-or-ephemeral`); 616 GiB provisioned, 29.13 GiB actual.

### 6.1 Open conflict — RomM volumes vs ADR-129 (recorded 2026-11-19)

This census records `pvc-cbd295ff` (`media/romm-data`) and `pvc-97b7c072`
(`media/romm-db-data`) as `renewable`. ADR-129 §4 classifies save-states,
BIOS/firmware and stateful app DBs as `irreplaceable`, and RomM's PVC holds
covers plus operator-uploaded saves/states. Both statements cannot be doctrine
at the same time.

This ADR does **not** rewrite those rows: the census measures live labels, and
changing a class means changing the label, the `RecurringJob` group and the S3
membership in the cluster — a live mutation, not a docs edit. The conflict is
recorded with an owner and a resolution condition:

- Owner: the games leg (ADR-129), not this census.
- Resolution: re-measure both PVCs, land the class change and its backup lane
  as a live slice, and update the rows only after the read-back proves the new
  class.
- Until then: the `renewable` row describes today's label, not permission to
  restore a RomM save-state from empty.

### 7. Non-goals

- **The backup target and the bucket are not touched** (`defaultBackupStore`
  stays `s3://athanor-backups/longhorn`, `available: true`). Named here because
  ADR-129 sends the `irreplaceable` *save-state* lane to `athanor-vault`: that
  is an artifact-lane decision for a future writer, not a Longhorn
  `RecurringJob`, and it does not move this target.
- **No retention edit to an existing app job in this record.** The 19 app pairs
  keep their cron/retain until the class jobs exist and the retirement slice
  names each pair.
- **No label is applied by this record.** Each label is an authorized step on
  one volume, verified on the next firing.
- **No PVC/StorageClass change and no volume deletion.** Orphan reclamation is a
  separate authorized decision.

## Consequences

### Positive

- Coverage becomes measurable: "every claim-bearing volume carries a class
  label, and every class label has a job" is a queryable invariant, where today
  the fleet reads as 38 scheduled jobs whose groups match 6 of the 24
  claim-bearing volumes.
- Three jobs replace 40: retention has one home per class, and adding an app
  no longer adds two `RecurringJob`s.
- The orphan set stops being invisible: 345 GiB provisioned / 6.41 GiB actual
  is now a named deletion backlog instead of 22 volumes silently wearing the
  `default` stamp.

### Negative / Trade-offs

- **A class label is coarser than an app label.** A per-app retention nuance
  (e.g. keep CI runner scratch shorter) cannot be expressed without a fourth
  class, which costs a job; the escape hatch is a reason recorded next to the
  census row, not a new group.
- **Two live taxonomies until the app pairs retire.** For the 5 volumes already
  in an app group, the class is documentation only until the pair retires; the
  existing app `backup` jobs also spend S3 bytes on `renewable` volumes
  (`qbittorrent`, `romm`) that this record's class says should not — that
  divergence is the retirement slice's to close, and is recorded rather than
  quietly relabeled.
- **Label-first failure mode is real and ordered around:** label without job =
  inert; job without label = inert (today). Both look green.

### Verification gates

- `kubectl get volumes -n longhorn-system -o json` — every attached volume
  carries exactly one class label; counts 12 `irreplaceable` / 12 `renewable`;
  every `Released` orphan carries none but `default`.
- `kubectl get recurringjobs -n longhorn-system` — three class jobs at the
  crons above; zero jobs in `default`.
- Next firing observed per class (a `Snapshot` for `renewable`, a `Snapshot`
  plus one S3 object for the `irreplaceable` subset that takes the backup
  lane). A label is not evidence; the firing is.

## Related ADRs

- [ADR-129](129-arr-stack-games-leg.md) — names the `irreplaceable` lifecycle
  class; this record adopts the class name fleet-wide and does not redefine it.
- [ADR-128](128-personal-document-management.md) — the personal-document
  corpus (folder + toolkit CLI) is a member of `irreplaceable` when it gets a
  volume; this record supplies the class its volume will need.
- [ADR-121](121-audiobook-engine-choice.md) — the one-off irreplaceable case
  ADR-129 generalised; the audiobook library is one member of this class.
- [ADR-114](114-arr-stack-media-storage.md) — the single shared `/data`
  volume whose snapshots this class table keeps alive; no split is introduced.
- [ADR-108](108-snapshot-lanes-csi-vs-longhorn-scheduler.md) — Longhorn
  `RecurringJob` owns scheduled retention; this record decides membership and
  retention per class, not the lane.
- [ADR-079](079-headscale-storage-sqlite-over-postgres.md) — Retain plus
  recurring snapshots govern disaster recovery; a snapshot is not a tested
  restore.
- [ADR-047](047-rustfs-s3-buckets-naming-convention.md) — bucket taxonomy;
  `renewable` is the re-downloadable class and gets no offsite S3 spend.
- [ADR-104](104-cnpg-class-governance-backup-ownership.md) — the ownership
  arbiter: Barman is the only Postgres plane, so CNPG volumes take the local
  lane only.
