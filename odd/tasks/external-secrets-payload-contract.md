# ODD Spec: ExternalSecret payload contract — shape in git, material in OpenBao

**Route:** gentle-orchestrator in a dedicated worktree (branch `feat/secrets-payload-contract`, base = `main` HEAD as committed with this file). Parallel-safe: owns `odd/tasks/external-secrets-payload-contract.md`, `docs/adr/086-*`, `docs/conventions/external-secrets-contract.md`, `docs/conventions/path-registry.md` (one row), `docs/guides/homelab-secret-management.md` (new section only), `tofu/openbao/**`, `mise/tasks/cluster/bao-*`, `mise.toml` (bao tasks wiring only), `scripts/validate-secrets-contract.sh`, `scripts/check-secrets-audit.sh`, `.forgejo/workflows/pr-gate.yaml` (one step), `apps/*/base/security/external-secret*.yaml`, `infrastructure/controllers/**/security/external-secret*.yaml`, `tests/secrets/**`. Zero overlap with `fix/openbao-transit`, `refine/mise-tasks`, `docs/agent-tooling-hygiene`, `feat/ntfy` (which claims ADR-085).
**Authorized by:** user 2026-10-19 ("es la elegida y te autorizo a crear el odd/tasks para aplicarla en otro worktree", spec S4/S5). Write-path (Phase C) is authorized in principle (S3) but gated by its own task and ADR clause — see D-note.
**TDD:** enabled for the converge/audit logic (S-A3/S-A4), fixture-driven, no cluster and no secret values: `tests/secrets/fixtures/` holds a fake contract, fake `bao list`/`bao kv get` outputs and fake rendered manifests; runner is `bash tests/secrets/run.sh`. Disabled for docs and YAML reconciliation (ordinary checks: `kustomize build`, `kubeconform -strict`, `check-adr.sh`, ESO condition by effect).
**Delivery strategy:** forecast > 400 authored lines → `ask-on-risk` with `feature-branch-chain`: PR1 = ADR + convention + contract file (A1–A2); PR2 = converge + audit + tests (A3–A4); PR3 = reconciliation + CI guard + scheduled audit (A5–B1); PR4 = documentation closure (D1). Slice boundaries recorded here as commits land.
**Non-goals:** no secret values in git, chat, commits or memory at any step; no SOPS payload store (rejected, see ADR); no redesign of OpenBao topology/Raft/unseal (owned by `fix/openbao-transit` and ADR-033/039/059); no per-namespace OpenBao policy split (reverted in `d94dc95`; out of scope unless a new ADR reopens it); no `wt switch/merge/remove` or `git worktree`; the human provides the worktree.

## Objective

Give the OpenBao↔ESO integration exactly one machine-readable **contract** in git that declares every secret payload's shape (namespace, KVv2 path, property names, generator, target Secret and keys), and make converge, audit and verification derive from it — so drift is detected mechanically instead of discovered by incident, while the material keeps living only in OpenBao.

## Problem (audited 2026-10-19, read-only)

The contract (which paths/properties/manifests must exist) is **triplicated with no owner**: the `bao-seed-all` bash script, the `ExternalSecret` manifests, and the live KV. Evidence:

- **P1 — the seed script is not the source of live state.** Live KV has 7 records across 6 namespaces (`cert-manager`, `forgejo`, `forgejo-runner`, `headplane`, `rustfs`, `victoriametrics`); `mise/tasks/cluster/bao-seed-all` writes 14. Eight script paths do not exist live (`atuin/atuin`, `linkding/linkding`, `ntfy/ntfy`, `flux-system/{gitops,flux,receiver,forgejo}`, `velero/velero`), so the script never produced this KV.
- **P2 — key-level drift on the records it does overlap.** `k8s/cert-manager/desec` live carries `api-token,token`; the script writes `api_token` (neither form). `k8s/forgejo/forgejo` live has 9 keys; the script writes 6, missing `metrics_token`, `s3_access_key`, `s3_secret_key`. `k8s/headplane/headplane` (`cookie_secret`) exists live and is not in the script at all — by design per ADR-078.
- **P3 — the declarative Tofu payload path was never wired.** `tofu/openbao/base/variables.tf:6` declares `app_secrets`; `kvv2_secrets_generator.tf` iterates it, but no `.tfvars`/`mise [env]` ever supplies `TF_VAR_app_secrets` (`git log -S'app_secrets' -- mise.toml '*.tfvars'` is empty), so it provisions zero records. ADR-048's "deterministic OpenTofu generator" cites `workloads_roles.tf`, moved to staging in `d94dc95` and deleted in `c842c6d`. ADR-048 is also truncated and has no Consequences.
- **P4 — manifests the contract cannot see.** Orphans: `infrastructure/controllers/core/system/flux-operator/base/kustomization.yaml` comments out `- security` (4 ES never reconcile); `flux-operator/base/observability/provider-api/external-secret.yaml` is unlisted; `cert-manager/production/kustomization.yaml` never includes `desec-webhook/` (3 files, and its ES references a `SecretStore` that does not exist in the cluster). Cluster-only resources with no git owner: `cert-manager/desec-api-credentials`, `forgejo/forgejo-sensitive-config`, `openbao/rustfs-credentials` (mounted by `infrastructure/controllers/core/security/openbao/base/storage/openbao-cronjob-scheduled-backup.yaml:50`, so a git-only rebuild silently loses OpenBao backups).
- **P5 — silent key-form regression.** `ClusterSecretStore` sets `path: "secret"`, so ESO strips the mount and `data/` from the remote key (`providers/v1/vault/client_get.go`, `buildPath`): both `k8s/<ns>/<app>` and `secret/data/k8s/<ns>/<app>` resolve. The only key corrected to mount-relative form (`3d7213c`) was reverted in an unrelated bump (`2f9a805`), and nothing signalled it because both forms work. No standard names the canonical spelling.
- **P6 — the ADR layer contradicts itself.** ADR-018 (`Proposed`, not binding) mandates `<app>-secrets`; `docs/conventions/naming-decisions-log.md` mandates `<APP>-env-secret` (with a dead API group `external-secret.io/v1beta1` and a retired path `apps/production/linkding`); reality uses `forgejo-db-creds`, `linkding-secrets-bundle`, `desec-api-token`, `vm-auth-credentials`. ADR-035 (`rustfs/credentials/<app>-backup`) is unenforceable: the ESO policy only grants `k8s/*`, and reality uses `k8s/<ns>/...`.

## Decision frame applied (option 3, incremental)

Three separable concerns; only the first is broken:

| Concern | Content | Home |
| :--- | :--- | :--- |
| C1 contract | paths, properties, generators, targets, keys | **git, one file, reviewable** |
| C2 material | the values | **OpenBao only** |
| C3 projection | `ExternalSecret` manifests | git, derived from C1 |

Rejected: SOPS-encrypted payloads piped through `mise [env]` into `TF_VAR_app_secrets`. It would put material in git (today `apps/` has zero sops files, per ADR-078's census), turn the age key into a single key for every app secret, and land values in the local unencrypted `terraform.tfstate` (no remote backend exists) while `vault_kv_secret_v2` (`delete_all_versions = true`) rewrites every record on each apply. SOPS stays for operator-supplied bootstrap/external credentials (ADR-032), plus the ADR-029 alerting exception. Rule: **SOPS for what the operator receives; OpenBao for what the system generates.**

## Specs

- **S1** (verbatim): "creo que mise estaba pensado para remplazar .tfvars con su [env] para fetchear los secrets del environemnt y/o mise/tasks/bao-seed-all cubría todo inicialmente, todos los payloads. Quiza eso deba ser revisado, la payload injection en si."
- **S2** (verbatim): "Como PREFERENCIA PERSONAL preferiría el approach mas automatico y manejable through code, asi evitarme 'bao kv' commands manual, pero vos decis si eso es necesario y/o recomendado."
- **S3** (verbatim): "aunque paguemos write-policy y habilitar el reconciler, la opcion 3 parece ser la mas logica y poderosa de todas; estas de acuerdo?"
- **S4** (verbatim): "Si es así, es la elegida y te autorizo a crear el odd/tasks para aplicarla en otro worktree."
- **S5** (verbatim): "Obviamente esto tiene que incluir la documentacion correspondiente."
- **S6** (verbatim): "Lograríámos con esta implementacion un contrato estandar y best practice a largo plazo en lo que se refiere a secret management y secret payloads?"
- **S7** (verbatim): "no me importa el "ahora", no estoy apurado por tener esto resuelto en 5 minutos." → long-term reasoning wins over short-term convenience in every trade-off below.
- **S8** (verbatim, original authorization): "'external-secrets-operator' necesita un fix/ worktree aparte y plan ODD, estoy casi seguro."
- **S9** derived from S6+S7, non-negotiable: the outcome must be a *stated* standard (naming, path form, property spelling, placement, verification) that a new app can follow without reading this audit; anything left implicit is out of compliance by definition.
- **S10** derived from S2: the operator must never need a hand-typed `bao kv put/get` to add, change or verify a payload. Human-only steps are limited to supplying credentials the system cannot invent (deSEC token, Forgejo PAT, runner registration).

## Tasks

| ID | Task | Specs | Route | Commit |
| :--- | :--- | :--- | :--- | :--- |
| A1 | ADR-086 "Secret payload contract" (accept model, reject SOPS payloads, define read/write identity split, name rotation owner) + reserve number after checking open worktrees | S1, S3, S5, S6, S9 | inline (owner-reviewed decision) | `docs(adr): add the secret payload contract record` |
| A2 | `docs/conventions/external-secrets-contract.md` + first `secrets/contract.yaml` for the 7 live records + one `path-registry.md` row | S5, S9, S10 | delegated (contract + doc) | `docs(secrets): document the payload contract and register it` |
| A3 | `mise/tasks/cluster/bao-converge`: contract-driven, only-missing, declared generators, no hardcoded credentials, replaces the hand-written body of `bao-seed-all` (task alias kept) | S1, S2, S10 | delegated (writer + tests) | `feat(secrets): converge OpenBao payloads from the contract` |
| A4 | `mise/tasks/cluster/bao-audit`: read-only compare contract ↔ KV key names ↔ rendered manifests; exit non-zero on drift; prints names only | S2, S10, S9 | delegated (writer + tests) | `feat(secrets): add the read-only payload audit` |
| A5 | Reconcile manifests to the contract: adopt or delete the 3 orphans, fix `SecretStore` refs, adopt the 3 cluster-only resources into git, unify target names, settle `api-token`/`token` and the `linkding` parent-path refs | S9 | delegated (writer) | `fix(secrets): align ExternalSecrets with the payload contract` |
| B1 | CI guard `scripts/validate-secrets-contract.sh` + one `pr-gate.yaml` step + scheduled in-cluster audit (Flux `CronJob`) so drift cannot return silently | S6, S9 | delegated (writer) | `ci(secrets): gate the payload contract and audit drift daily` |
| C1 | **Gated**: write identity (`payload-provisioner` policy: `create/update` on `k8s/*`, never `delete`) + ESO push reconciler + `PushSecret`/`Password` for freely-rotatable credentials only. Requires A1's ADR clause and a named need; remains off by default | S3, S7 | inline decision, then delegated | `feat(secrets): enable the declared write path` (only if accepted) |
| D1 | Documentation closure: new section in `docs/guides/homelab-secret-management.md`, ADR-048 repair (truncation + phantom `workloads_roles.tf`), ADR-018 accept-or-supersede, ADR-035 ↔ 048 conflict resolution, stale `naming-decisions-log.md` entry corrected, TIL for the key-form trap | S5, S9, S6 | delegated (docs) | `docs(secrets): close the payload-contract documentation` |

## Task detail

**A1 — the ADR is the gate.** It must: name C1/C2/C3 and their homes; reject the SOPS payload store with the four reasons (material in git, age key blast radius, local plaintext tfstate, rewrite-on-apply); state the canonical remote-key spelling (recommendation: mount-relative `k8s/<ns>/<app>`, because it is the form ESO documents and the only one that survives a store-path change); name exactly one naming rule for `metadata.name` and `spec.target.name` (recommendation: ADR-018's `<app>-secrets` accepted, with `<app>-<backend>-secrets` for the hybrid case, and every existing outlier migrated or explicitly listed as grandfathered); name the rotation owner per generator class; state that ADR-035's S3 path family is superseded or amended to the `k8s/<ns>/...` hierarchy. No implementation lands before this commit.

**A2 — contract shape.** One file, no values. Per entry: `namespace`, `path` (mount-relative), `properties[]` with `generator` (`random:hex32`, `random:b64-32`, `external:ENV_NAME`, `human-ceremony`, `preserve`), `target.secretName`, `target.keys{}` mapping property→Secret key, `consumers[]` (manifest paths), and `notes`. The contract is the only place that spells a property; manifests and converge both derive from it.

**A3 — converge semantics.** Create missing records; add missing properties to existing records (full-set put, preserving existing values — read-modify-write with names only in logs); never rotate silently; never overwrite an existing property unless `--rotate <path>.<prop>` is passed explicitly; refuse `external:` generators with an unset environment variable (today's DESEC behaviour, generalized); exit non-zero on any record it cannot satisfy. `bao:seed-all` becomes an alias so no doc or muscle memory breaks.

**A4 — audit semantics.** Three-way comparison plus: orphan detection (manifest not reachable from any `kustomization.yaml`), `secretStoreRef` target existence, target-`Secret` key coverage, and canonical key form. Output is a table of names/paths only. `--live` requires a token; without it, audit runs against rendered manifests and the contract (CI-safe).

**B1 — scheduled audit.** A Flux-managed `CronJob` in `external-secrets` (or a Flux `Alert`) that runs the read-only audit and emits an ntfy alert on drift. Without this, the contract decays the first time someone edits a manifest by hand.

**C1 — deliberately last.** `PushSecret` is available (chart 2.10.0, CRDs installed) but both push reconcilers are explicitly disabled (`--enable-push-secret-reconciler=false`, `--enable-cluster-push-secret-reconciler=false`). Enabling them costs a write identity whose blast radius is every payload. Per S3 the cost is accepted *in principle*; per S2/S7 it must buy something concrete. Trigger to open C1: the first credential that should rotate without a human. Until then, converging with the operator's own token (today `bao:auth`, ceremony-gated) is the smaller surface.

## Acceptance criteria

- `secrets/contract.yaml` is the only place a property name is spelled; changing a property requires touching one file.
- `mise run bao:audit` exits 0 on the reconciled cluster and non-zero when any contract entry is missing, misspelled, orphaned, targeted at a non-existent store, or spelled in a non-canonical key form.
- `mise run bao:converge` adds what is missing without rotating anything, and refuses unattended external credentials.
- Every `ExternalSecret` in git is reachable from a `kustomization.yaml`; the three cluster-only resources are in git; the OpenBao backup `CronJob` finds its `rustfs-credentials` in a git-only rebuild.
- No secret value appears in git, chat, commits, logs or memory at any step; every script logs names and lengths only.
- S6 answered in writing: the docs state the standard, its verification, and its known limits (single-node, rotation ownership, external credentials remain human).
- `scripts/check-adr.sh` PASS; ADR index updated; ADR-048 defects closed; ADR-018 no longer `Proposed`-and-unreferenced.
- `kustomize build` green on every touched path; `scripts/validate-kustomize.sh` and `scripts/validate-kubeconform.sh` PASS; each affected `ExternalSecret` observed `Ready/SecretSynced` (condition by effect, never values).

## Applicable checks

- `bash tests/secrets/run.sh` (fixture-driven, no cluster, no values).
- `mise run bao:audit` against live (names only) after reconciliation; pre-change run recorded as RED evidence.
- `kustomize build` for `apps/*/base`, `infrastructure/controllers/core/**`, `infrastructure/controllers/extended/**`.
- `scripts/validate-kustomize.sh`, `scripts/validate-kubeconform.sh`, `scripts/check-adr.sh`, `scripts/check-label-taxonomy.sh`.
- `kubectl get externalsecrets -A` → every deployed entry `Ready=True`, reason `SecretSynced`; `kubectl get clustersecretstores` → `Valid`.

## Constraints

- Secrets hygiene: never read or print a value; KV inspection is `bao list` / `jq 'keys'` / length probes only. A value in a transcript is already leaked.
- Preserve current live state: converge must be additive; any rotation is an explicit, logged, user-approved ceremony.
- Do not resurrect the Tofu declarative payload path without a remote encrypted state backend; ADR-086 records that as the precondition.
- The bootstrap/alerting boundary (ADR-032, ADR-029, ADR-078) must stay intact: ESO never delivers the unseal token.
- Repo-facing artifacts in English.

## Delegation mandate

Coordinator synthesizes; scouts explore and return `path:line` evidence only — no edits before evidence. Coordinator writes ZERO edits before the parallel scouts return. Workers receive the task ID and specs by reference (`Spec: odd/tasks/external-secrets-payload-contract.md, A3, S1-S2-S10`), read until `## Log`, and report which `S#` they covered. Without subagents, execute inline in order and record the fallback.

## Log

- **L1** (verbatim, user): "'external-secrets-operator' necesita un fix/ worktree aparte y plan ODD, estoy casi seguro. Asi que hace un read-only explore para averiguar eso. Hay documentacion del secrets management openbao+external-secrets-operator? hay estandares que deben seguirse al crear un ExternalSecret? es mise/tasks/bao-seed-all optima o habría que cambiarla? la documentaciaon tiene que responder esas preguntas y mas, conventions, quiza ADRs nuevas o revisar viejas, etc. Explore para averiguar si 'eso' necesita un plan ODD y porqué y de qué"
- **L2** (verbatim, user): "creo que mise estaba pensado para remplazar .tfvars con su [env] para fetchear los secrets del environemnt y/o mise/tasks/bao-seed-all cubría todo inicialmente, todos los payloads. Quiza eso deba ser revisado, la payload injection en si. Luego de esto, necesitas algo mas de ifnromacion para leer los planes? no podes hacer 'bao kv' commands para inspeccionar lo que queres y necestias? ya hice port-forward ... Lo que vos tambien podrias hacer."
- **L3** (verbatim, user): "E: no me importa el "ahora", no estoy apurado por tener esto resuelto en 5 minutos. Me gustaria que analizes las 3 opciones enfocado en el long-term y potential of usage. CUal seria la opcion mas profesional y optima? deberiamos usar una sops file con los payload y mise [env]? porque? entre 1, 2 y 3, cual recomendarias segun ese sesgo y porque? Como PREFERENCIA PERSONAL preferiría el approach mas automatico y manejable through code, asi evitarme 'bao kv' commands manual, pero vos decis si eso es necesario y/o recomendado."
- **L4** (verbatim, user): "aunque paguemos write-policy y habilitar el reconciler, la opcion 3 parece ser la mas logica y poderosa de todas; estas de acuerdo? Si es así, es la elegida y te autorizo a crear el odd/tasks para aplicarla en otro worktree. Obviamente esto tiene que incluir la documentacion correspondiente. Lograríámos con esta implementacion un contrato estandar y best practice a largo plazo en lo que se refiere a secret management y secret payloads?"
- **D1** (decision, 2026-10-19): option 3 accepted as the architecture. Correction recorded: the write path (C1) is authorized *in principle* but not part of the default delivery — it stays off until a named need exists, because it buys nothing today and adds an identity that can write every payload. The contract/converge/audit core needs no new write identity.
- **E1** (evidence, 2026-10-19, read-only): live KV enumeration and key-name matrix (7 records, 6 namespaces; `desec` = `api-token,token`; `forgejo` = 9 keys; `headplane` present and unseeded), 12 `ExternalSecret` deployed all `Ready/SecretSynced`, `ClusterSecretStore openbao-store` `Valid`, zero `SecretStore` objects, 3 cluster-only resources, 3 orphan manifest groups, and the `3d7213c → 2f9a805` key-form revert. No secret value was read at any point (`bao list` + `jq 'keys'` only).
- **E2** (evidence, 2026-10-19): `git log -S'app_secrets' -- mise.toml '*.tfvars'` empty; `workloads_roles.tf` deleted in `c842c6d`; ESO chart 2.10.0 with both push reconcilers disabled; Tofu has no remote backend (local `terraform.tfstate`).
- **Mirror:** Engram mirror `odd/external-secrets-payload-contract/tasks` pending — no memory tool available in this session; local document is authoritative until resynced.
