# Velero daily schedule reliability — node restart race
Branch `fix/velero-schedule-reliability` off `forgejo/main`. Delivery: evidence-first fix lane, work-unit commits.
Status: Active. Date: 2026-11-24
Lane: live (post-merge reliability defect; read-only live probes, GitOps-owned fix)

## Specs

- **S1** — Owner directive: "abri el lane para esos 2 warnings tambien, ejecutá" — warning 1 is `22 Failed vs 10 Completed Backup CRs (daily schedule reliability)` from `tests/scripts/test-velero-kopia-plane.sh`. Acceptance: `--strict` no longer reports this WARN, backed by consecutive Completed scheduled Backups.
- **S2** — Measured failure signature: `error checking if backup already exists in object storage ... Head ... dial tcp: lookup rustfs.rustfs.svc.cluster.local on 10.43.0.10:53 ... connection refused` (2026-11-23/24 daily backups). Node-level kubelet restart was independently proven in `odd/tasks/rustfs-node-restart.md`: kubelet start `11:32:09Z`, 63 containers terminated `11:32:11Z`.
- **S3** — A backup without restore is theater (`odd/tasks/velero-backup-track.md:108`); a fix must not suppress the warning by deleting Failed CRs or moving the check.

## Tasks

- **T1 (S1-S2) Reproduce and isolate the failure window** — route: read-only live probe; status: pending; commit: pending.
- **T2 (S1-S3) Decide and implement the fix** — route: GitOps + host-gated change; status: pending; commit: pending.
- **T3 (S1-S3) Prove consecutive scheduled Backups** — route: read-only live verification; status: pending; commit: pending.
- **T4 (S1-S3) Encode the regression in the harness if the WARN can be made deterministic** — route: inline; status: pending; commit: pending.

## Log

- L1 2026-11-24, verbatim owner request: "abri el lane para esos 2 warnings tambien, ejecutá"
- L1 evidence: `tests/scripts/test-velero-kopia-plane.sh` reported `WARN 22 Failed vs 10 Completed Backup CRs (daily schedule reliability)`; sample failureReason quoted in S2. Manual backups of `headplane` and `headscale-system` completed with Kopia PVBs, so the data path itself works.
