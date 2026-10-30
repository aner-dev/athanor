# Feature: longhorn-s3-substrate (BackupTarget credential + drill unblock)

Fix the broken backup substrate so the T2 drill (VPS-migration rehearsal)
can run: BackupTarget `available:false` + RecurringJobs producing nothing.

## Specs

- S1 BackupTarget `longhorn-system/default`
  (`s3://athanor-backups/longhorn@us-east-1/`, credential
  `longhorn-s3-secret`) must report `available:true`.
- S2 Weekly backup job must produce a real backup (proves target + path);
  daily snapshots resume on their own (skip cause already resolved).
- S3 Secrets lane: dedicated RustFS user (operator chose scoped-user over
  master reuse, 2026-10-29). No values in git or memory, ever. New OpenBao
  record + contract entry + ESO `longhorn-s3-secret` in longhorn-system.
- S4 No push/PR/merge without explicit operator order (standing rule).

## Tasks

- [ ] T1 Human mints RustFS user `longhorn-backup` + scoped policy (route:
  human shell, privileged `rc` — agents never run it). Agent: exact commands.
- [ ] T2 Credential record into OpenBao + contract entry (route: human runs
  `mise run bao:converge` per bao-operator skill; agent drafts contract
  edit). Depends: T1.
- [ ] T3 ESO manifest `longhorn-s3-secret` (keys AWS_ACCESS_KEY_ID,
  AWS_SECRET_ACCESS_KEY, AWS_ENDPOINTS=http://rustfs.rustfs.svc.cluster.local:9000)
  + egress check longhorn-system → rustfs:9000 (route: inline; read-only
  check first). Depends: T2.
- [ ] T4 Verify target `available:true` + trigger backup path (route: inline
  verify-by-effect). Depends: T3. Then drill-ready report (age ceremony +
  scale-to-0 auth stay separate blockers, reported not solved).

## Log

- L1 operator: "dale al sustrato!" (2026-10-29) — diagnose + fix backup
  substrate; drill BLOCKED until then.
- L2 root cause (verified): longhorn-manager every ~30s:
  `failed to sync longhorn-system/default: failed to init backup target
  clients: failed to get default backup target client ...: secret
  "longhorn-s3-secret" not found`. helm-release.yaml:69-70 references a
  secret nothing ever created. Live: only webhook-TLS + helm secrets exist.
- L3 skip explained: snapshot executions=3, volume snapshots=0; volume now
  attached/healthy with group label present — executions fired while
  unlabeled/attaching (both resolved). Weekly backup executions=0 is
  expected (cron Sundays; today Thursday).
- L4 operator chose dedicated user over master reuse (question 2026-10-29):
  "Usuario S3 dedicado longhorn-backup".
- L5 contract entry inserted by operator + committed (feat(secrets)); audit
  offline: parses OK, 2 errors: (a) naming-vocabulary — target must be
  <app>-secrets → rename secretName to `longhorn-secrets` (contract line by
  operator + helm backupTargetCredentialSecret already flipped by agent,
  uncommitted); (b) missing-manifest — expected, resolves with T3 ESO.
- L6 rename verified (1-line diff) + committed `b5b84dc5`; audit errors 2→1
  (only missing-manifest left). Converge (operator, T2) next, then T3 ESO.
- L7 URL root cause (upstream backupstore source): newService parses region
  ONLY from `s3://bucket@region/path` userinfo; ours was path@region →
  Region="" → SDK "must be set". Fixed git+live to bucket@region; Listing
  now reaches RustFS. New blocker: `AccessDenied` on ListObjectsV2 — the
  fresh longhorn-backup policy is insufficient (needs ListBucket + CRUD +
  CreateBucket on athanor-backups/longhorn*, cf. fix-8000 barman lesson).
  ALSO: live CR URL reverted once across the manager rollout (unexplained
  single event; re-applied + holding — suspect boot-time default assertion).
  Live state now: URL new + holding, requires-s3 on manager pods, Secrets
  synced; compat ESO stays until Flux reconciles.
