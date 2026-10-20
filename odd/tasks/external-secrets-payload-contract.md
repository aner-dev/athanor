# ODD Spec: ExternalSecret payload contract — shape in git, material in OpenBao

**Route:** gentle-orchestrator in a dedicated worktree — branch `feat/secrets-payload-contract`, worktree dir `homelab.feat-secrets-payload-contract`, base = `main` HEAD as committed with this file. `fix/` is rejected for this work: `docs/conventions/branch-worktree-naming.md:24-25` maps `fix/` to a bug fix of *existing* behaviour, while this adds a capability plus a written standard. Parallel-safe: owns `odd/tasks/external-secrets-payload-contract.md`, `docs/adr/086-*`, `docs/conventions/external-secrets-contract.md`, `docs/conventions/path-registry.md` (one row), `docs/guides/homelab-secret-management.md` (new section only), `tofu/openbao/**`, `mise/tasks/cluster/bao-*`, `mise.toml` (bao tasks wiring only), `scripts/validate-secrets-contract.sh`, `scripts/check-secrets-audit.sh`, `.forgejo/workflows/pr-gate.yaml` (one step), `apps/*/base/security/external-secret*.yaml`, `infrastructure/controllers/**/security/external-secret*.yaml`, `tests/secrets/**`. Zero overlap with `fix/openbao-transit`, `refine/mise-tasks`, `docs/agent-tooling-hygiene`, `feat/ntfy` (which claims ADR-085).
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
| **K1 shape** (the contract) | paths, properties, generators, **rotation class**, targets, keys | **git, one file, reviewable** |
| **K2 material** | the values | **OpenBao only** |
| **K3 projection** | `ExternalSecret` manifests | git, derived from K1 |

(K1/K2/K3 are the three concerns; `C1` below is the unrelated *task* that would enable the write path. Do not conflate them.)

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

## Documentation deliverables (S5)

Every standard this track adopts must exist as a document with a stated owner, not as code behaviour. The full set:

| Artifact | Role | Task |
| :--- | :--- | :--- |
| `docs/adr/086-secret-payload-contract.md` (Status/Accepted, Context, Decision, Consequences, Related ADRs) | normative decision | A1 |
| ADR-018 status → `**Superseded by:** ADR-086 (Secret payload contract)` + append `## Related ADRs` | lifecycle per ADR-053 §2 | A1 |
| ADR-048 status → `**Superseded by:** ADR-086 (Secret payload contract)` + append `## Related ADRs` | lifecycle per ADR-053 §2 | A1 |
| ADR-035 keeps `Accepted`; append `## Related ADRs` recording the *partial* supersession of its path family only (ADR-078 §5 precedent) | lifecycle per ADR-053 §2 | A1 |
| `docs/adr/INDEX.md`: new 086 row, 018/048 status cells, 035 note, and any status tally it carries | registration | A1 |
| `docs/conventions/external-secrets-contract.md` — contract schema, naming vocabulary, key form, property spelling, placement, generators, `external:` env names, rotation fields, verification | normative convention | A2 |
| `secrets/contract.yaml` — machine-readable, no values | the contract itself | A2 |
| `docs/conventions/path-registry.md` — replace the `ExternalSecret naming — _undocumented_ — Debt` row; fix the stale `Vault secret paths` row (still cites ADR-007 `apps/<app>/<env>`) | ADR-073 registry | A2 |
| `docs/guides/homelab-secret-management.md` — new §8 "Payload contract", **and correct §1/§3 which still claim "Tofu creates the secret in OpenBao"** (false since `workloads_roles.tf` was deleted) | operator guide | D1 |
| `docs/conventions/naming-decisions-log.md` — superseded banner on the 2026-02-24 section (dead `external-secret.io` group, retired path) pointing at the convention | historical log | D1 |
| `docs/conventions/deployment-intent.md` — one required onboarding step (declare contract entry → converge → validate manifest) | closes the bypass path | D2 |
| `AGENTS.md` — one line under `### Other References` pointing at the convention (the only AGENTS.md touch in this track) | binding discoverability | D2 |
| `infrastructure/controllers/core/security/external-secrets/README.md` — one pointer line | local discoverability | D2 |
| `docs/til/` — key-form trap + generator-regeneration trap | non-obvious learnings | D1 |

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
| A1 | ADR-086 "Secret payload contract": three-concern model, rejection of SOPS payloads, naming vocabulary, mount-relative key form, rotation-class table, write-identity rule; plus the full ADR-053 lifecycle mechanics on 018/048/035 and the INDEX | S3, S5, S6, S9, S11, S12 | inline (owner-reviewed decision) | `docs(adr): add the secret payload contract record` |
| A2 | `docs/conventions/external-secrets-contract.md` + first `secrets/contract.yaml` for the 7 live records (with `rotationClass`/`rotationOwner` on every property) + the two `path-registry.md` rows | S5, S9, S10, S11 | delegated (contract + doc) | `docs(secrets): document the payload contract and register it` |
| A3 | `mise/tasks/cluster/bao-converge`: contract-driven, only-missing, declared generators, `--rotate` explicit, no hardcoded credentials; replaces the hand-written body of `bao-seed-all` (alias kept) | S1, S2, S10 | delegated (writer + tests) | `feat(secrets): converge OpenBao payloads from the contract` |
| A4 | `mise/tasks/cluster/bao-audit`: read-only compare contract ↔ KV key names ↔ rendered manifests; checks naming vocabulary, mount-relative key form, snake_case properties, orphan reachability, store existence; reports every `rotation: none`; exit non-zero on drift; names only | S2, S9, S10, S11 | delegated (writer + tests) | `feat(secrets): add the read-only payload audit` |
| A5 | Reconcile manifests to the contract: adopt or delete the 3 orphans, fix `SecretStore` refs, adopt the 3 cluster-only resources into git, rename targets into the closed vocabulary, collapse `api-token`/`token` to `api_token`, fix the `linkding` parent-path refs, rewrite every `key:` to mount-relative form | S9, S12 | delegated (writer) | `fix(secrets): align ExternalSecrets with the payload contract` |
| A6 | Remove the dead declarative payload path so it stops masquerading as the standard: `tofu/openbao/base/kvv2_secrets_generator.tf`, the `app_secrets` variables in base and production, their wiring in `production/main.tf`, and the commented `TF_VAR_app_secrets`/token block in `mise.toml`; record in ADR-086 the precondition for ever restoring it (remote encrypted state + a decided material source) | S1, S9 | delegated (writer) | `refactor(openbao): remove the unwired app_secrets payload path` |
| B1 | CI guard `scripts/validate-secrets-contract.sh` + one `pr-gate.yaml` step + scheduled in-cluster audit (Flux `CronJob`) with ntfy alert, so drift cannot return silently | S6, S9 | delegated (writer) | `ci(secrets): gate the payload contract and audit drift daily` |
| C1 | **Design landed in A1/A2; no privilege granted.** When the S11 trigger fires: exact-path write policy per rotating property, dual (blue/green) paths, pinned rotation cadence, `checkAndSet` on. Explicitly *not* `PushSecret` + `Password` with default `refreshInterval` | S3, S11 | inline decision, then delegated | `feat(secrets): enable rotation for <payload>` (only when triggered) |
| D1 | Guide and history closure: new §8 in `docs/guides/homelab-secret-management.md` **plus the §1/§3 "Tofu creates the secret" correction**, the `naming-decisions-log.md` superseded banner, and the two TILs (key-form trap, generator-regeneration trap) | S5, S9, S6, S11 | delegated (docs) | `docs(secrets): close the payload-contract documentation` |
| D2 | Discoverability so the standard is binding, not advisory: one `AGENTS.md` reference line, the `deployment-intent.md` onboarding step, and the ESO controller README pointer | S5, S9 | delegated (docs) | `docs(conventions): make the payload contract discoverable` |

## Task detail

**A1 — the ADR is the gate.** No implementation lands before it. Content: the K1/K2/K3 model; the rejection of the SOPS payload store with its four reasons; the closed naming vocabulary and `metadata.name == spec.target.name`; mount-relative keys as the single spelling; the rotation-class table; the write-identity rule (exact paths, no wildcard write, `data/` + `metadata/` both required); the precondition for restoring a Tofu payload path (A6); and the supersession targets.

Lifecycle mechanics, exactly as ADR-053 §2 and §5 require it: (1) the new record declares `- **Supersedes:** ADR-018 (Title), ADR-048 (Title)` and records the ADR-035 **partial** supersession in its Decision prose — the ADR-078 §5 precedent, which the INDEX note then carries (ADR-053's status vocabulary has no "partially superseded" value, so the partiality lives in prose, never in a fabricated status); (2) ADR-018 and ADR-048 get **only** their status line changed to `**Superseded by:** ADR-086 (Secret payload contract)` — Context/Decision/Consequences stay untouched — plus an appended `## Related ADRs`; (3) ADR-035 keeps `Accepted` and receives only an appended `## Related ADRs` naming ADR-086, its surviving rule (split by responsibility) and the superseded family, mirroring how ADR-078 handled ADR-077 §5; (4) `docs/adr/INDEX.md` gains the 086 row in the Security/Secrets domain, updates the 018 and 048 status cells and the 035 note, and keeps any status tally consistent; (5) bidirectional: each superseded record links forward, ADR-086 links back. Number 086 is used because 085 is claimed by `feat/ntfy` — re-verify at A1 time that 086 is still free.

**A2 — contract shape.** One file, no values. Per entry: `namespace`, `path` (mount-relative), `properties[]` with `generator` (`random:hex32`, `random:b64-32`, `external:ENV_NAME`, `human-ceremony`, `preserve`) and `rotationClass`/`rotationOwner`, `target.secretName`, `target.keys{}` property→Secret-key, `responsibility` (from the vocabulary), `consumers[]`, `notes`. Two rules the doc must state explicitly: (a) **`target.keys` is case-independent of the property** — the KV property stays `snake_case` while the Secret key keeps whatever the consumer needs (`RUNNER_UUID` is the live precedent), and the audit must not flag that difference; (b) `external:` generators name the exact env var, reusing existing ceremony names where one exists (`DESEC_API_TOKEN`), sourced through `mise [env] _.file = .env` and covered by the existing `redactions` list.

**A3 — converge semantics.** Create missing records; add missing properties (read-modify-write, full-set put, names and lengths only in logs); never rotate silently (`--rotate <path>.<prop>` only, with the blue/green step documented); refuse `external:` generators with an unset env var (today's DESEC behaviour, generalized); refuse to write a property whose contract entry has no `rotationClass`; exit non-zero on anything it cannot satisfy.

**A4 — audit semantics.** Three-way comparison plus: reachability from a `kustomization.yaml`; `secretStoreRef` existence; target-Secret key coverage; canonical key form; naming vocabulary; snake_case properties; rotation coverage report. Names/paths only. `--live` needs a token; without it, audit runs on rendered manifests + contract (CI-safe).

**B1 — scheduled audit.** Flux-managed `CronJob` in `external-secrets` running the read-only audit with an ntfy alert on drift. Without it the contract decays the first time someone edits by hand.

**C1 — trigger, not calendar.** Do not enable the push reconcilers or grant a write policy until the audit reports a `generated` payload with `rotationOwner: unset`. When it fires, implement per-class: provider API + `converge --rotate` for external tokens (most likely the first real case), and only for genuinely internal random secrets consider `PushSecret`, with pinned cadence, dual paths and `checkAndSet`.

**A6 — remove the dead path, do not leave it as a decoy.** `tofu/openbao/base/kvv2_secrets_generator.tf` plus `variable "app_secrets"` in `tofu/openbao/base/variables.tf:6` and `tofu/openbao/production/variables.tf:13`, the `app_secrets` argument in `production/main.tf:11`, and the commented `TF_VAR_openbao_token`/`TF_VAR_app_secrets` block in `mise.toml`. Before deleting, confirm no live resource depends on the generator (`tofu -chdir=tofu/openbao/production plan` must show no destroy of any `vault_kv_secret_v2` that exists in state); if state does hold such a resource, stop and report instead of deleting. The ADR records the precondition for reinstating it: a remote encrypted state backend **and** a decided material source.

**D2 — discoverability.** A standard that lives only in `docs/conventions/` gets bypassed at the next app onboarding. So: one line in `AGENTS.md` under `### Other References`; one required step in `docs/conventions/deployment-intent.md` (declare the contract entry, run converge, then land manifests that the audit accepts); one pointer in `infrastructure/controllers/core/security/external-secrets/README.md`. This is the only `AGENTS.md` edit in the track — exactly one line, no restructuring.

## Acceptance criteria

- `secrets/contract.yaml` is the only place a property name is spelled.
- `mise run bao:audit` exits 0 on the reconciled cluster and non-zero on: missing record, misspelled property, orphaned manifest, non-existent store, non-canonical key form, out-of-vocabulary target name, or a `generated` payload with no `rotationOwner`.
- `mise run bao:converge` adds what is missing without rotating anything and refuses unattended `external:` credentials.
- Every `ExternalSecret` in git is reachable from a `kustomization.yaml`; the three cluster-only resources are in git; the OpenBao backup `CronJob` finds its `rustfs-credentials` in a git-only rebuild.
- No secret value in git, chat, commits, logs or memory; scripts log names and lengths only.
- S6 answered in writing: the docs state the standard, its verification, and its limits (single-node; provider-side rotation remains a ceremony; the write path is design-only until triggered).
- `scripts/check-adr.sh` PASS; INDEX updated; ADR-018 no longer `Proposed`-and-unreferenced; ADR-048 defects closed by supersession.
- ADR lifecycle verified mechanically: ADR-086 declares `Supersedes` for 018/048 and the partial supersession of ADR-035; 018/048 show `**Superseded by:** ADR-086` and an appended `## Related ADRs`; 035 still `Accepted` with the forward link; INDEX status cells and tally agree with the files.
- The standard is reachable from the three entry points a future contributor actually reads: `AGENTS.md` References, `deployment-intent.md` onboarding, and the ESO controller README.
- `target.keys` may differ in case from the KV property (`RUNNER_UUID` vs `runner_uuid`) and the audit accepts it.
- `tofu/openbao` contains no `app_secrets`/`vault_kv_secret_v2` remnant, and `tofu plan` showed no destroy before removal.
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
- **L6** (verbatim, user): "ok, perfecto. Entonces todo el plan tiene las decisiones y ordenes de refactor que mencionaste en esta request? con las que estoy totalmente de acuerdo! Tambien la documentaicon y estnadares? o eso falta? recordá que todos los estandares y conventions tienen que estar documetados, asi como la nueva ADR que decis y el update del 'state' de la anterior. Estas listo para commitear el ODD y pasarme el prompt de execution para ese worker en el 'fix/eso' worktree? (o el nombre que recomiendes)"
- **D5** (decision, 2026-10-19, answers L6): documentation is a first-class deliverable, not a by-product — the exhaustive artifact list lives in "Documentation deliverables (S5)", split across A1 (ADR + lifecycle + INDEX), A2 (convention + contract + registry), D1 (guide, history, TILs) and D2 (discoverability). The §1/§3 "Tofu creates the secret in OpenBao" claim in the existing guide is false and is corrected rather than left contradicting the contract.
- **D6** (decision, 2026-10-19, answers L6): branch `feat/secrets-payload-contract`, worktree `homelab.feat-secrets-payload-contract`. `fix/eso` is rejected because `fix/` is reserved for defects in existing behaviour (`docs/conventions/branch-worktree-naming.md:24-25`) and the branch-name GATE job enforces the closed prefix set; a `/fix-eso` slug would also mislabel a capability change as a bug fix in the PR label mapping.
- **E3** (evidence, 2026-10-19, upstream): `generators/v1/password/password.go:34-43`; `pkg/controllers/pushsecret/pushsecret_controller.go:547-557`; `providers/v1/vault/client_push.go:59-60,73-110,128-135`; `providers/v1/vault/client_get.go:288-320`; KV rotation guidance and blue/green pattern per HashiCorp docs (URLs in D2).
- **F1** (fix round, 2026-10-19): the read-only review of `8cc0254..f669617` found the engineering sound and required exactly three changes. M-1: ADR-086's "single owner" claim is now enforced — the audit escalates an uncontracted `ExternalSecret` and a contract payload without a manifest to ERROR unless the id is named in the new bounded allowlist `secrets/contract-allowlist.yaml`; the five known gaps are seeded there. Engram is not callable in this session, so the topic mirror is pending: local progress is authoritative.
- **F2** (fix round, 2026-10-19): the audit proves contract<->manifest and contract<->live; it never resolves a consumer `secretKeyRef` against the target Secret, and the docs implied otherwise. The consumer-side limit is now explicit in the convention (§9, §11) and the guide (§8), with the two known unreconciled instances recorded by name and key name only: `victoriametrics-metrics` (the VM backup CronJob reads `S3_ACCESS_KEY` and `S3_SECRET_KEY`, which the ExternalSecret does not project) and `velero-s3` (only `token`, the shape mismatch ADR-082 records). The path's `<namespace>` is the owner namespace, not the consuming one; `preserve` properties are recovered by restore, not converge.
- **F3** (fix round, 2026-10-19): the stale TODO in `cert-manager/base/security/kustomization.yaml` is reworded — `./external-secret.yaml` provides the deSEC API token (Secret `cert-manager-secrets`, key `api-token`), and the public/DNS-01 path stays commented because the deSEC webhook is not wired; the blocker and its owner (`odd/tasks/desec-io-integration.md`, U1/U2) are now in the file. `certificates/certificate-public.yaml` and `production/desec-webhook/*` are untouched: the desec track owns them.
- **Mirror:** Engram topic `odd/external-secrets-payload-contract/tasks` — synced from this document after the D2 commit; see `## Progress`.

## Progress

Executed inline in the mandated order A1 → A2 → A3 → A4 → A5 → A6 → B1 → D1 → D2 on
`feat/secrets-payload-contract`. **Delegation fallback, recorded per the mandate:** the subagent
runtime refused every launch (`Insufficient account funds`), so the coordinator executed each task
in the worktree and kept the evidence below.

| Task | Commit | Outcome and evidence |
| :--- | :--- | :--- |
| A1 | `a34bf1c` | ADR-086 Added; ADR-018/048 → `Superseded by: ADR-086` + `## Related ADRs`; ADR-035 keeps `Accepted` with the partial-supersession note; INDEX row + status cells. `check-adr.sh` PASS (6/6). |
| A2 | `6d5140f` | `docs/conventions/external-secrets-contract.md` (11 sections) + `secrets/contract.yaml` (13 payload entries over 7 KV records, no values) + both `path-registry.md` rows. |
| A3 | `933b0cb` | `mise/tasks/cluster/bao-converge`: additive, contract-driven, `--rotate` explicit, `external:` refused when unset. `tests/secrets/converge.sh` 38 assertions PASS. |
| A4 | `44d5fc3` | `mise/tasks/cluster/bao-audit`: read-only three-way compare (naming, key form, store, reachability, target-key coverage, rotation), names only. `tests/secrets/audit.sh` 32 assertions PASS; `--live` recorded RED before reconciliation. |
| A5 | `0765611` | Three orphan manifest groups resolved (two deleted, one adopted), three cluster-only resources added to git, targets renamed into the vocabulary (`api_token` collapsed, `forgejo-config` adopted), every `key:` mount-relative. `kustomize build` green per touched path. |
| A6 | `a92bcb4` | `kvv2_secrets_generator.tf`, both `app_secrets` variables, the `production/main.tf` wiring and the commented `TF_VAR_*` block removed. No `terraform.tfstate` under `tofu/openbao` → no state resource to destroy. |
| B1 | `c1c2c28` | `scripts/validate-secrets-contract.sh` + one `pr-gate.yaml` step + daily `payload-audit` CronJob with an ntfy alert, plus the CNP ingress/egress for the audit pod. `tests/secrets/run.sh` PASS (converge 38, audit 32, live 18); `validate-secrets-contract.sh` PASS. |
| D1 | `98a5665` | Guide §8 added and the §1/§3 "Tofu creates the secret" claims corrected; `naming-decisions-log.md` banner; two TILs (property-vs-key form, generator-vs-rotation) registered in the index. `check-adr.sh` PASS; `check-label-taxonomy.sh` PASS. |
| D2 | `8e69556` | One `AGENTS.md` line (1 insertion, no restructuring), one required onboarding step in `deployment-intent.md`, one pointer in the ESO controller README. |

### Verification state at close

- `bash tests/secrets/run.sh` PASS (converge 38, audit 32, live 18 assertions).
- `bash scripts/validate-secrets-contract.sh` PASS — offline audit `0 error(s), 5 warning(s)`.
- `scripts/validate-kustomize.sh`: `PASS 133 | FAIL 8 | SKIP 3`; the 8 failures are the same pre-existing ones as the branch point (keda ×3, trust-manager, velero ×2, cert-manager root, infrastructure root).
- `scripts/validate-kubeconform.sh`: `PASS overlays: 130 | FAIL overlays: 3`, the same pre-existing failures (`linkding` base/production CNPG `retentionPolicy`, `agent-observer` ClusterRole `spec`).
- `check-adr.sh` PASS (6/6, 85 ADR files); `check-label-taxonomy.sh` PASS.
- `kustomize build`: 28 distinct kustomizations touched across the track, **0 build failures**.
- `mise run bao:audit` (offline): exit 0, `0 error(s), 5 warning(s)`.
- `bash mise/tasks/cluster/bao-converge` against `BAO_ADDR=http://127.0.0.1:18200`: exit 1 with `ERROR external: k8s/cert-manager/desec.api_token needs environment variable DESEC_API_TOKEN, which is unset`. The script plans every record before writing, so this refusal wrote nothing — the intended guard.
- `mise run bao:audit --live` (via `bash mise/tasks/cluster/bao-audit --live`, because `mise [env]` overrides `BAO_ADDR`): exit 1, `3 error(s), 0 warning(s)`; the RED is exactly the operator-supplied properties converge refuses to invent (`desec.api_token`, `forgejo-runner.runner_uuid`, `forgejo-runner.runner_token`), with 4 `live-extra` and 5 `rotation-none` INFO lines.
- **Pending, not claimed:** the post-change `ExternalSecret` observation. `kubectl get externalsecrets -A` still shows the 12 pre-change objects (old target names) all `Ready=True`, because this branch is not merged and Flux has not reconciled it; ESO 2.10 here exposes only the `Ready` condition. The post-change manifests are proven by `kustomize build`, `kubeconform` and the static audit only.
- **Pending, operator action:** run `mise run bao:converge` with `DESEC_API_TOKEN`, `FORGEJO_RUNNER_UUID` and `FORGEJO_RUNNER_TOKEN` set, then `mise run bao:audit --live` should reach 0 errors. The old alias properties (`api-token`, `token`, `RUNNER_UUID`, `RUNNER_TOKEN`) stay as `live-extra` INFO by design: converge is additive and never deletes.

### Fix round — bounded fix after the read-only review of `8cc0254..f669617`

The review reproduced every claimed check and required three changes. This
section records them; the fix round is bounded to exactly those three.

| Fix | Subject | Commit | Evidence |
| :--- | :--- | :--- | :--- |
| M-1 | `fix(secrets): fail the gate on uncontracted ExternalSecrets` | `93fcdf5` | `secrets/contract-allowlist.yaml` seeds the five known gaps (bounded, named, no wildcards); `bao-audit` escalates `unknown-manifest` / `missing-manifest` to ERROR outside the allowlist and exits non-zero; `tests/secrets/audit.sh` 38 assertions PASS. |
| M-2, m-3, m-4 | `docs(secrets): document consumer-side key coverage limits` | `9283652` | The convention states that the path's `<namespace>` is the owner namespace (with the `openbao` / `k8s/rustfs/rustfs` exception), that consumer `secretKeyRef` coverage is out of scope, and that `preserve` properties are recovered by restore, not converge; the guide lists the two known unreconciled consumers and the full label set with the 0/1/2 exit codes. |
| m-2 | `docs(cert-manager): restate the public-certificate blocker` | this commit | The stale TODO in `cert-manager/base/security/kustomization.yaml` is reworded to the actual blocker (the deSEC DNS-01 webhook) and cites `odd/tasks/desec-io-integration.md`; `certificate-public.yaml` stays commented and `production/desec-webhook/*` is untouched (owned by the deSEC track). |

### Open items (outside the delivered scope)

- Four `ExternalSecret` objects still have no contract entry: `atuin/atuin-secrets`, `linkding/linkding-secrets`, `grafana/grafana-admin`, `velero/velero-s3`; `headplane/headplane-cookie` is declared but has no manifest. After the fix round they are named in `secrets/contract-allowlist.yaml`, so the audit still reports them as `WARN unknown-manifest` / `WARN missing-manifest` — but a gap that is NOT on that list is now an `ERROR` that fails the gate.
- `metrics-backup` still references `S3_ACCESS_KEY`/`S3_SECRET_KEY`, which `victoriametrics-metrics` no longer provides (pre-existing).
- C1 (write policy / push reconcilers) stays undelivered by design: its trigger is a `generated` payload with no `rotationOwner`, and the contract currently declares none.

### Post-fix verification correction

Independent re-verification of the fix round reproduced every check (tests
38/38/18, gate PASS, kustomize 133/8/3 with the identical pre-existing failure
set, clean tree) and found three documentation claims that did not match the
tool. Corrected in `docs(secrets): correct allowlist, exit-code and label claims`
(docs-only, no behavior change):

- the convention claimed the audit fails once an allowlist entry goes stale;
  it does not — stale entries are silent. The text now says so, and stale-entry
  detection is a follow-up;
- `bao-audit` exits `1`, not `2`, on an unreadable or invalid contract or
  allowlist (`contract-schema`, `allowlist-schema`); exit `2` is reserved for a
  malformed argument;
- the label table presented 8 of the 22 emitted labels as the full set. It is
  now scoped to the coverage labels, with `live-unavailable`, `contract-schema`
  and `allowlist-schema` added, plus a pointer to the authoritative
  `grep -oE '(error|warn|info) [a-z-]+' mise/tasks/cluster/bao-audit`.

Follow-ups recorded, not delivered here: stale allowlist entry detection (needs
used-entry tracking plus fixture updates, because the suites run with partial
manifests), and issue IDs instead of a task-file path as the allowlist
`tracking` value once this track closes.
