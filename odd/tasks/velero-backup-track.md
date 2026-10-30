# Velero + Kopia Backup Track (DRAFT — not authorized for execution)

## Status

In execution (promoted 2026-10-29 by storage-management T4b: live manifests, no live-proof — sandbox has no kubeconfig; backup+restore test stays human follow-up). Do NOT branch a worktree or edit manifests from this file until the
remaining Open Questions below are resolved.

## Objective

Make Velero the single offsite file-backup plane (Kopia data movement to
RustFS), with Barman owning Postgres PITR and Longhorn snapshots owning fast
local rollback. No byte backed up twice, no lane without a tested restore.

## Problem

- Velero BSL points at `http://s3.athanor.home`, which has no Blocky mapping
  (ADR-073) — backups likely failing now.
- Credentials are literal `<YOUR_KEY>` placeholders in git instead of ESO.
- `values-velero.yaml` (777 lines) vendors upstream values against ADR-065.
- `deployNodeAgent: false` (chart default, no override) means Kopia data
  movement never runs — Velero would store tarballs only.
- CSI plugin initContainer pins `velero-plugin-for-csi:v1.10.0`, a tag that
  does not exist (latest is v0.7.1), and the plugin has been merged into core
  since Velero 1.14 — the initContainer is obsolete twice over.
- AWS plugin `v1.10.0` compatibility against chart 7.1.0 is unverified.
- All three `apps/*/base/storage/backup-s3.yaml` are 0 bytes, two of them
  wired into kustomizations.
- RustFS bucket bootstrap creates pre-ADR-047 names while Clusters write to
  `s3://athanor-backups/<app>/`; with Barman 3.16+ buckets must pre-exist.

## Why

Backups are the last line of defense. Every finding above was harvested with
file:line evidence in the `feat/navidrome` session (see Engram mirror) — no
assumptions, no blind cluster reads.

## Scope

- `infrastructure/controllers/extended/storage/velero/` (helm-release,
  BSL endpoint + ESO creds, node-agent on, CSI initContainer removal,
  values-velero.yaml deletion)
- `infrastructure/controllers/extended/storage/rustfs/base/storage/job-bucket-bootstrap.yaml`
  (ADR-047 bucket names)
- `infrastructure/controllers/core/storage/longhorn/base/storage/snapshot-class.yaml`
  (Velero VSC label; Longhorn S3 target decommission decision)
- Per-app `backup-s3.yaml` dead files (delete or implement)
- Schedules, TTLs, namespace scope, CNPG exclusion mechanism

## Constraints

- Read-only exploration only until promoted. No manifest edits from draft.
- Live cluster facts come from the user shell (sandbox has no kubeconfig):
  deployed Velero/operator versions, BSL status, bucket existence, restore test.
- `forgejo` remote is canonical; no pushes without authorization.
- Conventional commits, no AI attribution.

## Tasks

- [ ] T1 Rationalize standards (endpoint canonical `rustfs.rustfs`, ESO cred
  paths per ADR-035, bootstrap bucket names per ADR-047). Acceptance: docs
  updated, no new manifests.
- [ ] T2 Fix Velero release (drop CSI initContainer, verify AWS plugin compat,
  `deployNodeAgent: true` with resources, BSL to canonical endpoint, creds via
  ESO, delete vendored values file). Acceptance: `helm template` renders,
  kubeconform clean, L1-L4 green.
- [ ] T3 Snapshot ownership standard (VSC `velero.io/csi-volumesnapshot-class`
  label exactly once per driver, ownership-by-creator rule, CNPG exclusion
  mechanism). Acceptance: documented in velero docs/skill.
- [ ] T4 First backup + restore test on a pilot namespace (linkding).
  Acceptance: backup Completed, restore to scratch proves readability.
- [ ] T5 (follow-up, separate track) Barman Cloud Plugin migration before
  operator 1.31 removes in-tree `barmanObjectStore`.
- [ ] T6 Migrate the 6 CNPG storage stanzas (3 Clusters x storage + walStorage)
  from `longhorn-strict-local` to `longhorn-postgres`. Everything else on
  strict-local STAYS (openbao, vmsingle, headscale sqlite, app file PVCs).
  PVC class is immutable: migrate via Barman recovery bootstrap per cluster
  (doubles as the restore test), verify Bound live before touching anything —
  per `scout-anomalies-fix.md:20`, bound ambiguity means SKIP with follow-up.

## Open Questions (need user answers before promotion)

1. CNPG exclusion: dedicated StorageClass per ADR-023, or namespace-scoped
   Velero schedules excluding db namespaces?
2. Schedule + TTL + namespace scope for the first BackupSchedule?
   DECIDED: single-node sleeps at night, so no 03:00 crons — Barman 10:00,
   Velero 11:00 (staggered to avoid NVMe I/O contention), TTL 30d, scope
   app namespaces with PVCs only. Existing 02:00 schedules migrate at
   execution time after live verify.
3. Decommission Longhorn S3 `backupTarget`, or keep as second offsite path?
   DECIDED: Velero BSL is the SSOT for workload data offsite. Longhorn
   `backupTarget` stays configured and functional but on-demand ONLY
   (pre-upgrade manual backups, SystemBackup for Longhorn self-DR) —
   zero recurring volume jobs there. Longhorn does local snapshots,
   Velero does cron, human does on-demand.
4. Atuin gets in-tree Barman now, or waits for the plugin migration (T5)?

## Route

Direct mode (no scouts): each task touches at most 2 areas. Delegation
mandate is intentionally absent — subagent models were unavailable when this
draft was written; add the mandate at promotion time if the executor wants
parallel scouts. Workers read this file before edits; evidence file:line only.

## Checks

Applicable per task: `kustomize build`, kubeconform, L1-L4 pre-reconcile gates.
L6 needs kubeconfig and never runs blind. Live-proof: one manual backup
landing in RustFS plus one restore test — backups without restore are theater.
