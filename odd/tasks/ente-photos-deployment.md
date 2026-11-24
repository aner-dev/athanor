Objective: Primary ODD for deploying self-hosted Ente Photos in this homelab — Android-only clients, Tailnet-only exposure, encrypted blobs in `athanor-vault`; planning only, this document authors no manifest, HelmRelease, CNP, PVC, Kustomize file, secret or worktree.
Branch: `feat/ente-photos-deployment` from `forgejo/main` `02637694d65e10c45081ee193d6e57388026655f`. Delivery: this document is commit #1; no push or PR in this phase. Test runner: none (planning document); checks are ODD shape, verbatim quotes, S1–S5/T1–T7 coverage, `forgejo/main` + bucket invariants, no Apple-device artifact, exact commands recorded in Log L4.

Status: Active. Date: 2026-11-24.
Lane: none (T1 is read-only repo evidence; no cluster validation in this lane yet).
**Mirror:** Engram topic `odd/ente-photos-deployment/tasks`.

## Specs

**S1** — “creí que tu plan principal deberia ser crear el ODD de ente photos deployment! no deebrias hacer eso y que de la sesion de docs/guides/cloud-exit-data-export.md se encarge un sub-agente en paralelo? sería mejor! mas productividad!”
Acceptance: this file is the primary deployment ODD; the implementation session works from a feature worktree off `forgejo/main` only after that session is authorized — no branch exists yet and none is created here. `main` stays read-only; ADR-087 integrity (`scripts/check-base-integrity.sh --base forgejo/main --all` before any push) and signed commits (`git commit -S -s`, human author, no AI `Co-Authored-By`) apply when commits are later authorized. The parallel `docs/guides/cloud-exit-data-export.md` session is a separate document, `odd/tasks/cloud-exit-wipe.md`, with its own destructive/credential gates; it is not a deployment requirement. Syncthing is adjacent transport, explicitly OUT OF SCOPE for this deployment (curated in `docs/guides/syncthing-deployment.md`). Inputs read before authoring: `odd/tasks/ente-photos-homelab-integration.md` (through `## Log`), `docs/guides/ente-backup-strategy.md`, `docs/guides/ente-mobile-integration.md`, `docs/guides/ente-multi-user-setup.md`, `docs/guides/syncthing-deployment.md`.
Assumption (inherited from the curated docs, not a new user statement): family ≤5 accounts, Android devices only, RustFS available, Tailnet-only exposure.

**S2** — “NO voy a usar IOS, nunca mas, y no tengo ningun device apple/IOS.”
Acceptance: client work is Android-only. No Apple-device client, artifact, or recommendation is authored or advised in any task; the quoted sentence is the user's scope decision and the only place that wording appears.

**S3** — “interesante lo de backup, documentá deeply su backup strategy para entender ese detalle critico y que decision de diseño e implementacion tomamos para trabajarlo.”
Acceptance: backup is three pieces, not one — encrypted objects in `athanor-vault` (ADR-047:16, never `athanor-media`), Postgres base/WAL through Barman to `s3://athanor-backups/ente/` (ADR-047:15, 30d retention), and `museum.yaml` / `credentials.yaml` / custom config travelling with the deployment (GitOps refs, never values). CNPG `Cluster` with one instance and a dedicated WAL volume; Barman is the ONLY Postgres backup plane (no Velero per-DB copies or VolumeSnapshots of the same bytes). ESO/OpenBao secret refs only; ADR-052 two-layer S3 labels (namespace `athanor.io/s3-client: "true"`, pod `athanor.io/requires-s3: "true"` via operator `inheritedMetadata.labels`) sourced from the Kustomization as label SSOT (ADR-045). Record the `db.sslmode` decision; do not declare the backup production-ready until a documented restore drill pairs a DB PITR point with the matching `athanor-vault` object generation and proves a known photo decrypts with the owner's client-side master key.

**S4** — “crea una 'mobile-integration.md' de ente photos, El sistema no se pierde y vamos creando progresivamente una markdown file con el contexto curado y necesario y óptimo para esa interacción.”
Acceptance: rollout implements the curated client contract in `docs/guides/ente-mobile-integration.md`: the RustFS S3 endpoint for `athanor-vault` is reachable from Android clients as well as Museum (presigned URLs embed the endpoint; no `localhost:3200`), the app endpoint is verified from the phone (7 taps → developer settings) before sign-in or recovery, CORS `AllowedOrigins` and `Content-MD5` match the deployed Museum build, and `apps.*` config is reviewed. Exposure stays Tailnet-only with no public HTTPRoute.

**S5** — “crea una 'multi-user-setup.md' reference sobre ente photos, mismo approach de contexto curado y reference optima para futuras sesiones progresiva.”
Acceptance: onboarding follows `docs/guides/ente-multi-user-setup.md` — one self-hosted account per person with a compartment-unique credential (“Unique credential per identity, never reused across compartments”), each person's recovery key in their own KeePass entry (admin holds no copy), admin via `internal.admins` in `museum.yaml`, CLI only for quotas (`--storage` / `--expires` / `--no-limit`; the CLI cannot create accounts), registration disabled after onboarding, no hosted Family-plan prerequisite. No credential or recovery-key value enters git or chat.

## Tasks

| ID | S# | Route | Status | Evidence |
| --- | --- | --- | --- | --- |
| T1 | S1 | `deployment-intent` + `workload-decision-review` (read-only) | pending | WHAT verdict only: data class, exposure (Tailnet-only), chart vehicle, storage classes, secret shape; no manifests authored |
| T2 | S2/S3 | `helmrelease-baseline` / `app-template-workload` + `design-cilium-policy` in a feature worktree off `forgejo/main` | pending | Namespace + envelope; community Ente chart if vendored, else bjw-s `app-template`; `base/` vs `production/` overlays; labels only via Kustomization (ADR-045); CNP through Gates A/B/C; no public route |
| T3 | S3 | `storage` + `external-secrets-contract` / ESO-OpenBao + RustFS ADR-052 | pending | CNPG `Cluster` one instance + WAL volume, Barman 30d → `s3://athanor-backups/ente/` only; ESO refs only; RustFS `athanor-vault` S3 endpoint ready for Android clients; namespace + pod S3 labels (ADR-052) |
| T4 | S4 | rollout: HelmRelease values + `museum.yaml` config + `design-cilium-policy` | pending | HelmRelease/values applied; `museum.yaml` db/S3/apps config; endpoint reachable from phone before sign-in; CORS `AllowedOrigins` / `Content-MD5` aligned; Tailnet-only exposure |
| T5 | S5 | family onboarding: admin config + CLI quotas + per-person KeePass ceremony | pending | One account per person, compartment-unique credentials, own recovery key per person, `internal.admins`, CLI quotas, registration disabled after onboarding; no values in git |
| T6 | S3/S4 | verification: L1–L4 local checks + restore drill + client proof in workload plan | pending | `validate-kustomize` / `validate-kubeconform` / secrets-contract gates green; documented DB PITR + object-generation alignment drill; Android upload/recovery proof; workload-specific testing plan per `docs/guides/testing-and-validation.md` |
| T7 | S1 | ADR-087 base-integrity gate (pre-push, parent-owned) | pending | `scripts/check-base-integrity.sh --base forgejo/main --all` green before any push; no push/PR in this phase; signed commits only when commits are authorized |

## Log

**L1** — user request, verbatim: “creí que tu plan principal deberia ser crear el ODD de ente photos deployment! no deebrias hacer eso y que de la sesion de docs/guides/cloud-exit-data-export.md se encarge un sub-agente en paralelo? sería mejor! mas productividad!”

**L2** — decision: this document is the primary Ente Photos deployment ODD. The cloud-exit work is a separate parallel document, `odd/tasks/cloud-exit-wipe.md`, because destructive and credential work needs its own gates. The instruction that launched that parallel session was “dale, abri esa session y ejecuta todo de punta a punta.” — it applies to the cloud-exit ODD only, not to this deployment.

**L3** — assumption: family ≤5 accounts, Android devices only, RustFS available, Tailnet-only exposure — inherited from `docs/guides/ente-backup-strategy.md`, `docs/guides/ente-mobile-integration.md` and `docs/guides/ente-multi-user-setup.md`, not a new user statement. Syncthing remains adjacent transport and out of scope here.

**L4** — this task created only `odd/tasks/ente-photos-deployment.md`: no commit, push, manifest, secret or worktree. Verification: non-empty-file check → exit 0; structural/invariant scan → all section anchors, S1/T1, `forgejo/main`, `athanor-vault` and `athanor-backups/ente` present; case-insensitive Apple-platform scan → one match, the verbatim user quote in S2 only, with no client recommendation or artifact. No deterministic code tests apply to this planning document.

**L5** — lane opened 2026-11-24: `wt switch --create feat/ente-photos-deployment --base forgejo/main` (base `02637694d65e10c45081ee193d6e57388026655f`); header updated with `Status: Active`, `Lane: none`, mirror topic. The principal checkout was not used for implementation.
