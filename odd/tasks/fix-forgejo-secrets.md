# ODD: fix-forgejo-secrets — backup + metrics-token via ESO + WAL 20Gi

**Route:** delegated-direct, one bounded writer (2 non-trivial YAML files → writer trigger).
Coordinator owns Step 0 verify + task doc + static verification + 2 work-unit commits.
**TDD:** disabled (manifests). Verification = kustomize builds + kubeconform + kube-linter
(stash-baseline) + check scripts. Live proof in USER shell (no secret values via agent).
**Delivery:** 2 work-unit commits (A secrets, B walStorage) + this doc. No push.
**Branch:** `fix/forgejo-secrets` (worktree-provided, stay here).

## Objective

Provision the two missing Secrets via ExternalSecrets and reconcile repo `walStorage`
with the live 20Gi stopgap, so CNPG backup/WAL archiving recovers and
`forgejo-scrape` leaves `failed`.

## Problem / why

CNPG log `forgejo-db-1` 2026-10-14: `no free disk space for WALs` (exit 4) +
`secrets "forgejo-backup-secret" not found`. Manifests reference two unprovisioned
secrets (`database-postgres.yaml:85,88` backup, `scrape-service.yaml:20` metrics-token).
Live stopgap expanded `forgejo-db-1-wal` 10Gi→20Gi; until repo merges, Flux fights it
(same revert class as CCNP incident). Existing pattern: 3 ExternalSecrets via
`openbao-store`, key `secret/data/k8s/forgejo/forgejo` (`external-secret.yaml:1-81`).
ADR-048 (secret paths), ADR-032 (app secrets are ESO, never SOPS).

## Scope (authorized)

- `apps/forgejo/base/security/external-secret.yaml` (+2 ExternalSecrets)
- `apps/forgejo/base/storage/database-postgres.yaml` (`walStorage` 10Gi→20Gi)
- This task doc ONLY.

Explicitly OUT: secret VALUES (human Vault CLI only, never repo/chat/agent);
WAL deletion by hand; ccnp branch (merged PR #16); Envoy HTTPS; DNS .243;
KeePassXC agent.

## Step 0 evidence (2026-10-14, coordinator)

- `get secret forgejo-backup-secret forgejo-metrics-token` → both NotFound. Proceed.
- `get pvc forgejo-db-1-wal` → Bound 20Gi (stopgap live). Repo still 10Gi → bump needed.
- `get pods` → `forgejo-db-1` 1/1 Running (5 restarts, 15m ago), app 1/1 Running. Proceed.
- `rg` → only `database-postgres.yaml:85,88` + `scrape-service.yaml:20`. No duplicate fix.

## Tasks

- [ ] T1 — human Vault ceremony (human-only, agent waits). Write BOTH values to OpenBao
  (paths per ADR-048, `secret/data/k8s/forgejo/*` family). Paste back ONLY: key paths +
  property names + `bao kv get` exit 0 (redacted). Route: human. Blocks T2.
  - 2026-10-14: key `secret/k8s/forgejo/forgejo` confirmed, existing props:
    `admin_username, admin_password, db_username, db_password, internal_token,
    secret_key`. ⚠️ Full values were pasted into chat by mistake — ROTATION of all
    props in this key is REQUIRED before close (names only recorded here, never values).
  - 2026-10-14: T1 DONE. New props confirmed live:
    `s3_access_key, s3_secret_key, metrics_token` (keys-only `get`, exit 0).
    Risks noted (not blocking, user owns values): S3 pair must be real RustFS creds
    or backup auth fails post-Sync; chart `metrics.enabled=false` (helm-release:359)
    may keep `forgejo-scrape` failed even after the Secret exists — that would be a
    separate helm-release change, OUT of this scope.
- [ ] T2 — author 2 ExternalSecrets + walStorage bump (one bounded writer).
  `forgejo-backup-secret` target must match `database-postgres.yaml:85,88` exactly;
  `forgejo-metrics-token` target must match `scrape-service.yaml:20` (`token` key),
  same `openbao-store` shape as siblings. `walStorage.size` 10Gi→20Gi. Route: delegated.
- [ ] T3 — verify + 2 commits (coordinator). Static: forgejo overlays build green;
  kubeconform strict exit 0; kube-linter zero NEW vs stash-baseline;
  `check-namespaces.sh` + `check-scrape-labels.sh` unchanged; `check-adr.sh` PASS.
  Commit 1 `feat(forgejo): provision backup + metrics-token secrets via ESO`,
  commit 2 `fix(forgejo): align walStorage with live 20Gi expansion`. Route: inline.

## Acceptance

- Both ExternalSecrets `Synced` (`kubectl get externalsecret -n forgejo`).
- `forgejo-backup-secret not found` gone from CNPG logs; WAL archiving active.
- `forgejo-scrape` leaves `failed` → operational (closes 36d issue).
- Repo `walStorage` == live size (`get pvc` + file:line).

## Decisions

- 2026-10-14 (con usuario): ExternalSecret `metadata.name` espejo del target
  (`forgejo-backup-secret`, `forgejo-metrics-token`). Evidencia: 5/6 casos del repo
  usan espejo (linkding es la excepción); los target names vienen forzados por los
  consumidores (`database-postgres.yaml:85,88`, `scrape-service.yaml:20`).
  No hay estándar de nombres ES (ADR-048 cubre paths de Vault, no recursos);
  crear uno formal ahora = over-engineering, se registra solo esta línea.

## Progress

- 2026-10-14: Step 0 verified, doc created, naming agreed (mirror). Next: T1 human ceremony.
- 2026-10-14: T1 DONE (props `s3_access_key, s3_secret_key, metrics_token`, exit 0).
- 2026-10-14: T2 DONE via one bounded writer (40-line append + 1-line bump, 2 files).
- 2026-10-14: T3 verified — kustomize 6/6 PASS; kubeconform strict 48 valid/0 invalid
  (3 CRD skips per harness); kube-linter CLEAN identical vs stash-baseline (zero NEW);
  check-namespaces PASS; check-scrape-labels exit 1 + check-adr exit 1 IDENTICAL to
  baseline (pre-existing infra/ADR debt, out of scope, unchanged by this work).
