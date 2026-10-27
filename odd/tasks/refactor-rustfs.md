# refactor/rustfs — chart-source switch + OTLP integration + operator discard (PLAN, not started)

Status: PLANNED. Execution waits for (1) user call on S6 A/B/C, (2) VT soak
verdict 2026-11-02 (no delivery risk mixes with the running soak). This doc is
the plan; the branch gets created at execution.

## Objective

Move RustFS telemetry from the unverified `/minio` scrape to first-class OTLP,
on a chart lineage that supports it, and record why the operator path is
rejected — without touching data or availability outside a declared window.

## Specs (from evidence, not assumptions)

- S1: pinned chart `oci://registry-1.docker.io/cloudpirates/rustfs:0.10.6`
  carries NO `obs_endpoint` (verified tag-by-tag 0.10.6→0.12.1; separate
  lineage, flat `config:`). Minimum upstream with OTLP: rustfs chart
  `0.0.86` (PR rustfs/rustfs#2160; current 1.0.4).
- S2: `RUSTFS_OBS_ENDPOINT` (base OTLP/HTTP) + per-signal overrides; toggles
  `RUSTFS_OBS_{METRICS,TRACES,LOGS}_EXPORT_ENABLED` default TRUE — set
  traces=false, logs=false explicitly (collector head-samples; filelog owns
  stdout), metrics=true. Protocol OTLP/HTTP only (`:4318`).
- S3: collector exposes NO Service (daemonset binds `${MY_POD_IP}`) — S6 needs
  a NEW headless Service `otel-collector-agents.otel-collector:4318` + rustfs
  CNP egress (today default-deny) + collector ingress already admits cluster.
- S4: existing `VMServiceScrape` on `/minio/v2/metrics/cluster` stays
  untouched until OTLP series are verified in vmsingle; docs claim no native
  `/metrics` — verify target UP/DOWN first (a silent-dead scrape is a finding,
  not a migration blocker).
- S5: operator `rustfs/operator` v0.0.8 DISCARDED for now: pre-release banner,
  no native OTLP field, no PVC adoption path (uninstall = teardown), CRD
  hand-tax every upgrade, zero adopters. Revisit at stable + multi-pool need.
  Record in an ADR (new, small: "RustFS operator deferred").
- S6: upstream defaults to 4-replica distributed — pin single-node topology
  explicitly (`replicaCount`, drives, StorageClass) in the switch.

## Tasks (execution order)

- T1: synthesize both explorer handoffs (docs S6 + operator) — DONE (Engram
  `s6-rustfs-docs`, `s6-rustfs-operator`).
- T2: S3-storage explorer handoff (running) — fold findings (backup syncs,
  log-PVC droppability, topology pins, missing docs) into scope before T3.
- T3: `helm template` diff old-vs-new (topology, values keys, Services, PVCs)
  — read-only, the go/no-go gate for the window.
- T4: staged change (values `obs_endpoint` + headless Service + CNP egress)
  on branch `refactor/rustfs`, standard gates, maintenance window, backup
  verified BEFORE reconcile (s3://athanor-backups + 100Gi PVC Retain).
- T5: verify OTLP series in vmsingle + logs single-ingest (no filelog double)
  + traces toggle off; then decide the `/minio` scrape fate (keep/remove).
- T6: operator-discard ADR + convention/skill touch-ups (Q3 example graduates
  from "pending" to wired).
- T7: single PR, user merges.

## Constraints

- No data loss (PVC Retain + pre-window backup proof), no undeclared
  downtime, no scope creep into gateway/tail-sampling.
- Blast radius note (from discovery): first reconcile may briefly break S3
  for backup/registry consumers — window + rollback plan (pin old tag back).

## Log

- L1: user 2026-10-27 — "planear un ODD para un 'refactor/rustfs'? ... documentar el descarte del operator, quiza incluso en una ADR" + S3-storage explorer request.

## T2 — S3-storage audit synthesis (explorer mvqozrhz, 2026-10-27, read-only)

Folded into scope; evidence in Engram `s3-storage-audit` (sibling save):

- TOPOLOGY confirmed: cloudpirates 0.10.6 OCI + fallback repo; replicaCount 1,
  deployment; data 100Gi local-path-retain; logsPersistence ALREADY false
  (drop the log-PVC candidate — nothing to do).
- CONSUMERS (S3 writers): longhorn, Barman/forgejo, linkding, OpenBao cron
  `0 10 * * *`, vmbackup cron `0 3 * * *`, Velero BSL, headscale(manual).
  ntfy S3 OFF.
- ENDPOINT DRIFT (new scope): 3 spellings live — canonical
  `rustfs.rustfs:9000` vs `rustfs.storage:9000` (OpenBao uploader, linkding
  comment) vs `http://s3.athanor.home` (Velero, no Blocky mapping). Refactor
  documents the canonical endpoint and normalizes drift (careful: endpoint
  changes are delivery — one lane at a time, verified per consumer).
- BACKUP GAPS constraining our window: forgejo Barman continuous but NO
  ScheduledBackup manifest; Longhorn `daily-s3-backup` RecurringJob
  referenced but nonexistent; Velero kopia creds `<YOUR_KEY>` + nonexistent
  CSI plugin (velero-track owns it, not us); OF-S3 backup = NOTHING (PVC
  Retain only). Pre-window proof therefore = verify latest restorable
  backups per writer + accept PVC-Retain rolling-restart risk explicitly
  (no delete/recreate of the PVC, ever).
- SMALL: stale Loki refs (ntfy server.yaml:58-59 comment, forgejo-runner
  README:55,65) — ADR-096 (Loki OFF) is now newer than ADR-062; queue comment
  cleanup in the refactor (no behavior).
- GAPS (owners, not this ODD unless trivial): bucket policy/lifecycle/
  retention-per-bucket manifests (rustfs base/storage/); restore runbooks
  (docs/guides/ + ADR-047 follow-up); retention per bucket (only CNPG 30d +
  Velero TTL 30d decided); operator-discard ADR (T6 of this ODD).
- PENDING inventory: rustfs helm-release :1 operator TODO + :50 backup-tier
  labels; velero creds/kopia TODOs; metrics-backup rationale TODO; TODO.md
  s3-tfstate/kopia/longhorn-docs; openbao README TODO; headscale AGE TODO;
  velero-backup-track T1-T6 unchecked; velero production not-adopted guard.

## Log append (2026-10-27, branch creation + handoff)

- L2: human ordered `wt switch --create refactor/rustfs --base forgejo/main`
  (base 58b8a4d6), ODD commit as FIRST branch commit, and an execution prompt
  for a worker the human will drive in a NEW session in that worktree.
  Standing gates (S6 A/B/C call, soak verdict 2026-11-02, maintenance window)
  are NOT waived by this commit — the execution prompt REQUIRES the worker to
  confirm A/B/C + window + pre-window backup proof with the human BEFORE any
  manifest mutation (T4). T3 template-diff is the technical go/no-go.
