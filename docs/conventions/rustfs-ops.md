# RustFS S3 Operations Convention

Agent-runbook for operating the RustFS object store. Two planes, two clients:

- **Data plane** (buckets, objects, restore checks): `aws s3` / `aws s3api`
  with `--endpoint-url`. Never `aws iam` — RustFS serves no IAM API, so an IAM
  call leaves the cluster and talks to AWS.
- **Admin plane** (users, policies, service accounts, access keys): `rc admin`
  (RustFS-native admin API, first-class per vendor docs). The AWS CLI cannot
  mint credentials: S3 has no create-access-key operation.

## Canonical Endpoint

- In-cluster: `http://rustfs.rustfs.svc.cluster.local:9000` (service `rustfs`
  in namespace `rustfs`). Never `rustfs.storage.*` (stale) or
  `s3.athanor.home` (no DNS mapping).
- Region is always `us-east-1`; path-style addressing is required.
- From a laptop: `kubectl port-forward -n rustfs svc/rustfs 9000:9000`, then the
  endpoint is `http://127.0.0.1:9000`. The in-cluster DNS name does NOT become
  resolvable just because a port-forward is running.
- `rustfs.athanor.local` routes to the console (`rustfs-console:9001`), NOT the
  S3 API. Observed 2026-10-17: a `[services]` block pointing `s3.endpoint_url`
  at it fails with `Could not connect to the endpoint URL`. Working laptop
  profile for the port-forward workflow:

  ```ini
  [profile rustfs]
  region = us-east-1
  services = rustfs

  [services rustfs]
  s3 =
    endpoint_url = http://127.0.0.1:9000
  ```

  `--endpoint-url` on the command line beats every configured endpoint (AWS CLI
  precedence order), so scripts keep it explicit.

## AWS CLI Shape

```bash
export AWS_ACCESS_KEY_ID=<key> AWS_SECRET_ACCESS_KEY=<secret>
export AWS_DEFAULT_REGION=us-east-1
aws --endpoint-url http://rustfs.rustfs.svc.cluster.local:9000 s3 mb s3://<bucket> || true
aws --endpoint-url http://rustfs.rustfs.svc.cluster.local:9000 s3 ls
```

Idempotency (`|| true` on create) is mandatory in Jobs. The examples above use
the in-cluster name — correct inside pods and Jobs. From a laptop, port-forward
the `rustfs` Service and swap the endpoint for `http://127.0.0.1:9000` (see
Canonical Endpoint); never expose :9000.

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

- Admin REST lives under `/rustfs/admin/v3`; the MinIO-compatible
  `/minio/admin` alias is claimed by this doc but UNVERIFIED (2026-10-17 probe:
  every path, including bogus ones, answers 403 unauthenticated — path
  existence cannot be discriminated that way). Use `rc admin` or the Console
  Identity section.
- **The CLI talks to the node loopback, not to the Service.** Both aliases in
  `rc alias list` point at `http://127.0.0.1:9000`, so every admin call needs a
  live tunnel first: `kubectl -n rustfs port-forward svc/rustfs 9000:9000 &`.
  Without it each command answers `Network error: Request failed: error sending
  request for url (http://127.0.0.1:9000/rustfs/admin/v3/...)` — which reads like
  a credential problem and is not one (measured 2026-11-25).
- Built-in policies: `readwrite`, `readonly`, `writeonly`, `diagnostics`,
  `consoleAdmin`. Gotcha: `readonly` lacks `s3:ListBucket` — verification
  scripts must use GetObject or a custom policy, not `ls`.
- Minting recipe (admin plane; `<alias>` comes from `rc alias set`, and the
  access key IS the identity in this model):

  ```bash
  rc admin user add <alias>/ <AZ09-ACCESSKEY> <secret>
  rc admin policy create <alias>/ <app>-backup policy.json
  rc admin policy attach <alias>/ <app>-backup --user <AZ09-ACCESSKEY>
  rc admin user list <alias>/                     # verify the identity exists
  rc admin access-key info <alias>/ <ACCESSKEY>   # which identity owns a key
  ```

  Two identities per app, not one: the application's object key and the backup
  key are different credentials with different reach (the app needs the bucket's
  object namespace, Barman needs `CreateBucket` plus one prefix). Attach one
  policy to each and never reuse a pair across apps.

  The policy needs more than the obvious object verbs: **`s3:CreateBucket` on the
  bucket ARN is mandatory for CNPG/barman**, because
  `barman-cloud-check-wal-archive` calls `CreateBucket` even when the bucket
  already exists. Verified 2026-10-17: without that action the scoped policy
  produced `"op":"CreateBucket" ... AccessDenied` every ~10s and kept
  `ContinuousArchiving=False` while the WAL puts themselves were fine. Minimal
  working document (least privilege, one bucket):

  ```json
  {"Version":"2012-10-17","Statement":[
   {"Effect":"Allow","Action":["s3:ListBucket","s3:CreateBucket"],
    "Resource":["arn:aws:s3:::athanor-backups"]},
   {"Effect":"Allow","Action":["s3:GetObject","s3:PutObject","s3:DeleteObject","s3:AbortMultipartUpload"],
    "Resource":["arn:aws:s3:::athanor-backups/<app>/*"]}
  ]}
  ```

  `rc admin policy create` upserts — it overwrites an existing document — so the
  same command creates and updates. A policy edit applies per request, server
  side: no consumer restart needed for a POLICY change (unlike a credential).

  Then write the pair to OpenBao with `bao kv patch` — never `put`, the entry
  holds the app's other secrets — and let ESO resync. The path form differs per
  client and it WILL bite (observed 2026-10-17, bare `404`):

  - ESO `remoteRef.key` wants the full API path INCLUDING `data/`:
    `secret/data/k8s/<ns>/<app>`.
  - `bao kv` wants mount + logical path, WITHOUT `data/` — it inserts that
    segment itself: `bao kv patch secret/k8s/<ns>/<app> key=value`. Feeding it the
    ESO form doubles the segment:
    `404 ... /v1/secret/data/data/k8s/<ns>/<app>`.

  `patch` also needs a live OpenBao session, and the address ordering matters:
  first move is the declarative route, `BAO_ADDR=https://bao.athanor.local` (a
  token plus the route, no port-forward). The loopback default
  `http://127.0.0.1:8200` only answers with a forward up, so it is break-glass:
  `kubectl port-forward -n openbao svc/openbao-openbao 8200:8200` when the route
  itself is down. Without a session the failure is transport — `connection refused`
  on loopback, `503`/DNS/TLS on the route — which is NOT a path problem. Order the
  checks: transport = address, 404 = path, 403 = token/policy.

  **Rotating the value is only half the job: the consumer caches credentials at
  process start.** Verified 2026-10-17: after the OpenBao write landed
  (`current_version` 10 → 11) and ESO propagated it (target Secret AKID hash
  changed), barman in `forgejo-db-1` kept sending the OLD credential for minutes —
  the instance pod spec carries neither env nor volume for those keys, so CNPG
  resolves them when the instance starts and the running process holds the previous
  value. Order that actually closes a rotation:

  1. write the new value (`bao kv patch`), verify `current_version` incremented;
  2. force the ESO resync, verify the target Secret's AKID hash changed;
  3. **restart the consumer** — CNPG: `kubectl cnpg restart <cluster> -n <ns>`. That
     restarts the INSTANCE PROCESSES, not the pod: the pod object stays and its
     `status.startTime` does NOT change, so pod age is not proof of the restart —
     the proof is that `ParseAuthorizationError` stops;
  4. only then measure server errors, in a window that STARTS after the restart.

  A `400 InvalidRequest` + `ParseAuthorizationError` that survives a correct
  rotation is the signature of a STALE in-process credential, not of a wrong
  value.
- Per-app credentials: the live layout is `secret/data/k8s/<ns>/<app>` (every
  ExternalSecret in this repo). ADR-035 mandates
  `secret/data/rustfs/credentials/<app>-backup`, a path that appears in ZERO
  manifests: ADR-035 is accepted-but-unimplemented. Follow the live path until
  ADR-035 is either executed cluster-wide or superseded — never migrate one app
  on its own.

## Credential Charset (SigV4 hard limit)

- **Access key ID = identifier: `A-Z0-9` only.** SigV4 carries the AKID inside
  the slash-delimited credential scope (`<akid>/<date>/<region>/s3/aws4_request`),
  so an AKID containing `/` makes the Authorization header unparseable: HTTP 400
  `InvalidRequest` + `ParseAuthorizationError` at RustFS, BEFORE credentials are
  looked up. Verified 2026-10-17 on `forgejo-backup-secret`; upstream docs
  ("Credential Management") and rustfs/rustfs#3959 state the same rule. The
  behaviour is documented, not patched — the guardrail is caller-side.
- **Secret key = secret: any bytes.** It never travels in the request (it only
  derives the HMAC locally), so base64 with `/`, `+`, `=` is fine and preferred
  for entropy. Stripping `/` from the secret key fixes nothing.
- Never mint an AKID with `openssl rand -base64`; mint `A-Z0-9` or let RustFS
  generate it.

## Credentials

- Admin: `rustfs-credentials` Secret (`access_key`/`secret_key`).
- Apps: per-app ESO ExternalSecrets. Never paste values and never read them:
  agents verify by outcome (`s3api head-bucket`, `rc admin user list`), not by
  printing keys. Rotating a value is a user-shell step.
- Shell gotcha (cost a failed rotation on 2026-10-17): the human shell here is
  **zsh**, where `read -p` means "read from the coprocess" and fails with
  `-p: no coprocess` — a `read -rsp "prompt" VAR` (bash-ism) leaves the variable
  EMPTY and every downstream command fails with a confusing alias/key error. Use
  `read -s "VAR?prompt: "`, or better, avoid prompts entirely: pull admin
  credentials with command substitution and mint keys with `tr`/`openssl`.
- Admin client install (`rc`; pinned release, verified asset names at v0.1.36):

  ```bash
  V=v0.1.36
  curl -sSL -o /tmp/rc.tgz \
    "https://github.com/rustfs/cli/releases/download/$V/rustfs-cli-linux-amd64-$V.tar.gz"
  tar -xzf /tmp/rc.tgz -C /tmp && install -m755 /tmp/rc ~/.local/bin/rc
  rc alias set rustfs http://127.0.0.1:9000 <ADMIN-AK> <ADMIN-SK>  # port-forward first
  rc --version && rc admin capabilities rustfs                     # smoke
  ```

- **Agent shell gotcha**: an agent runtime may export `XDG_CONFIG_HOME` pointing
  at its own config dir, so `rc` looks for `$XDG_CONFIG_HOME/rc/config.toml`,
  finds nothing and answers `✗ Alias 'rustfs/' not found` while the human shell
  works fine (same class of trap as the tea/gitea CLI). Prefix the call with
  `export XDG_CONFIG_HOME="$HOME/.config"`.
- Command health as of 2026-10-17 (`rc 0.1.36` vs server
  `rustfs/rustfs:1.0.0-beta.1`): `admin user add|list` and
  `policy create|attach` VERIFIED working. `rc admin info cluster` FAILS with
  `JSON error: missing field 'info' at line 1 column 1590` — client/server schema
  skew, not a setup or auth problem (the request lands, the body comes back).
  Smoke with `rc admin capabilities <alias>` (the vendor's own pre-automation
  gate) or `rc admin user list <alias>/` instead.

  `mc` (MinIO client) may be present on a host but is NOT the supported admin
  path here: `rc admin` uses the RustFS admin API, and whether RustFS honours
  MinIO admin endpoints is unverified. No `mise` registry entry exists for
  `rustfs/cli`, so pin the version in the install command and bump it on purpose.
- `rc alias set` persists the credentials in `~/.config/rc/config.toml` in
  plaintext. Treat that file as a secret: use a throwaway alias for one-off
  admin work, remove it afterwards (`rc alias rm`), and never `cat` it.

## GitOps Rule

Recurring operations ship as Jobs (see `job-bucket-bootstrap.yaml` mold).
Ad-hoc operations run against a port-forward with the exact command recorded.

## Agent Rules

- Agents never read secret values (repo-wide constraint). So: data-plane
  commands run where the credentials already exist as environment variables (a
  Job in the `job-bucket-bootstrap` mold, or a user-exported shell), or the
  human runs them. Read-only checks that need no value: `s3api head-bucket`,
  `rc admin user list`, `rc admin access-key info`.
- Read the failure signature before touching anything — they have different
  owners:
  - `400 InvalidRequest` + `ParseAuthorizationError` → malformed AKID (charset
    rule above). Not a permissions problem, not a bucket problem.
  - `403` → credentials parse, policy too narrow or wrong identity.
  - `404` / connection refused → app or workload path bug.
  - timeout with hubble drops → network policy.
  Same discipline as `docs/conventions/netshoot-probe-standard.md`.
