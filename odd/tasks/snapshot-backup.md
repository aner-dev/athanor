# fix/snapshot-backup — openbao-snapshot-backup jobs failing (BackoffLimitExceeded)

Status: Active.
Lane: live post-merge single-writer for PROD READS ONLY; any prod write
(CNP edits, Vault role/policy writes, CronJob edits, manual job triggers)
is a new explicit human order per incident. k3d disposable-full for repro
per skill k3d-local-dev.

## Objective

Restore the daily raft snapshot plane: `openbao-snapshot-backup`
(`0 10 * * *`, ns `openbao`) has 3 consecutive `Failed` jobs
(`BackoffLimitExceeded`), latest 4h57m old at lane opening. Decide between
(a) missing Vault k8s role `backup-executor` post-rebuild, (b) pod→headless
`openbao-openbao-internal:8200` no-route (CNP candidate like renovate's),
(c) S3/rustfs leg — and land the fix with green jobs.

## Specs

- S1 (failure, live 2026-11-09): jobs `openbao-snapshot-backup-29854860`
  (34d), `-29902380` (23h), `-29903820` (4h57m) all `Failed`,
  `reason: BackoffLimitExceeded`. Pods already reaped (TTL); `describe`
  shows no events.
- S2 (job shape, repo): `infrastructure/.../openbao/base/storage/openbao-cronjob-scheduled-backup.yaml`
  — init `snapshotter` (`openbao/openbao:2.6.2` pinned) does
  `bao write auth/kubernetes/login ... role=backup-executor` against
  `BAO_ADDR=http://openbao-openbao-internal.openbao.svc.cluster.local:8200`,
  then `bao operator raft snapshot save`; container `s3-uploader`
  (`amazon/aws-cli:2.27.33`) pushes to `s3://athanor-backups/openbao/` via
  `http://rustfs.rustfs.svc.cluster.local:9000`.
- S3 (k8s side healthy, live 2026-11-09): ES `rustfs-secrets` + `rustfs-credentials`
  `SecretSynced True` (25m); SA `openbao-backup-sa` exists (77d);
  `openbao-openbao-server-binding` (auth-delegator) present.
- S4 (prime suspect, UNVERIFIED): post-rebuild reseed covered KV records;
  the Vault k8s auth **role** `backup-executor` (+ policy) is auth config,
  not a KV record — may not have been recreated in R3. Verify with
  `bao read auth/kubernetes/role/backup-executor` (human shell, names only).
- S5 (scope): raft data volume stays on THIS CronJob (T3 decision in the
  manifest, ADR against Longhorn crash-consistent snapshots of live raft);
  `openbao-transit-pvc` (1Gi) explicitly out of scope here.

## Tasks

- [ ] T1 Record Vault-side verdict: does `auth/kubernetes/role/backup-executor`
  exist (bound SA, policies, TTLs — names only, never values)?
- [ ] T2 If role missing: recreate role+policy (human order, exact commands
  recorded here first); if present: packet path pod→headless:8200 via
  `cilium-datapath-debug` (8-rung ladder, read-only).
- [ ] T3 Verify: next scheduled run (10:00) or one human-triggered manual job
  `Complete` + object present in `s3://athanor-backups/openbao/` (key name only).
- [ ] T4 Push, PR (`type:bug`), green gates, fresh-session review, merge, close.

## Log

- L1 (2026-11-09, verbatim trigger): "abri el lane del snapshot".
- L2 evidence: `kubectl get jobs -n openbao` (3 Failed),
  `kubectl get job ... -o jsonpath='{.status.conditions}'`
  (`BackoffLimitExceeded`), ES/SA/Binding checks above.
