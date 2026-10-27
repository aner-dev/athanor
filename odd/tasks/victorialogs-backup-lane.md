# victorialogs-backup-lane — follow-up: S3 backup lane for VictoriaLogs

Seeded 2026-10-26 from `odd/tasks/victorialogs.md` L5 (T4 deferral). This is
a NEW feature doc, not part of the `feat/victorialogs` PR slice.

## Problem

`feat/victorialogs` ships with NO backup: the vmbackup mirror (S5) is
inapplicable to VictoriaLogs (upstream has no vmbackup path; official doc is
per-partition `/internal/partition/snapshot/create` + rsync; only third-party
`sbordeyne/vlbackup` exists). The VL PVC (`longhorn-strict-local`, Retain)
currently has no offsite copy.

## Candidate lanes (decide at execution)

- **A. Longhorn RecurringJob** (repo-idiomatic): backupTarget S3 already
  configured in `infrastructure/controllers/core/storage/longhorn` + `bak`
  VolumeSnapshotClass; README prescribes RecurringJob-via-PVC-annotations.
  No RecurringJob instance exists in-repo — first-of-kind design (groups,
  cron, retain, task snapshot+backup; `persistentVolume.extraLabels`
  selector on the chart-managed PVC). Verify Longhorn CRD semantics before
  writing.
- **B. Upstream rsync doc**: snapshot per-day partitions via the VL HTTP API
  + rsync to an S3-capable target. Needs an rsync-capable sidecar/target;
  rclone is NOT in repo idioms (new tool = scope-proposal).

## Constraints (carry over)

- Secrets: payload via `secrets/contract.yaml` §11 if the lane needs new
  K1 (never manifest-only); `bao:audit` 0 errors before PR.
- Gates: same S6 set as victorialogs (kustomize, L1→L4 touched-only,
  base-integrity, no plaintext values); single-PR delivery, user-gated
  push/PR/merge.
- Do NOT re-litigate S1–S4 of victorialogs; this doc owns only the backup.

## Tasks

- B1 [ ] Pick lane A or B with verified docs/CRDs; record evidence here.
- B2 [ ] Implement (new paths only until merged); wire payload if needed.
- B3 [ ] Full gates + single PR via `tea` (user-gated).

## Log

- L1 (seed, 2026-10-26): deferred from T4 (`victorialogs.md` L5) — vmbackup
  mirror proven inapplicable; Longhorn has S3 backupTarget + `bak` class;
  no RecurringJob precedent in-repo.
