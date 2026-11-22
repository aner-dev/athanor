# Vaultwarden workload — T7 authoring slice

Scope of this directory: namespace, app-template `HelmRelease`, ESO admin
payload, `/data` storage contract and the production overlay with its DOMAIN
patch. The exposure posture is ADR-134 Option A, already **Accepted**:
internal-only `*.athanor.local` behind one Authelia `ExternalAuth` filter, no
public route, no new identity policy. The T13 fix round does not touch a
cluster, OpenBao or a remote; it only adds the DOMAIN origin patch and its
static guard.

Parent-owned wiring, not authored by this slice: `base/kustomization.yaml`,
`base/networking/**` (HTTPRoute, CNP, ReferenceGrant, DNS) and the
`apps/kustomization.yaml` aggregator entry. Nothing is adopted into production
until the base kustomization lands.

## Shape

| Item | Decision | Reason |
| :--- | :--- | :--- |
| Chart | `app-template` 5.3.0 via `flux-system/OCIRepository` | No first-party Vaultwarden chart exists; ADR-113 hard default. The chart ships no CRDs (ADR-066 class 3) |
| Image | `docker.io/vaultwarden/server:1.37.5` + `sha256:4fe17f415f90087377d37c755e0ea3cf189dcc6794e49cdd2a9adbb4937d9e1f` | Exact tag, never `:latest`. Digest resolved with `crane digest` on 2026-11-21; it is the OCI **index** digest (amd64 + arm64), not a child digest. Image label `org.opencontainers.image.revision=6ed6921cc2b0e03b4d74189574d2a5e71c512e97` is the source used for probe verification |
| Port | Service `http` = 80 → `targetPort`/container = 8080 | Service port matches the parent-owned `HTTPRoute.backendRef`; the unprivileged container port keeps kube-linter's `privileged-ports` clean. `ROCKET_PORT=8080` and probes use the named `http` port |
| Strategy | `Recreate`, one replica | Single SQLite writer on one `ReadWriteOnce` volume. `upgrade.timeout: 3m` + `remediation.retries: 1` bounds rollback to ~6 minutes of no pod |
| Probes | liveness + readiness `GET /alive` on named port `http` (8080) | Verified at the exact image revision: `docker/healthcheck.sh` curls `${base_path}/alive`, and Rocket registers `GET /alive` in `src/api/web.rs` and `src/api/core/mod.rs` with a `DbConn`, so the probe also proves DB reachability. `/health` does **not** exist in 1.37.5 — do not substitute it |
| Identity | `runAsNonRoot`, uid/gid/fsGroup 1000, `readOnlyRootFilesystem: true`, `drop: [ALL]`, `seccompProfile: RuntimeDefault` | Restricted PSS on the namespace; no capability add is needed because the app never binds a privileged port. `emptyDir` at `/tmp` covers Rocket/multipart scratch without weakening the root filesystem |
| Secret | one ESO `vaultwarden-admin` → `ADMIN_TOKEN` | Contract payload `k8s/vaultwarden/vaultwarden.admin_token`, generated at converge. The `reloader` annotation rolls a new pod when the Secret changes because the app reads it at start. No value, length or hint in git |
| State | 5Gi `longhorn-strict-local` PVC at `/data`, `helm.sh/resource-policy: keep` | Single-node hot SQLite state; ADR-023/098. See `base/storage/README.md` |
| Exposure | internal gateway only; identity at the edge; native admin token kept as break-glass | ADR-134 Decision 1–2. Signups and invitations are explicitly off (ODD S7: no demonstrated sharing need); SMTP stays conditional |
| Origin | `DOMAIN=https://vaultwarden.athanor.local` from `production/kustomization.yaml` | Upstream 1.37.5 defaults to `http://localhost`; WebAuthn and absolute links need the real scheme+host. Base stays env-agnostic; the wire-shape probe pins parity with the HTTPRoute hostname |

## Observability decision: NO scrape

No `/metrics` endpoint is verifiable at the pinned upstream revision; `/alive`
is a health response, not metrics. Consequently this workload gets **no**
`athanor.io/metrics-scrape` namespace label and no pod-level
`athanor.io/scrape-target`. Uptime is covered by the `/alive` probes and the
200/302/401/403 edge matrix owed by the parent's k3d gate.

## Backup and restore

`base/storage/README.md` owns the canonical `/data` file set (SQLite + WAL,
attachments, `config.json`, `rsa_key*`) and the Longhorn class membership. There
is **no new per-app `RecurringJob`**: `irreplaceable-daily-snapshot` and
`irreplaceable-weekly-backup` already exist in
`infrastructure/controllers/core/storage/longhorn/base/storage/class-recurring-jobs.yaml`
and carry retention for the class. PVC membership needs the imperative Volume
label after first bind — a PVC label alone is intent, not coverage.

## Secret payload ceremony left to the human

The shape-only contract entry (`vaultwarden-admin`, `admin_token`,
`random:b64-32`, `generated`/`converge`) is in `contracts/contract.yaml`; no
OpenBao write was performed in this slice. Remaining steps, in order:

1. Review/approve that FORMA insert through the lane's normal contract broker.
2. `mise run bao:converge` to create `k8s/vaultwarden/vaultwarden` with
   `admin_token` (generated; never pasted).
3. `bash scripts/validate-secrets-contract.sh` and `mise run bao:audit` for
   contract ↔ manifest shape.
4. Only after ESO reports `Ready`, adopt the parent-wired overlay so the pod
   can start. Rotation is `mise run bao:converge -- --rotate
   k8s/vaultwarden/vaultwarden.admin_token`, followed by a new pod (reloader or
   explicit rollout).

## Verification owed before this is live

- L2: `kustomize build` of `apps/vaultwarden/base` and `apps/vaultwarden/production`
  passed with the parent-owned base kustomization in place.
- Static only: `tests/scripts/test-vaultwarden-wire-shape.sh` now proves that the
  production overlay's `DOMAIN` equals `https://` + the HTTPRoute hostname and
  that base has no local DOMAIN. Runtime WebAuthn registration and absolute-link
  generation remain unproven until a live browser gate.
- k3d must still confirm which port Cilium evaluates on the gateway→Service hop.
  The CNP pins the post-DNAT pod port `8080`; the Service exposes `80`. If Hubble
  disagrees, that one CNP line changes with evidence in the same work unit.
- k3d disposable-full gate from ADR-134 §4: browser redirect, valid session,
  native-auth `401`, Authelia-down `403`, plus the route-scoped break-glass
  revert drill. No live-cluster read happens in this authoring slice.
- Restore drill from a class backup, verifying the canonical file set and
  recording integrity `ok` + RTO (ADR-079 §4).
