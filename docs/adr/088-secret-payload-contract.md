# ADR-088: Secret Payload Contract

- **Status:** Accepted
- **Date:** 2026-10-19
- **Deciders:** Aner
- **Technical Domain:** Security, Secrets Management, GitOps
- **Supersedes:** ADR-018 (Standardized Naming and Scoping for ExternalSecrets), ADR-048 (Kubernetes Namespace Isolation Standard for OpenBao KVv2 Paths)

## Context

The OpenBao → External Secrets Operator (ESO) integration declares the same payload three times, with no single owner:

1. the `bao-seed-all` script,
2. the `ExternalSecret` manifests,
3. the live KV records.

The three disagree. The script writes 14 records; the live KV holds 7 records across 6 namespaces. On the records they share, the key names diverge (`api-token,token` live vs `api_token` in the script; 9 live Forgejo keys vs 6 scripted). The declarative Tofu payload path was never wired: `app_secrets` has no supplier in any `.tfvars` or `mise [env]`, so it provisions zero records. Manifests that the contract cannot see still exist: an entire `security/` directory is commented out, one `ExternalSecret` is unlisted, and three resources have no git owner. Key form silently regressed once (`3d7213c` → `2f9a805`) because no standard named the canonical spelling. The ADR layer contradicts itself: ADR-018 (`Proposed`) mandates `<app>-secrets`, the naming log mandates `<APP>-env-secret`, and the cluster uses six targets for one application.

The missing artifact is a machine-readable statement of **shape** that can be reviewed, converged and audited. Secret **material** must stay in OpenBao.

## Decision

### 1. Three concerns, three homes

| Concern | Content | Home |
| :--- | :--- | :--- |
| **K1 shape** | namespace, path, property names, generator, rotation class, target Secret and keys | **git**: `contracts/contract.yaml`, one file |
| **K2 material** | the values | **OpenBao only** |
| **K3 projection** | `ExternalSecret` manifests | git, derived from K1 |

`contracts/contract.yaml` is the normative shape. `docs/conventions/external-secrets-contract.md` defines its schema and the rules below. Converge (`mise run bao:converge`) and audit (`mise run bao:audit`) read the contract; neither owns a private copy of the shape.

### 2. Naming

One `ExternalSecret` per responsibility. `metadata.name`, `spec.target.name` and the contract's `target.secretName` are the same string:

```
<app>-<responsibility>
```

`responsibility` is a closed vocabulary: `secrets`, `db`, `admin`, `metrics`, `backup`, `config`, `s3`, `runner`, `cookie`. The `ExternalSecret` lives in the namespace of the workload it serves. This supersedes ADR-018's single-bundle rule and retires the stale `<APP>-env-secret` entry in `docs/conventions/naming-decisions-log.md`.

The live cluster already splits by responsibility (six targets for Forgejo). A rule that contradicts its own implementation cannot be enforced; a closed vocabulary can.

### 3. Path and key form

The canonical `remoteRef.key` and the canonical storage hierarchy are the **same mount-relative string**:

```
k8s/<namespace>/<app>[/<component>]
```

`secret/data/...` and `secret/metadata/...` are API-level forms. They are used only in OpenTofu policies and in commands; they are never written into `remoteRef.key`. ESO strips the mount and the `data/` segment when both are present, which is why the wrong spelling was tolerated silently.

Property names are `snake_case`, one spelling, no aliases (`api_token`, never `api-token` and `token` side by side).

This supersedes ADR-048. ADR-035's split-by-responsibility rule survives; its `rustfs/credentials/<app>-backup` path family is superseded by `k8s/<ns>/<component>`.

### 4. Rotation classes

KV engines have no built-in rotation. A value changes only when something writes it. Every contract property therefore declares its rotation class and owner from day one:

| Class | Owner today | Mechanism when it must rotate | Write identity? |
| :--- | :--- | :--- | :--- |
| `certificate` | `cert-manager` | in-place renewal + Reloader | no |
| `database` | `cloudnative-pg` | `DatabaseRole` update + ESO read | no |
| `external` | the provider / operator | provider API, then `converge --rotate` with a blue/green path | no, or an exact-path writer |
| `generated` | `converge` | `converge --rotate`, optionally a pinned `PushSecret` | yes, exact paths only |
| `none` | nobody | static value; reported by the audit | no |

`rotationOwner` is mandatory when `rotationClass` is `generated`. The audit fails on a generated payload without an owner. This condition is the machine-checkable trigger for any future write path: the need surfaces as a failing audit instead of a remembered intention.

Converge is additive. It creates missing records and adds missing properties by read-modify-write of the full record. It never rotates silently; rotation is only `converge --rotate <path>.<property>`.

### 5. Write identity rule

No write identity is granted by this ADR. If one is ever granted:

- it lists exact paths, never `k8s/*`;
- it carries `create`/`update`/`read` on both `data/` and `metadata/`, because the Vault write path needs both;
- it is scoped to the property being rotated, not to the application.

`PushSecret` plus a `Password` generator is explicitly rejected as a default: the generator produces a new value on every call, `updatePolicy: IfNotExists` gates creation only, and a single `remoteRef` cannot express a blue/green pair.

### 6. Rejection of a SOPS payload store

SOPS-encrypted payloads delivered through `mise [env]` into `TF_VAR_app_secrets` are rejected because they would:

1. put material in git (today `apps/` contains zero SOPS payload files, per ADR-078);
2. turn one age key into the key for every application secret;
3. write values into the local, unencrypted `terraform.tfstate` (no remote backend exists);
4. rewrite every record on each apply, because `vault_kv_secret_v2` sets `delete_all_versions = true`.

The boundary stays: **SOPS for what the operator receives; OpenBao for what the system generates** (ADR-032, ADR-029 exception).

### 7. Tofu payload path precondition

The unwired `app_secrets` path is removed. It may be restored only when **both** hold:

1. a remote, encrypted state backend exists;
2. a material source has been decided, and it is not a git payload store.

Until then, `mise run bao:converge` is the only writer path for the operator.

Removal was verified against this checkout: no `.tfstate` exists under
`tofu/openbao`, and no `.tfvars` or `mise [env]` entry supplies `app_secrets`,
so no `vault_kv_secret_v2` resource exists in state to destroy.

## Consequences

### Positive

- Drift between contract, KV and manifests becomes a failing audit instead of an incident.
- A new application can follow one documented rule instead of inferring a convention from six live examples.
- Rotation readiness is paid in the schema, before the privilege exists.
- The three orphaned manifest groups and the three cluster-only resources have a visible owner.

### Negative / Trade-offs

- The first converge may need operator-supplied `external:` values; it refuses to invent them.
- Renaming a target Secret changes the name a workload consumes; consumers must move in the same change.
- The contract is another file to maintain. That cost is paid only when a payload is added, which is exactly when the shape must be decided.
- The audit observes names, not values. It cannot prove that a value is correct, only that the declared shape exists.

## Related ADRs

- **Supersedes:** [ADR-018](018-standardized-naming-convention-for-external-secrets-kinds.md) (naming and scoping), [ADR-048](048-openbao-secrets-path-standardization.md) (KVv2 path standard).
- **Partially supersedes:** [ADR-035](035-rustfs-s3-credentials-kvv2-path-standardization.md) — its split-by-responsibility rule survives; its `rustfs/credentials/<app>-backup` path family is superseded by `k8s/<ns>/<component>`.
- **Constrained by:** [ADR-032](032-flux-sops-secret-management-and-decryption-strategy.md) (SOPS boundary), [ADR-029](029-sops-over-eso-openbao-for-alerting-path-observability.md) (exception), [ADR-073](073-path-standardization-family.md) (path registry), [ADR-078](078-headplane-cookie-secret-eso.md) (app-secret norm).
- **Related:** [ADR-033](033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md), [ADR-039](039-openbao-raft-storage-architectural-change.md), [ADR-047](047-rustfs-s3-buckets-naming-convention.md).

## References

- ESO `Vault` provider path construction: `providers/v1/vault/client_get.go` (`buildPath`).
- ESO `Password` generator: `generators/v1/password/password.go`.
- ESO `PushSecret` controller and Vault push client: `pkg/controllers/pushsecret/pushsecret_controller.go`, `providers/v1/vault/client_push.go`.
- HashiCorp, KV static secrets and rotation: <https://developer.hashicorp.com/vault/tutorials/get-started/understand-static-dynamic-secrets>
- HashiCorp, blue/green credential rotation: <https://developer.hashicorp.com/well-architected-framework/secure-systems/secrets/rotate-secrets>
