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
| T1 | Repo enumeration of every PVC-owning workload (file:line per row, no live reads) | S2, S3 | none |
| T2 | Live observation pass under the single-writer rule; record provenance per row (live vs cached) | S2, S5 | item 3 if it reads shared cluster state concurrently with another writer — run it when no other writer holds the cluster |
| T3 | Emit the census table (`workload × namespace × PVC × size × declared lane × effective lane × verdict × gap`) into this document | S2, S3, S4 | none |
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
