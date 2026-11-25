# Velero/Kopia maintenance job deployment name
Branch `fix/velero-kopia-maintenance` off `forgejo/main`. Delivery: config fix lane, work-unit commits.
Status: Closed. Date: 2026-11-24
Lane: live (post-merge repository maintenance defect; GitOps-owned fix)

## Specs

- **S1** — Owner directive: "abri el lane para esos 2 warnings tambien, ejecutá" — warning 2 is `2 repositories report maintenance job build error` from `tests/scripts/test-velero-kopia-plane.sh`. Acceptance: both `BackupRepository` objects have empty `status.message`, `--strict` no longer reports the WARN.
- **S2** — Measured message on `headplane-default-kopia-knk6d` and `headscale-system-default-kopia-vfngs`: `error to build maintenance job: Deployment.apps "velero" not found`. The HelmRelease release is `velero-velero` (`infrastructure/controllers/extended/storage/velero/base/helm-release.yaml`), so Velero is looking for the wrong deployment name.
- **S3** — Repository `status.phase` is `Ready`; this is a maintenance/GC defect, not a backup-path outage. Do not claim backups are broken because of it.

## Tasks

- **T1 (S1-S2) Identify the exact Velero setting that supplies the maintenance deployment name** — route: repo + chart values evidence; status: done; commit: f4c83ad82. Velero 1.14 `pkg/repository/manager.go` wraps `buildMaintenanceJob` with `error to build maintenance job`; upstream issue "Maintenance jobs cannot be deployed because of the hard-coded ..." confirms the hardcoded deployment name `velero`. Helm chart 7.1.0 `_helpers.tpl` makes the fullname from `fullnameOverride` first, otherwise from the Flux release name `velero-velero`; `helm template velero-velero /tmp/velero --set fullnameOverride=velero` renders Deployment/Service named `velero`.
- **T2 (S1-S2) Set the correct name in the HelmRelease and add a regression assertion to the harness** — route: inline; status: done; commit: f4c83ad82. `fullnameOverride: velero` added to the HelmRelease values; harness now reads `deployment/velero`; guide references updated.
- **T3 (S1-S3) Prove both repository messages clear after reconcile** — route: read-only live verification; status: done; commit: 7fdeed5e. After suspending `layer-03-controllers-extended` and patching the live HelmRelease with `spec.values.fullnameOverride=velero`, Deployment/velero became 1/1; `kubectl get backuprepositories.velero.io -A -o custom-columns=...MSG:.status.message` showed `<none>` for both repositories and two `*-maintain-job-*` Jobs completed 1/1. The harness now reports `SUMMARY fail=0 warn=1` (only the schedule-reliability warning remains).

## Log

- L1 2026-11-24, verbatim owner request: "abri el lane para esos 2 warnings tambien, ejecutá"
- L1 evidence: `kubectl get backuprepositories.velero.io -A` showed two `Ready` repositories, both with `status.message` `error to build maintenance job: Deployment.apps "velero" not found`; live deployment is `velero-velero` in namespace `velero`.
