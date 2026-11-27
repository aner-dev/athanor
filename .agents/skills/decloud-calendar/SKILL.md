---
name: decloud-calendar
description: >
  Trigger: radicale, baikal, caldav, carddav, calendar self-host, davx5 sync.
  Owns the calendar-state WHAT: single-writer choice, auth posture, sync contract.
license: Apache-2.0
---

# Decloud Calendar

WHAT: Recreate single-writer (`deployment-strategy-review:22-30`),
storage triage Q0–Q2 (`workload-decision-review:96-111`), internal-only
WebDAV, sync DAVx5/Thunderbird/iOS.

HOW molds: PVC+backup `apps/linkding/base/storage/{pvc,volume-snapshot,backup-s3}.yaml`,
recurring-jobs `apps/linkding/base/storage/recurring-jobs.yaml:1-22`
(PROVISIONAL: label no propaga al Volume), clase SSOT
`infrastructure/crds/system/storage-classes/storage-classes.yaml`,
ESO via contract broker (el manifiesto de ddns-updater que esta linea citaba ya no existe en este repo, 2026-11-26)
`secret-contract-proposal:20-33` (nunca SOPS en `apps/`).

Live: `apps/radicale/` en este lane. Sin `/metrics` → NO scrape declarado.
