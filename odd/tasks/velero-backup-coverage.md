# Velero backup coverage census

Measure every cluster workload against the backup lane standard: which lane owns
its bytes, which lane actually touches them, and what the difference is. The
standard is binding (R1-R9 in `docs/conventions/backup-lanes.md`); this track is
the census that turns "missing a Velero strategy" into a measured gap list with
owners. Proposed lane: `feat/velero-backup-coverage` (remediation adds schedules,
so it is not docs-only).

Not in scope: the Longhorn snapshot lane census (that is
`odd/tasks/backup-plane-coverage.md`, D3 there) and any change to the 4-bucket
taxonomy (ADR-047) or the Barman lane (ADR-052).

## Specs

- **S1** — owner request (verbatim): *"una vez creada esa extensión significativa
  en la documentation generar un OD de testing y verifying de todos los
  workloads del clúster que están missing una velero strategy"*. Standard first,
  census second — the standard now exists.
- **S2** — the census judges **declaration against reality**, never intent
  against intent (rule R1 + gate 2 in `backup-lanes.md`).
- **S3** — every gap carries a verdict from the closed set
  `stateless | barman | kopia-velero | snapshot-only | reconstructible`, plus the
  lane that actually holds the bytes today (R1). No "unknown" without an owner.
- **S4** — no byte in two lanes (R2). A workload covered by Barman whose PVC also
  reaches the Kopia mover is a gap of the same severity as an uncovered one.
- **S5** — coverage claims require a `PodVolumeBackup` with a `snapshotID` or a
  documented restore, never a `Schedule` that names the namespace (R5).

## Method

Deterministic, repo-first, live-second. Never run the live half from a second
worktree while another writer holds the cluster.

1. **Enumerate** from the repo SSOT: every `apps/*/base` + `infrastructure/**`
   namespace that owns a PVC (grep `PersistentVolumeClaim`, `existingClaim`,
   `persistence:` in chart values, and CNPG `Cluster` CRs).
2. **Declare**: read the workload's decision verdict / `deployment-intent.md`
   and record the R1 class. If none exists, the row is a gap *by definition*
   (that is the census's main output for older workloads).
3. **Observe**: `kubectl get pvc -A` with the `velero.io/exclude-from-backup`
   column, `kubectl get schedule -n velero -o json` for included namespaces,
   `kubectl get podvolumebackup -n velero` for real PVBs with `snapshotID`, and
   `kubectl get cluster -A` + `ScheduledBackup` for the Barman lane.
4. **Diff**: declared vs effective → table. Then classify each gap:
   *missing lane* (canonical data, no lane), *wrong lane* (two lanes, R2),
   *stale declaration* (verdict says a lane that no longer exists), *provisional
   decay* (verdict says "pending" for a lane that landed).

## Tasks

| ID | Task | Specs | Risk |
| --- | --- | --- | --- |
| T0 | Open the lane off `forgejo/main`, commit this document as commit #1 | S1 | none |
| T1 (done 2026-11-25) | Repo enumeration of every PVC-owning workload (file:line per row, no live reads) | S2, S3 | none |
| T2 (done 2026-11-25) | Live observation pass under the single-writer rule; record provenance per row (live vs cached) | S2, S5 | item 3 if it reads shared cluster state concurrently with another writer — run it when no other writer holds the cluster |
| T3 (done 2026-11-25) | Emit the census table (`workload × namespace × PVC × size × declared lane × effective lane × verdict × gap`) into this document | S2, S3, S4 | none |
| T4 | Prioritise remediation by RPO/RTO class A→D, never by app order | S3 | none |
| T5 | Slice the remediation into reviewable PRs (V1 schedules for class A/B canonical data, V2 exclusion fixes, V3 stale-declaration cleanup) | S4 | item 3 where a change touches shared options/helpers; per-slice otherwise none |
| T6 | Close with a re-run of the census and the harness (`fail=0`), recording both exit codes | S5 | none |

Priorities are not negotiable by convenience: **class A (control plane /
identity) before class B (canonical app data) before class C (rebuildable, which
per ADR-047 gets no S3 lane at all)**.

## Pre-seeded findings (verified 2026-11-25, before the census runs)

1. **Velero coverage is one namespace.** The live `headscale-daily-file-offsite`
   Schedule includes `headscale-system` only (pilot scope). Every other namespace
   with canonical file data is uncovered by the offsite lane.
2. **The plane is healthy but was silently failing.** Harness `fail=0`; the 22
   Failed scheduled Backups trace to the node reboot window (fixed by moving the
   cron to `30 14 * * *`) and to the maintenance Deployment name (fixed by
   `fullnameOverride: velero`). No alert exists for "zero successful backups in
   24h" — R7 has no implementation yet.
3. **"Offsite" shares the failure domain.** RustFS is `replicaCount: 1` on a
   `local-path-retain` PVC on the same NVMe as Longhorn. ADR-047 states
   `athanor-backups` is mirrored offsite; no manifest implements it.
4. **The previous coverage document is stale in its Velero half.** It records
   "the offsite plane is not deployed, on purpose" — true on 2026-10-31, false
   today. Its Longhorn-lane findings (D1/D3/D4) are still the reference for that
   lane and are not repeated here.

## Log

**L1 — owner request (verbatim).** "una vez creada esa extensión significativa en
la documentation generar un OD de testing y verifying de todos los workloads del
clúster que están missing una velero strategy y obviamente crear la agentic skill
de velero y el standard en docs conventions y ADRs documentation files de cómo
approcheamos velero en el clúster."

**L2 — the standard that this census measures against** landed in the same track:
`docs/conventions/backup-lanes.md` (R1-R9), ADR-082 moved to `Accepted`,
`.agents/skills/velero-backup/` added, and the `workload-decision-review` Velero
verdict de-provisionalized. Without those, a census has no fixed ruler and the
gap list would be an opinion.

**L3 — what the census must not become.** It is not a second `storage-management.md`:
it produces a dated, reproducible measurement and a prioritised backlog, and it
links the standard instead of restating it. It is also not a gate on app PRs — the
deployment gate is the R1 declaration, checked in review.

**L4 — open owner decisions carried forward.** (a) The external offsite
destination for `athanor-backups` (the fix for pre-seeded finding 3) belongs to a
storage lane, not here. (b) Whether class A identity state (OpenBao, Headscale
keys) is allowed to keep its only copy inside a single-node object store is a
risk-acceptance decision the owner has not stated yet.

## Census result — measured live, 2026-11-25

Read-only (`kubectl get pvc/schedule/scheduledbackup/recurringjobs/cronjob/snapshots`,
no mutation). Totals: **46 PVCs**, **1 Velero `Schedule`** scoped to a single
namespace, **2 CNPG `ScheduledBackup`** objects, **50 Longhorn `RecurringJob`s**
across 26 groups, **20 PVCs carrying a `recurring-job-group.longhorn.io/*` label**
and **26 carrying none**.

### A. The offsite lane covers one workload, not the cluster

`headscale-daily-file-offsite` includes `headscale-system` only. Every other
namespace — including the two whose loss is unrecoverable — sits outside it.
Declared versus effective, the `kopia-velero` lane is 1 of the 46 PVCs.

### B. Five Longhorn groups run green and snapshot nothing (`false clean` in the backup plane)

A `RecurringJob` selects volumes by the PVC label
`recurring-job-group.longhorn.io/<group>=enabled`. Five app groups have a live job
and **no labelled PVC**, so the job fires, exits 0 and protects nothing:

| Group | Job | PVC | Evidence |
| --- | --- | --- | --- |
| `authelia` | `authelia-daily-snapshot` + `-weekly-backup` | `authelia/authelia-authelia` 1Gi | PVC labels carry only Helm/app keys, no group; `lastScheduleTime=2026-11-25T06:00:00Z`; **zero `Snapshot` objects** matching authelia |
| `victorialogs` | `victorialogs-daily-snapshot` + `-weekly-backup` | `victorialogs/server-volume-…-0` 10Gi | labels: `app`, `app.kubernetes.io/*` only |
| `victoriatraces` | `victoriatraces-*` | `victoriatraces/server-volume-victoriatraces-0` 10Gi | same shape |
| `forgejo-runner` | `forgejo-runner-*` | `forgejo-runner/forgejo-runner` 1Gi | labels: Helm/app keys only |
| `headscale` | `headscale-daily-snapshot` + `-weekly-backup` | `headscale-system/data-headscale-sample-0` 5Gi | no group label (this one is covered by the Velero pilot instead) |

This is the same failure the TIL calls `false clean`
(`docs/til/2026-11-25-false-clean-search.md`): a green signal that never proved
coverage. The job's existence is indistinguishable from protection in every
dashboard that counts job failures.

### B2. Resolution of the five no-op groups (V3, 2026-11-25)

The five were never one problem. Classified with
`docs/research/storage-recoverability-taxonomy.md`, four of them do not need the job
at all and one needs a real lane:

| Group | Volume content (measured) | Category | Action |
| --- | --- | --- | --- |
| `forgejo-runner` | `/data` holds only `.cache` — **12 KB of CI cache** | reconstructible | **jobs deleted.** Snapshotting a cache daily was pure I/O and a false green |
| `victorialogs` | 10 GiB log history | reconstructible (history) | **jobs deleted**, accepted loss named here |
| `victoriatraces` | 10 GiB trace history | reconstructible (history) | **jobs deleted**, accepted loss named here |
| `headscale` | sqlite: nodes, keys, policy | **canonical** — but already inside the Velero pilot (`headscale-system`) | **jobs deleted**: one byte, one lane (R2). The group was a no-op today and would have been a *second* lane the moment it worked |
| `authelia` | identity DB (users, sessions) | **canonical** | **open**: needs a real lane — the vendor chart exposes no PVC annotations, so this is the first customer of ADR-152's cutover, or a chart-level annotation if a later version offers one |

Net effect: four daily snapshot Jobs and four weekly S3 Jobs stop pretending; the
only genuinely unprotected canonical volume left in the five is `authelia`, and it
now has a contract to migrate under instead of an improvisation.

### C. OpenBao DOES have a lane — and the census claimed it did not

**Corrected 2026-11-25 after the first version of this section was posted.**
`openbao/data-openbao-openbao-0` (15Gi, raft + KV + PKI) is protected by
`openbao-snapshot-backup`, a raft-native CronJob
(`infrastructure/controllers/core/security/openbao/base/storage/openbao-cronjob-scheduled-backup.yaml`,
wired into that directory's kustomization): `bao operator raft snapshot save`
to a share volume, then uploaded with the aws-cli sidecar. The manifest says why
it is not a Longhorn volume snapshot — a crash-consistent capture of live
raft/BoltDB risks mid-write — and the live object bears it out: CronJob age 96d,
schedule `0 10 * * *`, and the three most recent Jobs **Complete** (2d4h, 28h,
4h2m ago).

So the lane exists and works. What the census can still legitimately say:

- **It failed silently for weeks.** Two Jobs sit `Failed` at 16d, and the
  manifest's own comment records the original `ImagePullBackOff` that went
  unnoticed for 24 days. Nothing alerts on "snapshot CronJob has not succeeded in
  N days" — the exact risk R7 names for the Velero plane, present here.
- **Destination and retention are written nowhere but the manifest.** The
  contract (`backup-lanes.md`) maps no lane to OpenBao's snapshot; there is no
  recorded restore drill, and no entry says which bucket receives it or how long
  it is kept.
- **It is outside every census the repo performs.** The harness measures Velero;
  `check-schema-coverage` measures schemas; nothing measures "does the root of
  trust have a restorable copy".

**How the wrong claim was produced — recorded because it is the point.** The
census ran `kubectl get cronjob -A --no-headers | rg -i 'openbao|snapshot|backup'
| head -6`, and the six slots were consumed by Longhorn's own jobs
(audiobookshelf ×2, authelia ×2, bazarr ×2) before openbao's line printed. The
result read as "no openbao CronJob exists". A second truncation in the same
census — `head -25` on a 26-row PVC list — silently dropped
`victoriatraces`. Both are `false clean`
(`docs/til/2026-11-25-false-clean-search.md`), produced by the document whose
first finding is that pattern. **A census that does not print its coverage can
invent a gap as easily as it can miss one.**

### D. CNPG: the stanza is universal, the schedule is not

| Cluster | `barmanObjectStore` | `ScheduledBackup` |
| --- | --- | --- |
| `ente` | yes | yes (`ente-db-daily-backup`) |
| `miniflux` | yes | yes (`miniflux-db-daily-backup`) |
| `forgejo` | yes | yes — `forgejo-db-daily-backup` (V2, 2026-11-25) |
| `atuin` | yes | **none** (not deployed) |

WAL archiving without a base backup is a restore with an unbounded replay window;
`docs/conventions/kinds/cluster.md` §2 already treats the sibling
`ScheduledBackup` as part of the contract, so forgejo is a contract violation, not
merely a gap.

### E. The 26 ungrouped PVCs, classified

- **Unrecoverable if lost, no lane** → `authelia/authelia-authelia` (identity +
  its user DB), `radicale/radicale`
  (calendar/contacts), `vaultwarden/vaultwarden` (the credential vault),
  `forgejo/forgejo-db-1` + `-wal` (no `ScheduledBackup`, §D).
- **Verdicts decided 2026-11-25 (owner)**, after measuring each volume's contents:

  | Workload | Volume (measured) | Verdict | Why |
  | --- | --- | --- | --- |
  | `media/mylar3` | `/config` **264 KB** (`mylar/` 264K + `scripts/` 48K) | **`kopia-velero`** | Mylar's `/config` holds the **watchlist, indexers and per-series state** — curation that no rescan recreates. The comic bytes live on the shared `qbittorrent-data` volume, not here. 264 KB is the cheapest canonical byte-class in the cluster |
  | `ntfy/ntfy-data-pvc` | `cache.db` 675 KB + `user.db` 118 KB | **`reconstructible`** — and it was *already recorded as such* | `apps/observability/ntfy/base/README.md` (storage matrix) has said since before this census: *"Users, ACLs, tokens … reconstructible from SOPS except the out-of-band `phone` token, which is re-issued"*. The vehicle is **SOPS** (`ntfy-server-auth`, ADR-029/071-A — no ESO on that path), not the payload contract. `cache.db` is a 12h message cache by definition |
  | `media/transcribe-model-cache` | 3 GiB PVC, **zero consumers** | **deleted 2026-11-25** | A model cache with no owner and no manifest in Git. Removed live: PVC → PV (`Retain`) → Longhorn volume → replicas, all verified absent. Its own value was re-downloadable, so nothing was lost |

  The condition that keeps that verdict honest is narrower than a new rule: the
  identities are declared in `NTFY_AUTH_USERS`/`_TOKENS` and listed in
  `docs/conventions/ntfy-topics-and-auth.md`; **the one accepted loss is the `phone`
  token**, which is out-of-band by design and re-issued rather than restored. Any
  future token minted through the CLI and *not* added to that table would silently
  break this verdict — which is why the table, not the volume, is the artefact to
  protect.

  **How this row was nearly wrong twice.** The first draft of this census proposed
  `kopia-velero` for ntfy on size-blind instinct, then diagnosed the mechanism from
  `helm-release.yaml` alone and invented a payload-contract rule — while the app's
  own README had stated the correct verdict and its exception all along. The lesson
  is the same one the forgejo slice hit (`backup-s3.yaml` empty, stanza inline):
  **read the workload's own document before reasoning about its storage.**
- **Reconstructible, no lane required** → `flux-system/source-controller` (git),
  `geocode/nominatim` (40Gi, rebuilt from import), `routing/valhalla` (20Gi, OSM),
  `tiles/tiles` (15Gi, regenerated), `suggest/photon` (5Gi, index),
  `victoriametrics/*` (metrics history), `entry/…` — accepted loss per ADR-047.
- **Substrate, not a backup target** → `rustfs/rustfs-data` (100Gi) is the object
  store the lanes write *into*; backing it up with those lanes is circular.
- **Orphan** → `default/gitea-shared-storage` (10Gi, `local-path`): no owner
  namespace, pre-Forgejo remnant. Needs a decision (delete or adopt), not a lane.

### F. Remediation slices, ordered by what a loss costs

| Slice | Scope | Spec |
| --- | --- | --- |
| **V1** | OpenBao's existing raft-snapshot CronJob: record the lane in `backup-lanes.md` (destination + retention), add the "no successful snapshot in N days" alert, and run a documented restore drill. No new lane is needed — the gap is contract + proof, not mechanism | R1, R3, R5 |
| **V2** | Forgejo: add the missing `ScheduledBackup`; it is a contract violation today | R1, R4, §D |
| **V3** | **Four closed 2026-11-25** (§B2): `forgejo-runner`, `victorialogs`, `victoriatraces` (reconstructible → jobs deleted, loss named) and `headscale` (canonical but already covered by Velero → one lane, R2). **`authelia` remains**: canonical, chart exposes no PVC annotations, so it is the first ADR-152 cutover | R1, R2, R5 |
| **V4** | Identity/canonical set (`authelia`, `vaultwarden`, `radicale`): declare the lane and wire it | R1, R4 |
| **V5** | **Closed 2026-11-25.** Verdicts decided (§E) and `mylar3` wired: `media-canonical-daily` is the first *mixed-namespace* Schedule — `defaultVolumesToFsBackup: false` + `snapshotVolumes: false`, with `mylar3` opting in through `backup.velero.io/backup-volumes: config`. The model is recorded in `backup-lanes.md` §4 (two Schedule shapes); the library stays with Longhorn's `qbittorrent` group | R1, R2, R4 |

Each slice re-runs this census and the harness; the census is the measurement, the
harness is the plane's health.
