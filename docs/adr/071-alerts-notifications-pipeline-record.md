# ADR-071: Alerts-Notifications Pipeline End-to-End Record (ntfy + Flux + VMAlertmanager + Secrets Plane)

## Status
Accepted (Option A — 2026-10-16, `feat/ntfy` worktree; FREEZE lifted, see Acceptance)

## Context
The alerts-notifications pipeline is the cluster's incident-response path: producers (FluxCD notification-controller, VMAlertmanager via `vmalertmanager`) → transport (`ntfy` topics `athanor-critical` / `athanor-system` / `athanor-services`) → maintainer's phone. ADR-029 (Accepted, 2026-07-23) governs one axis of it: all alerting credentials MUST use FluxCD native SOPS/Age, explicitly REJECTING ESO + OpenBao for `VMAlertmanager` and Flux Notification Controller credentials, on circular-dependency grounds (if OpenBao/ESO fails, the alert about that very failure never dispatches).

The as-built pipeline (verified read-only 2026-10-11) contradicts ADR-029 on every credential:

- `infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/flux-ntfy-alerts.yaml`: Flux Provider → `http://ntfy.ntfy.svc.cluster.local/flux-alerts` with `secretRef` commented out (anonymous).
- `infrastructure/controllers/core/system/flux-operator/base/security/external-secret-ntfy.yaml`: `ntfy-auth` via ESO (`openbao-store`, property `auth_header`) — the exact pipeline ADR-029 rejects — and nothing references it.
- `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml`: three webhook receivers with no auth of any kind, against a server running `auth-default-access: deny-all` + `require-login: true` (`apps/observability/ntfy/base/server.yaml`).
- `apps/observability/ntfy/base/security/external-secret.yaml`: requests `database_url`, `admin_password`, `base_url` at key `secret/data/k8s/ntfy` via ESO; nothing consumes the resulting `ntfy-secrets-bundle`.
- `mise/tasks/cluster/bao-seed-all:116-123`: seeds only `secret/k8s/ntfy/ntfy` with `admin_password`. The seeded object path and the seeded properties match NEITHER ExternalSecret above (`database_url`, `base_url`, `auth_header` are never seeded), so those ESO syncs fail independent of the ADR question.

Meanwhile the ntfy application itself has load-bearing gaps (openbao label contamination, broken `deployment.yaml`, orphan `server.yaml`, four-way port mismatch, DNS-service copy-paste, missing Gateway route, CNP vs RustFS egress, phantom PVC, empty `backup-s3.yaml`) — all owned by the `fix/ntfy` ODD track (`odd/tasks/ntfy-fix.md`), which explicitly excludes secrets-plane reconciliation. The observability scrape-label track (`odd/tasks/observability-scrape-label-standardization.md:8`) explicitly parks "alerting-path secrets reconciliation with ADR-029" as a separate high-risk worktree. SOPS infrastructure exists (`.sops.yaml`, `tofu/flux-bootstrap/base/templates/sops-age-secret.yaml.tpl`) but zero alerting manifests are SOPS-encrypted today.

So: the pipeline's most safety-critical decision (how alerting authenticates when the secret engine itself is down) currently has an Accepted ADR nobody follows, two worktrees that both exclude it, and infra for the compliant path with no content. Alternatives considered: silently amending behavior without a record (rejected — ADR-053 §3 forbids editing an Accepted ADR's Decision; drift without a record is how this happened); folding the decision into `fix/ntfy` (rejected — secrets-plane blast radius and SOPS key handling deserve their own review, and both existing tracks already scoped it out).

## Decision
This ADR is a PENDING reconciliation record, not yet a verdict. On acceptance it takes exactly one of two paths:

- **Option A — re-affirm ADR-029, migrate the pipeline to SOPS.** New worktree migrates `ntfy-auth` (Flux), VMAlertmanager webhook auth, and any ntfy server secrets onto FluxCD native SOPS/Age; deletes or narrows the ESO ExternalSecrets on the alerting path; fixes `bao-seed-all` by REMOVING the unreferenced ntfy seed (or scoping it to genuinely non-alerting keys). ADR-029 stays Accepted; this ADR becomes its implementation companion (Related-only, no supersession).
- **Option B — amend ADR-029 with stated justification.** Only if evidence shows the circular-dependency risk is now controlled (e.g. OpenBao HA/seal posture provably survives the outage scenarios ADR-029 names). The amendment is a follow-up ADR that supersedes the rejected-pipeline section of ADR-029 with explicit criteria, not a silent behavior change. This ADR records the pending question; the follow-up records the answer.

Until acceptance, NO new auth mechanism lands on the alerting path and `fix/ntfy` proceeds on application gaps only. Whichever option wins, the `bao-seed-all` / ExternalSecret key mismatch is fixed (seed what is referenced, or stop seeding what SOPS replaces) — an unreferenced seed is a stale-secret liability either way.

## Acceptance (Option A — 2026-10-16, `feat/ntfy` T1)

**Verdict:** Option A. ADR-029 is re-affirmed and stays Accepted; this ADR is its implementation companion (Related-only, no supersession). The migration worktree (`feat/ntfy`, base `main@a1646e3`) moves `ntfy-auth` (Flux), VMAlertmanager webhook auth, and ntfy server user/token provisioning onto FluxCD native SOPS/Age. FREEZE lifts on this acceptance — auth material may now land on the alerting path, SOPS-shaped only (secret by reference, never values in Git).

**As-built corrections** (pipeline moved since the 2026-10-11 record above; T0 evidence, ctx `athanor`):
- The Flux Provider is no longer anonymous: `flux-ntfy-alerts.yaml:9-10` carries `secretRef: ntfy-auth` and the notification-controller fails LOUD (`failed to get secret 'flux-system/ntfy-auth'`, every layer). The missing sink is a missing Secret, not a missing reference.
- The ntfy-app `security/kustomization.yaml` is empty (`resources: []`); the `external-secret.yaml` (`ntfy-secrets-bundle`) described in Context is gone — nothing consumes it.
- SOPS infrastructure is thinner than Context states: the `sops-age` bootstrap template exists, but zero `.sops.yaml` and zero SOPS-encrypted manifests exist repo-wide. T2a creates the first creation-rules plus the first encrypted Secrets — there is no in-repo mold, upstream Flux SOPS docs are the source. Corroborated T2a: no layer Kustomization wired `spec.decryption` either (fixed for layer-02 via bounded amendment) — the compliant path was half-built end to end, which is further evidence the pipeline never followed ADR-029 and Option A (build it properly) was the right verdict over B.

**Placement clause** (mandatory exception, granted here): the app-secret ESO norm (ADR-078: ESO + OpenBao for app secrets, zero SOPS under `apps/`) does NOT cover the alerting plane. SOPS-encrypted material is authorized in `apps/observability/ntfy/**` (ntfy server auth provisioning — users/tokens via `NTFY_AUTH_*` env/values — is app-shaped and lives with the workload; exiling it to `infrastructure/` would scatter the workload for no resilience gain). SOPS material under `infrastructure/` (Flux `ntfy-auth`, VM receiver secrets) needs no exception — bootstrap-plane per ADR-032. ESO remains the app norm everywhere else; this carve-out is scoped to the ntfy workload plus the two alerting-plane Secrets, not a precedent for general app secrets.

**ESO/seed disposition:** DELETE `flux-operator/base/security/external-secret-ntfy.yaml` (stale twice over: never synced live, and its `remoteRef.key secret/data/k8s/ntfy` + property `auth_header` match nothing seeded); REMOVE the `bao-seed-all:116-123` ntfy stanza outright (the `admin_password` seed has no consumer under declarative T2c provisioning — nothing genuinely non-alerting needs it).

## Consequences
### Positive
- Single end-to-end record of the pipeline: producers, transport, auth, secrets plane, seed — today scattered across five files and two parked scopes.
- Unblocks the parked work both tracks excluded, with its own review instead of scope-creep into `fix/ntfy`.
- Forces the ADR-029 contradiction to resolve by decision (accept A or B with criteria), not by continued silent violation.

### Negative
- Until accepted, alerting traffic stays anonymous against a `deny-all` server — the delivery risk window remains open (mitigation is the `fix/ntfy` track's auth work, which must assume SOPS-shaped credentials: secret by reference, never values in Git).
- Option A keeps two secret workflows (SOPS for alerting, OpenBao for everything else) — the exact trade-off ADR-029 already accepted.
- Option B, if taken without meeting its evidence bar, re-introduces the circular dependency by fiat; the acceptance review is the gate.

### Neutral
- SOPS Age key custody and rotation runbook are unchanged by this ADR; they belong to the migration worktree (Option A) or stay as-is (Option B).
- Ntfy application fixes (ports, policy, persistence, Gateway route) proceed independently under `fix/ntfy` regardless of option.

## Related ADRs
- ADR-029 (SOPS over ESO/OpenBao for Alerting): the contradicted authority; acceptance picked A — this ADR is its implementation companion.
- ADR-032 (Flux SOPS Strategy): the mechanism Option A builds on.
- ADR-051 / ADR-060 / ADR-063 (observability lanes + selectors): producer-side context; unchanged.
- ADR-062 (Loki log engine): `server.yaml` log-format context; unchanged.
- ADR-047 (4-bucket taxonomy): attachment bucket `athanor-vault`; unchanged.
