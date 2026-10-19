# ODD Spec: ExternalSecret payload contract — shape in git, material in OpenBao

**Route:** gentle-orchestrator in a dedicated worktree (branch `feat/secrets-payload-contract`, base = `main` HEAD as committed with this file). Parallel-safe: owns `odd/tasks/external-secrets-payload-contract.md`, `docs/adr/086-*`, `docs/conventions/external-secrets-contract.md`, `docs/conventions/path-registry.md` (one row), `docs/guides/homelab-secret-management.md` (new section only), `tofu/openbao/**`, `mise/tasks/cluster/bao-*`, `mise.toml` (bao tasks wiring only), `scripts/validate-secrets-contract.sh`, `scripts/check-secrets-audit.sh`, `.forgejo/workflows/pr-gate.yaml` (one step), `apps/*/base/security/external-secret*.yaml`, `infrastructure/controllers/**/security/external-secret*.yaml`, `tests/secrets/**`. Zero overlap with `fix/openbao-transit`, `refine/mise-tasks`, `docs/agent-tooling-hygiene`, `feat/ntfy` (which claims ADR-085).
**Authorized by:** user 2026-10-19 (spec S4/S5: "es la elegida y te autorizo a crear el odd/tasks"; S11: prepay rotation support; S12: naming/path/syntax decisions delegated to the orchestrator). **No privilege is granted by this authorization** — see C1.
**TDD:** enabled for the converge/audit logic (A3/A4), fixture-driven, no cluster and no secret values: `tests/secrets/fixtures/` holds a fake contract, fake `bao list`/`bao kv get` outputs and fake rendered manifests; runner is `bash tests/secrets/run.sh`. Disabled for docs and YAML reconciliation (ordinary checks: `kustomize build`, `kubeconform -strict`, `check-adr.sh`, ESO condition by effect).
**Delivery strategy:** forecast > 400 authored lines → `ask-on-risk` with `feature-branch-chain`: PR1 = ADR + convention + contract file (A1–A2); PR2 = converge + audit + tests (A3–A4); PR3 = reconciliation + CI guard + scheduled audit (A5–B1); PR4 = documentation closure (D1). Slice boundaries recorded here as commits land.
**Non-goals:** no secret values in git, chat, commits or memory at any step; no SOPS payload store (rejected, see ADR-086); no redesign of OpenBao topology/Raft/unseal (owned by `fix/openbao-transit` and ADR-033/039/059); no per-namespace OpenBao policy split (reverted in `d94dc95`, reopened only by a future ADR); no `wt switch/merge/remove` or `git worktree`; the human provides the worktree.

## Objective

Give the OpenBao↔ESO integration exactly one machine-readable **contract** in git that declares every secret payload's shape (namespace, KVv2 path, property names, generator, rotation class, target Secret and keys), and make converge, audit and verification derive from it — so drift is detected mechanically instead of discovered by incident, while the material keeps living only in OpenBao.

## Problem (audited 2026-10-19, read-only)

The contract (which paths/properties/manifests must exist) is **triplicated with no owner**: the `bao-seed-all` bash script, the `ExternalSecret` manifests, and the live KV. Evidence:

- **P1 — the seed script is not the source of live state.** Live KV has 7 records across 6 namespaces (`cert-manager`, `forgejo`, `forgejo-runner`, `headplane`, `rustfs`, `victoriametrics`); `mise/tasks/cluster/bao-seed-all` writes 14. Eight script paths do not exist live (`atuin/atuin`, `linkding/linkding`, `ntfy/ntfy`, `flux-system/{gitops,flux,receiver,forgejo}`, `velero/velero`), so the script never produced this KV.
- **P2 — key-level drift on the records it does overlap.** `k8s/cert-manager/desec` live carries `api-token,token`; the script writes `api_token` (neither form). `k8s/forgejo/forgejo` live has 9 keys; the script writes 6, missing `metrics_token`, `s3_access_key`, `s3_secret_key`. `k8s/headplane/headplane` (`cookie_secret`) exists live and is not in the script at all — by design per ADR-078.
- **P3 — the declarative Tofu payload path was never wired.** `tofu/openbao/base/variables.tf:6` declares `app_secrets`; `kvv2_secrets_generator.tf` iterates it, but no `.tfvars`/`mise [env]` ever supplies `TF_VAR_app_secrets` (`git log -S'app_secrets' -- mise.toml '*.tfvars'` is empty), so it provisions zero records. ADR-048's "deterministic OpenTofu generator" cites `workloads_roles.tf`, moved to staging in `d94dc95` and deleted in `c842c6d`. ADR-048 is also truncated and has no Consequences.
- **P4 — manifests the contract cannot see.** Orphans: `infrastructure/controllers/core/system/flux-operator/base/kustomization.yaml` comments out `- security` (4 ES never reconcile); `flux-operator/base/observability/provider-api/external-secret.yaml` is unlisted; `cert-manager/production/kustomization.yaml` never includes `desec-webhook/`. Cluster-only resources with no git owner: `cert-manager/desec-api-credentials`, `forgejo/forgejo-sensitive-config`, `openbao/rustfs-credentials` (mounted by `openbao-cronjob-scheduled-backup.yaml:50`, so a git-only rebuild silently loses OpenBao backups).
- **P5 — silent key-form regression.** Store `path: "secret"` + keys spelled `secret/data/k8s/...` are tolerated only because ESO strips mount and `data/` (`providers/v1/vault/client_get.go`, `buildPath`). The one key corrected to mount-relative (`3d7213c`) was reverted in an unrelated bump (`2f9a805`), and nothing signalled it. No standard names the canonical spelling.
- **P6 — the ADR layer contradicts itself.** ADR-018 (`Proposed`, not binding) mandates `<app>-secrets`; `docs/conventions/naming-decisions-log.md` mandates `<APP>-env-secret` (dead API group `external-secret.io/v1beta1`, retired path `apps/production/linkding`); reality uses six different targets for one app. ADR-035 (`rustfs/credentials/<app>-backup`) is unenforceable: the ESO policy only grants `k8s/*`.

## Decision frame applied (option 3, incremental)

| Concern | Content | Home |
| :--- | :--- | :--- |
| C1 contract | paths, properties, generators, **rotation class**, targets, keys | **git, one file, reviewable** |
| C2 material | the values | **OpenBao only** |
| C3 projection | `ExternalSecret` manifests | git, derived from C1 |

Rejected: SOPS-encrypted payloads through `mise [env]` into `TF_VAR_app_secrets`. It puts material in git (today `apps/` has zero sops files, per ADR-078), turns the age key into one key for every app secret, and lands values in the local unencrypted `terraform.tfstate` (no remote backend exists) while `vault_kv_secret_v2` (`delete_all_versions = true`) rewrites every record on each apply. SOPS stays for operator-supplied bootstrap/external credentials (ADR-032) plus the ADR-029 exception. Rule: **SOPS for what the operator receives; OpenBao for what the system generates.**

## Rotation readiness — D2 answer (S11)

S11 asks to prepay the infrastructure for a credential that rotates itself. The upstream evidence says that is the right instinct and the wrong mechanism:

- KV engines have **no built-in rotation**; the value changes only when something writes it (`developer.hashicorp.com/vault/tutorials/get-started/understand-static-dynamic-secrets`).
- ESO's `Password` generator **produces a new value on every call** — no persistence (`generators/v1/password/password.go:34-43`). Referenced from an `ExternalSecret`, it regenerates each `refreshInterval`; referenced from a `PushSecret`, the controller regenerates each reconcile and `updatePolicy: IfNotExists` only gates *creation*, not updates (`pkg/controllers/pushsecret/pushsecret_controller.go:547-557`, `providers/v1/vault/client_push.go:73-110`).
- `PushSecret` has no dual-credential support: one `remoteRef` per entry (`apis/externalsecrets/v1alpha1/pushsecret_types.go`), while overlap rotation needs two paths (`developer.hashicorp.com/well-architected-framework/secure-systems/secrets/rotate-secrets`).
- A write identity needs `create`/`update`/`read` on `data/` **and** `metadata/` (`providers/v1/vault/client_push.go:59-60,128-135`).

So enabling it today would not buy rotation; it would buy **hourly credential churn** plus a broad write identity. Therefore: **prepay the design, not the privilege.** Every payload declares its rotation class in the contract from day one, the audit reports every `rotation: none` payload, and the trivially satisfiable part (certificates) is already automatic.

| Class | Owner today | Mechanism when it must rotate | Uses a write identity? |
| :--- | :--- | :--- | :--- |
| TLS certificates | `cert-manager` | in-place renewal + Reloader (already live) | no |
| CNPG DB roles | `cloudnative-pg` | `DatabaseRole` password update + ESO read | no (OpenBao not in path) |
| External provider tokens (deSEC, Forgejo PAT, RustFS keys) | human ceremony | provider API → converge `--rotate` with blue/green paths | no (operator token) or exact-path writer |
| Internal random shared secrets | converge | converge `--rotate`, optionally PushSecret+`Password` with pinned rotation only | yes — exact paths only, never `k8s/*` |

**Follow-up trigger (explicit, not a note in prose).** C1 opens when the contract contains a payload whose `rotationClass` is `generated` and `rotationOwner` is unset. That condition is machine-checkable, so the future need surfaces as a failing audit instead of being remembered. The reserve is cheap because the schema field exists before the privilege does.

## Final standards adopted (S12 — orchestrator decision)

**Naming (supersedes ADR-018, retires the stale `naming-decisions-log.md` entry).** One `ExternalSecret` per responsibility; `metadata.name` equals `spec.target.name`; the name is `<app>-<responsibility>` where responsibility comes from a closed vocabulary: `secrets` (default bundle), `db`, `admin`, `metrics`, `backup`, `config`, `s3`, `runner`, `cookie`. Rationale: the live cluster already splits by responsibility (6 targets for `forgejo`), so a single-bundle rule is contradicted by its own implementation; and a closed vocabulary is enforceable by the audit, unlike a free-form suffix.

**Path and key form (supersedes ADR-048, amends ADR-035's path family only).**
- Canonical `remoteRef.key` and canonical storage hierarchy are the **same mount-relative string**: `k8s/<namespace>/<app>[/<component>]`.
- `secret/data/...` and `secret/metadata/...` are **API-level forms**, used only in OpenTofu policies and in commands; never in `remoteRef.key`. HashiCorp's own CLI docs discourage the path-like syntax, and ESO documents `key: foo` with `path: secret`.
- Property names are `snake_case`, single spelling, no aliases (`api_token`, never `api-token`/`token` side by side).
- ADR-035's split-by-responsibility rule survives; its `rustfs/credentials/<app>-backup` family is superseded by `k8s/<ns>/<component>`.

**Authority model.** OpenBao holds material; git holds shape; `mise run` is the only writer path for the operator, so no hand-typed `bao kv` is needed for shape changes (S2/S10).

## Specs

- **S1** (verbatim): "creo que mise estaba pensado para remplazar .tfvars con su [env] para fetchear los secrets del environemnt y/o mise/tasks/bao-seed-all cubría todo inicialmente, todos los payloads. Quiza eso deba ser revisado, la payload injection en si."
- **S2** (verbatim): "Como PREFERENCIA PERSONAL preferiría el approach mas automatico y manejable through code, asi evitarme 'bao kv' commands manual, pero vos decis si eso es necesario y/o recomendado."
- **S3** (verbatim): "aunque paguemos write-policy y habilitar el reconciler, la opcion 3 parece ser la mas logica y poderosa de todas; estas de acuerdo?"
- **S4** (verbatim): "Si es así, es la elegida y te autorizo a crear el odd/tasks para aplicarla en otro worktree."
- **S5** (verbatim): "Obviamente esto tiene que incluir la documentacion correspondiente."
- **S6** (verbatim): "Lograríámos con esta implementacion un contrato estandar y best practice a largo plazo en lo que se refiere a secret management y secret payloads?"
- **S7** (verbatim): "no me importa el "ahora", no estoy apurado por tener esto resuelto en 5 minutos."
- **S8** (verbatim, original authorization): "'external-secrets-operator' necesita un fix/ worktree aparte y plan ODD, estoy casi seguro."
- **S9** derived from S6+S7: the outcome must be a *stated* standard (naming, path form, property spelling, placement, rotation class, verification) that a new app can follow without reading this audit.
- **S10** derived from S2: the operator must never need a hand-typed `bao kv` to add, change or verify a payload. Human-only steps are limited to satisfying `external:` generators and provider-side rotation APIs.
- **S11** (verbatim): "pero no es obvio que en algun momento voy a encesitar una credencial que rote sola? si algo que en el corto plazo va a pasar seguramente, encuentro razonable configurar la infra para soportarla ahora ... O sino dejar en la documentaicon un 'follow-up' cuando se encuentre esa necesidad. Solo que nose si va a ser una "aguja en un pajar""
- **S12** (verbatim): "todas las decisiones granulares de estandares con respecto a paths, topologia, sintaxis, etc, son tuyas. Fetchea internet por best practices, analizá, y dame la reocmendacion final."

## Tasks

| ID | Task | Specs | Route | Commit |
| :--- | :--- | :--- | :--- | :--- |
| A1 | ADR-086 "Secret payload contract": adopts the three-concern model, supersedes ADR-018 and ADR-048, amends ADR-035's path family, records the naming vocabulary, the mount-relative key form, the rotation-class table and the write-identity rule (exact paths, never `k8s/*`) | S3, S5, S6, S9, S11, S12 | inline (owner-reviewed decision) | `docs(adr): add the secret payload contract record` |
| A2 | `docs/conventions/external-secrets-contract.md` + first `secrets/contract.yaml` for the 7 live records (with `rotationClass`/`rotationOwner` on every property) + one `path-registry.md` row | S5, S9, S10, S11 | delegated (contract + doc) | `docs(secrets): document the payload contract and register it` |
| A3 | `mise/tasks/cluster/bao-converge`: contract-driven, only-missing, declared generators, `--rotate` explicit, no hardcoded credentials; replaces the hand-written body of `bao-seed-all` (alias kept) | S1, S2, S10 | delegated (writer + tests) | `feat(secrets): converge OpenBao payloads from the contract` |
| A4 | `mise/tasks/cluster/bao-audit`: read-only compare contract ↔ KV key names ↔ rendered manifests; checks naming vocabulary, mount-relative key form, snake_case properties, orphan reachability, store existence; reports every `rotation: none`; exit non-zero on drift; names only | S2, S9, S10, S11 | delegated (writer + tests) | `feat(secrets): add the read-only payload audit` |
| A5 | Reconcile manifests to the contract: adopt or delete the 3 orphans, fix `SecretStore` refs, adopt the 3 cluster-only resources into git, rename targets into the closed vocabulary, collapse `api-token`/`token` to `api_token`, fix the `linkding` parent-path refs | S9, S12 | delegated (writer) | `fix(secrets): align ExternalSecrets with the payload contract` |
| B1 | CI guard `scripts/validate-secrets-contract.sh` + one `pr-gate.yaml` step + scheduled in-cluster audit (Flux `CronJob`) with ntfy alert, so drift cannot return silently | S6, S9 | delegated (writer) | `ci(secrets): gate the payload contract and audit drift daily` |
| C1 | **Design landed in A1/A2; no privilege granted.** When the S11 trigger fires: exact-path write policy per rotating property, dual (blue/green) paths, pinned rotation cadence, `checkAndSet` on. Explicitly *not* `PushSecret` + `Password` with default `refreshInterval` | S3, S11 | inline decision, then delegated | `feat(secrets): enable rotation for <payload>` (only when triggered) |
| D1 | Documentation closure: new section in `docs/guides/homelab-secret-management.md` (standard, verification, known limits), ADR-048 defects closed by supersession, ADR-018 status flipped, ADR-035 amended, stale `naming-decisions-log.md` entry corrected, TIL for the key-form trap and the generator-regeneration trap | S5, S9, S6, S11 | delegated (docs) | `docs(secrets): close the payload-contract documentation` |

## Task detail

**A1 — the ADR is the gate.** No implementation lands before it. It must carry: the C1/C2/C3 model; the rejection of the SOPS payload store with its four reasons; the closed naming vocabulary and `metadata.name == spec.target.name`; mount-relative keys as the single spelling; the rotation-class table; the write-identity rule (exact paths, no wildcard write, `data/` + `metadata/` both required); and the explicit supersession targets (ADR-018, ADR-048, ADR-035 path family).

**A2 — contract shape.** One file, no values. Per entry: `namespace`, `path` (mount-relative), `properties[]` with `generator` (`random:hex32`, `random:b64-32`, `external:ENV_NAME`, `human-ceremony`, `preserve`) and `rotationClass`/`rotationOwner`, `target.secretName`, `target.keys{}` property→Secret-key, `responsibility` (from the vocabulary), `consumers[]`, `notes`. The contract is the only place a property is spelled; converge and audit both derive from it.

**A3 — converge semantics.** Create missing records; add missing properties (read-modify-write, full-set put, names and lengths only in logs); never rotate silently (`--rotate <path>.<prop>` only, with the blue/green step documented); refuse `external:` generators with an unset env var (today's DESEC behaviour, generalized); refuse to write a property whose contract entry has no `rotationClass`; exit non-zero on anything it cannot satisfy.

**A4 — audit semantics.** Three-way comparison plus: reachability from a `kustomization.yaml`; `secretStoreRef` existence; target-Secret key coverage; canonical key form; naming vocabulary; snake_case properties; rotation coverage report. Names/paths only. `--live` needs a token; without it, audit runs on rendered manifests + contract (CI-safe).

**B1 — scheduled audit.** Flux-managed `CronJob` in `external-secrets` running the read-only audit with an ntfy alert on drift. Without it the contract decays the first time someone edits by hand.

**C1 — trigger, not calendar.** Do not enable the push reconcilers or grant a write policy until the audit reports a `generated` payload with `rotationOwner: unset`. When it fires, implement per-class: provider API + `converge --rotate` for external tokens (most likely the first real case), and only for genuinely internal random secrets consider `PushSecret`, with pinned cadence, dual paths and `checkAndSet`.

## Acceptance criteria

- `secrets/contract.yaml` is the only place a property name is spelled.
- `mise run bao:audit` exits 0 on the reconciled cluster and non-zero on: missing record, misspelled property, orphaned manifest, non-existent store, non-canonical key form, out-of-vocabulary target name, or a `generated` payload with no `rotationOwner`.
- `mise run bao:converge` adds what is missing without rotating anything and refuses unattended `external:` credentials.
- Every `ExternalSecret` in git is reachable from a `kustomization.yaml`; the three cluster-only resources are in git; the OpenBao backup `CronJob` finds its `rustfs-credentials` in a git-only rebuild.
- No secret value in git, chat, commits, logs or memory; scripts log names and lengths only.
- S6 answered in writing: the docs state the standard, its verification, and its limits (single-node; provider-side rotation remains a ceremony; the write path is design-only until triggered).
- `scripts/check-adr.sh` PASS; INDEX updated; ADR-018 no longer `Proposed`-and-unreferenced; ADR-048 defects closed by supersession.
- `kustomize build` green per touched path; `validate-kustomize.sh` and `validate-kubeconform.sh` PASS; affected `ExternalSecret` observed `Ready/SecretSynced`.

## Applicable checks

- `bash tests/secrets/run.sh` (fixture-driven, no cluster, no values).
- `mise run bao:audit --live` (names only) after reconciliation; pre-change run recorded as RED.
- `kustomize build` for `apps/*/base`, `infrastructure/controllers/core/**`, `infrastructure/controllers/extended/**`.
- `scripts/validate-kustomize.sh`, `scripts/validate-kubeconform.sh`, `scripts/check-adr.sh`, `scripts/check-label-taxonomy.sh`.
- `kubectl get externalsecrets -A` → every deployed entry `Ready=True`/`SecretSynced`; `clustersecretstores` → `Valid`.

## Constraints

- Never read or print a value; KV inspection is `bao list` / `jq 'keys'` / length probes only.
- Converge is additive; rotation is explicit, logged and user-approved.
- Do not resurrect the Tofu declarative payload path without a remote encrypted state backend (ADR-086 records this precondition).
- Keep the bootstrap/alerting boundary (ADR-032, ADR-029, ADR-078): ESO never delivers the unseal token.
- Repo-facing artifacts in English.

## Delegation mandate

Coordinator synthesizes; scouts return `path:line` evidence only — no edits before evidence. Workers receive the task ID and specs by reference (`Spec: odd/tasks/external-secrets-payload-contract.md, A3, S1-S2-S10`), read until `## Log`, and report which `S#` they covered. Without subagents, execute inline in order and record the fallback.

## Log

- **L1** (verbatim, user): "'external-secrets-operator' necesita un fix/ worktree aparte y plan ODD, estoy casi seguro. Asi que hace un read-only explore para averiguar eso. Hay documentacion del secrets management openbao+external-secrets-operator? hay estandares que deben seguirse al crear un ExternalSecret? es mise/tasks/bao-seed-all optima o habría que cambiarla? la documentaciaon tiene que responder esas preguntas y mas, conventions, quiza ADRs nuevas o revisar viejas, etc. Explore para averiguar si 'eso' necesita un plan ODD y porqué y de qué"
- **L2** (verbatim, user): "creo que mise estaba pensado para remplazar .tfvars con su [env] para fetchear los secrets del environemnt y/o mise/tasks/bao-seed-all cubría todo inicialmente, todos los payloads. Quiza eso deba ser revisado, la payload injection en si."
- **L3** (verbatim, user): "E: no me importa el "ahora", no estoy apurado por tener esto resuelto en 5 minutos. Me gustaria que analizes las 3 opciones enfocado en el long-term y potential of usage. CUal seria la opcion mas profesional y optima? deberiamos usar una sops file con los payload y mise [env]? porque? entre 1, 2 y 3, cual recomendarias segun ese sesgo y porque?"
- **L4** (verbatim, user): "aunque paguemos write-policy y habilitar el reconciler, la opcion 3 parece ser la mas logica y poderosa de todas; estas de acuerdo? Si es así, es la elegida y te autorizo a crear el odd/tasks para aplicarla en otro worktree. Obviamente esto tiene que incluir la documentacion correspondiente."
- **L5** (verbatim, user): "A: pero no es obvio que en algun momento voy a encesitar una credencial que rote sola? si algo que en el corto plazo va a pasar seguramente, encuentro razonable configurar la infra para soportarla ahora; nose si estas de acuerdo. O sino dejar en la documentaicon un 'follow-up' cuando se encuentre esa necesidad. Solo que nose si va a ser una "aguja en un pajar" para ese future hypothetical case scenario. B: 1: (<app>-secrets), hace mucho tiempo que no racionalizo ese estandar, no tengo probelma en migrar y/o superpedearla con una NUEVA ADR... 2: lo mismo; todas las decisiones granulares de estandares con respecto a paths, topologia, sintaxis, etc, son tuyas. Fetchea internet por best practices, analizá, y dame la reocmendacion final. Si hay que cambiar el approach, se hace sin problema."
- **D1** (decision, 2026-10-19): option 3 accepted as the architecture. The write path (C1) is authorized in principle but not delivered: it stays off until the S11 trigger fires, because it buys no rotation capability today and adds a broad write identity.
- **D2** (decision, 2026-10-19, answers S11): rotation preparedness is paid in the *schema* (`rotationClass`/`rotationOwner` on every property, audit reports `rotation: none`, machine-checkable trigger), not in privilege. Upstream evidence: KV has no rotation engine; ESO `Password` regenerates per reconcile; `IfNotExists` gates creation only; `PushSecret` has no dual-credential support; the Vault write path needs `data/` + `metadata/` capabilities. Enabling it now would produce hourly churn, not rotation. Per-class owners recorded in the "Rotation readiness" table.
- **D3** (decision, 2026-10-19, answers S12 naming): supersede ADR-018 with one rule — `metadata.name == spec.target.name == <app>-<responsibility>`, responsibility from the closed vocabulary `secrets|db|admin|metrics|backup|config|s3|runner|cookie`. Reason: the live cluster already splits by responsibility (6 targets for `forgejo`), so a single-bundle rule is contradicted by its own implementation; a closed vocabulary is machine-checkable.
- **D4** (decision, 2026-10-19, answers S12 path/topology/syntax): mount-relative `k8s/<ns>/<app>[/<component>]` is the single spelling for both `remoteRef.key` and the storage hierarchy; `secret/data/...` and `secret/metadata/...` are API-level forms reserved for OpenTofu policies and CLI commands. Properties are `snake_case`, one spelling, no aliases. ADR-035's split-by-responsibility rule survives; its `rustfs/credentials/<app>-backup` family is superseded. ADR-048 is superseded (it stated the API form as the manifest key, is truncated, and cites a deleted generator). Write identities, if ever granted, list exact paths — never `k8s/*`.
- **E1** (evidence, 2026-10-19, read-only): live KV enumeration and key-name matrix (7 records, 6 namespaces; `desec` = `api-token,token`; `forgejo` = 9 keys; `headplane` present and unseeded), 12 `ExternalSecret` deployed all `Ready/SecretSynced`, `ClusterSecretStore openbao-store` `Valid`, zero `SecretStore` objects, 3 cluster-only resources, 3 orphan manifest groups, and the `3d7213c → 2f9a805` key-form revert. No value read (`bao list` + `jq 'keys'` only).
- **E2** (evidence, 2026-10-19): `git log -S'app_secrets' -- mise.toml '*.tfvars'` empty; `workloads_roles.tf` deleted in `c842c6d`; ESO chart 2.10.0 with both push reconcilers disabled; Tofu has no remote backend (local `terraform.tfstate`).
- **E3** (evidence, 2026-10-19, upstream): `generators/v1/password/password.go:34-43`; `pkg/controllers/pushsecret/pushsecret_controller.go:547-557`; `providers/v1/vault/client_push.go:59-60,73-110,128-135`; `providers/v1/vault/client_get.go:288-320`; KV rotation guidance and blue/green pattern per HashiCorp docs (URLs in D2).
- **Mirror:** Engram mirror `odd/external-secrets-payload-contract/tasks` pending — no memory tool available in this session; this document is authoritative until resynced.
