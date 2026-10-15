# RustFS S3 Operations Convention

Agent-runbook for operating the RustFS object store. RustFS is S3-compatible:
prefer `aws s3`/`s3api` with `--endpoint-url`. Use `rc` only for IAM admin
(user/policy) work the S3 API cannot do.

## Canonical Endpoint

- In-cluster: `http://rustfs.rustfs.svc.cluster.local:9000` (service `rustfs`
  in namespace `rustfs`). Never `rustfs.storage.*` (stale) or
  `s3.athanor.home` (no DNS mapping).
- Region is always `us-east-1`; path-style addressing is required.
- Human laptop profile warning: `rustfs.athanor.local` routes to the console
  (`rustfs-console:9001`), NOT the S3 API — do NOT point `services.s3`
  `endpoint_url` at it, S3 calls will fail. S3 from outside only via
  port-forward to the in-cluster endpoint.

## AWS CLI Shape

```bash
export AWS_ACCESS_KEY_ID=<key> AWS_SECRET_ACCESS_KEY=<secret>
export AWS_DEFAULT_REGION=us-east-1
aws --endpoint-url http://rustfs.rustfs.svc.cluster.local:9000 s3 mb s3://<bucket> || true
aws --endpoint-url http://rustfs.rustfs.svc.cluster.local:9000 s3 ls
```

Idempotency (`|| true` on create) is mandatory in Jobs. From outside the
cluster, port-forward the `rustfs` Service first; never expose :9000.

## Command Set (pinned — do not go read AWS docs per session)

Readiness: `s3api head-bucket --bucket <b>`. Inventory: `s3 ls
s3://<bucket>/<app>/`. Restore verification: `s3 cp` / `s3 sync` of a probe
object plus `s3api get-object` round-trip (ListBucket needs a custom policy,
see gotcha below). Destructive: `s3 rb` only with explicit user confirmation.
The S3 subset here is stable; new operations get added to this list after
proving them against RustFS, never improvised from upstream docs mid-task.

## Buckets

- Names follow the ADR-047 4-bucket taxonomy (`athanor-backups`,
  `athanor-vault`, `athanor-media`, `athanor-public`) plus per-app prefixes
  (`s3://athanor-backups/<app>/`).
- Buckets MUST pre-exist before any consumer starts (Barman 3.16+ no longer
  auto-creates; only the check command does).
- Bucket policies are standard S3 JSON via `aws s3api put-bucket-policy`.

## Users and Policies

- Admin REST lives under `/rustfs/admin/v3` (MinIO-compatible `/minio/admin`
  alias also served); or use `rc admin` / Console Identity section.
- Built-in policies: `readwrite`, `readonly`, `writeonly`, `diagnostics`,
  `consoleAdmin`. Gotcha: `readonly` lacks `s3:ListBucket` — verification
  scripts must use GetObject or a custom policy, not `ls`.
- Per-app credentials follow ADR-035
  (`secret/data/rustfs/credentials/<app>-backup`), never shared master keys.

## Credentials

- Admin: `rustfs-credentials` Secret (`access_key`/`secret_key`).
- Apps: per-app ESO ExternalSecrets from ADR-035 paths. Never paste values.

## GitOps Rule

Recurring operations ship as Jobs (see `job-bucket-bootstrap.yaml` mold).
Ad-hoc operations run against a port-forward with the exact command recorded.
