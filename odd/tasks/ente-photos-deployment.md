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
| T1 | S1 | `deployment-intent` + `workload-decision-review` (read-only) | done | T1 verdict recorded below; live rows PROVISIONAL; commit `9e50f9823` |
| T2 | S2/S3 | `helmrelease-baseline` / `app-template-workload` + `design-cilium-policy` in this lane | done | `apps/ente/{base,production}` (7 files); L2 PASS 3/0/0, L3 13 valid/0 invalid; commit `b78e177f` (see L12) |
| T3 | S3 | `storage` + `external-secrets-contract` / ESO-OpenBao + RustFS ADR-052 | pending | CNPG `Cluster` one instance + WAL on `longhorn-strict-local`, Barman 30d → `s3://athanor-backups/ente/` only; **CNPG TLS wired for `db.sslmode: require`**; ESO refs only; **internal-gateway HTTPRoute for RustFS API 9000** + phone-reachable S3 hostname, path-style; namespace + pod S3 labels (ADR-052) |
| T4 | S4 | rollout: HelmRelease values + `museum.yaml` config + `design-cilium-policy` | pending | HelmRelease/values applied; `museum.yaml` db (`sslmode: require`) / S3 (internal route) / `apps.*` config; **accepted GHCR digests** server `sha256:f8c33e9…`, web `sha256:01d8dfb3…`; CORS from `photos.athanor.local` + `Content-MD5`; Tailnet-only exposure |
| T5 | S5 | owner onboarding now; family onboarding deferred by human decision | pending | Owner-only first slice with **100 GB** quota; account creation is human (CLI cannot create accounts); recovery key stays in the human's KeePass; family identities/quota matrix and `internal.admins` deferred to a later slice; no values in git |
| T6 | S3/S4 | verification: L1–L4 local checks + restore drill + client proof in workload plan | pending | `validate-kustomize` / `validate-kubeconform` / secrets-contract gates green; documented DB PITR + object-generation alignment drill; Android upload/recovery proof; workload-specific testing plan per `docs/guides/testing-and-validation.md` |
| T7 | S1 | ADR-087 base-integrity gate (pre-push, parent-owned) | pending | `scripts/check-base-integrity.sh --base forgejo/main --all` green before any push; no push/PR in this phase; signed commits only when commits are authorized |
| T8 | S1 | `adr-author` + parent review | done | `docs/adr/146-ente-photos-deployment-vehicle.md` (Proposed) + atomic `docs/adr/INDEX.md` row/chain; `scripts/check-adr.sh` PASS 6/6 on replay |
| T9 | S1 | parent/writer research reference | done | `docs/research/ente-deployment-decisions.md`: chart trade-offs + 10-point matrix, owner/gate/status, link scan clean |
| T10 | S1/T8/T9 | parent inline | done | `docs/research/INDEX.md` row added; work unit committed as `e8b9409c`; see L9 |
| T11 | S1 | parent analysis + explorer | done | Reclassification in `docs/research/ente-deployment-decisions.md` §Human intervention analysis; T2 unblocked, five human gates relocated to T3-T6 |

**T1 verdict (read-only, repo evidence)**

| Decision | Verdict | Evidence (file:line or live) | Owner skill | Provenance |
| --- | --- | --- | --- | --- |
| Data class | Android-only personal photos/videos; encrypted blobs are canonical data, never Arr-style media. No Deployment Intent block → full evidence chain. | `odd/tasks/ente-photos-deployment.md:1,14`; ADR-047:16; `docs/conventions/deployment-intent.md:1-6` | `workload-decision-review` | repo file |
| Exposure | Tailnet-only private class; no public HTTPRoute, no `*.athanor.fyi`, no external-gateway parentRef. PROVISIONAL for live route absence — no cluster access. | `docs/conventions/website-exposure.md:17,25`; `odd/tasks/ente-photos-deployment.md:1,5` | `internal-app-exposure` + `design-cilium-policy` | repo file; live unverified |
| Chart vehicle | PROVISIONAL — native Ente chart existence and pin unconfirmed; `helm show values` at pin not run here. Rule: vendor chart wins, else bjw-s app-template; raw only CronJob/static class. | `docs/conventions/chart-vehicle.md:3,7-9,21` (ADR-113) | `helmrelease-baseline` + `app-template-workload` | repo file; registry lookup unavailable |
| Storage class + backup | CNPG `storage`/`walStorage` on `longhorn-strict-local` — ADR-145 retires the dedicated `longhorn-postgres` class and makes this the single stateful class; Barman ONLY → `s3://athanor-backups/ente/` (30d); blobs → `athanor-vault`, never `athanor-media`. PROVISIONAL for live PVC/backup-engine state — no cluster access. | ADR-145 (`one strict-local stateful storage class`); ADR-047:15-17, ADR-052:29-30; `.agents/skills/storage/SKILL.md:44,63-66`; `docs/guides/ente-backup-strategy.md:41-47`; `.agents/skills/workload-decision-review/SKILL.md:96-110` | `storage` | repo file; live unverified |
| Secret shape | ESO/OpenBao refs only; shape declared in `contracts/contract.yaml` before projection, no SOPS under `apps/`. ADR-052 two-layer S3 labels via Kustomization as label SSOT. Payload paths/keys stay human-owned. | `docs/conventions/external-secrets-contract.md:20,27-29`; `docs/adr/032-flux-sops-secret-management-and-decryption-strategy.md:1,13`; ADR-045:29-31; `odd/tasks/ente-photos-deployment.md:17` | `bao-operator` + `external-secrets-contract` | repo file |
| CNP lane | PROVISIONAL — peer list and live/cached CCNP census unavailable (no cluster access). Rule: namespace-prefixed selectors, short exact/long category lanes (ADR-061), no per-workload DNS block, pod-level `athanor.io/scrape-target`, CNP authored outside values. | ADR-061:21-22,34; `.agents/skills/namespace-contract/SKILL.md:28-35,44`; `.agents/skills/workload-decision-review/SKILL.md:52-57,76-80` | `namespace-contract` + `design-cilium-policy` | repo file; live/cached unavailable |
| S3 endpoint | PROVISIONAL / UNDECIDED — ADR-073 Decision-3 requires a live read; no cluster access. No value chosen here. | `docs/conventions/path-registry.md:13` | `storage` + `design-cilium-policy` | repo file; blocked on live read |
| Priority class | Stateful DB pods `app-stateful`; stateless Museum pods `app-ephemeral`; never `infra-*` for apps. | `infrastructure/crds/system/priority-classes.yaml:31,40`; `.agents/skills/workload-decision-review/SKILL.md:86` | `helmrelease-baseline` | repo file |
| Observability | PROVISIONAL — `/metrics` probe and mandatory live proof (target UP + zero Hubble drops) unavailable (no cluster access). Shape: `VMServiceScrape` + pod scrape label if endpoint exists, else record absence; stdout logs only; traces opt-in; dashboard or recorded reason. | `.agents/skills/workload-decision-review/SKILL.md:78-80,112-129,160-169`; `.agents/skills/namespace-contract/SKILL.md:46` | `docs/conventions/vm-crd-standard.md` (T4) + `design-cilium-policy` | repo file; live unverified |

**Open questions for the human**

- [ ] Paste the Deployment Intent block: stateless / data-source / canonical / chart / exposure / core intent.
- [ ] Does a native Ente chart exist, and at which pin? Verify with `helm show values` at that pin.
- [ ] Final app endpoint hostname and MagicDNS name (no public route).
- [ ] Museum build: is `Content-MD5` required in CORS `AllowedOrigins`, and what are the exact `apps.*` keys?
- [ ] `db.sslmode` decision.
- [ ] Registration policy and admin identities — no values in chat or git.
- [ ] Per-person quota sizes (≤5 accounts assumption).
- [ ] Data sizing and growth headroom.
- [ ] S3 endpoint: UNDECIDED pending a live read; no value invented here.
- [ ] Restore-drill owner/date plus the Android upload/recovery proof.
- [ ] Live cluster/cached state, target UP and Hubble drops: all unverified here.

**Read before T2**

- [ ] `docs/conventions/chart-vehicle.md` + `.agents/skills/helmrelease-baseline/SKILL.md` + `.agents/skills/app-template-workload/SKILL.md`
- [ ] `.agents/skills/design-cilium-policy/SKILL.md` (ADR-081 Gates A/B/C)
- [ ] `.agents/skills/storage/SKILL.md` + `.agents/skills/storage/assets/cnpg-backup-stanza.yaml`
- [ ] `docs/conventions/external-secrets-contract.md` (ADR-088) + ESO/OpenBao skill
- [ ] `docs/conventions/website-exposure.md` + `.agents/skills/internal-app-exposure/SKILL.md`
- [ ] `docs/conventions/path-registry.md` (S3 endpoint still blocked on live read)
- [ ] `docs/conventions/kustomize-overlays.md` (ADR-045 label SSOT)

## Log

**L1** — user request, verbatim: “creí que tu plan principal deberia ser crear el ODD de ente photos deployment! no deebrias hacer eso y que de la sesion de docs/guides/cloud-exit-data-export.md se encarge un sub-agente en paralelo? sería mejor! mas productividad!”

**L2** — decision: this document is the primary Ente Photos deployment ODD. The cloud-exit work is a separate parallel document, `odd/tasks/cloud-exit-wipe.md`, because destructive and credential work needs its own gates. The instruction that launched that parallel session was “dale, abri esa session y ejecuta todo de punta a punta.” — it applies to the cloud-exit ODD only, not to this deployment.

**L3** — assumption: family ≤5 accounts, Android devices only, RustFS available, Tailnet-only exposure — inherited from `docs/guides/ente-backup-strategy.md`, `docs/guides/ente-mobile-integration.md` and `docs/guides/ente-multi-user-setup.md`, not a new user statement. Syncthing remains adjacent transport and out of scope here.

**L4** — this task created only `odd/tasks/ente-photos-deployment.md`: no commit, push, manifest, secret or worktree. Verification: non-empty-file check → exit 0; structural/invariant scan → all section anchors, S1/T1, `forgejo/main`, `athanor-vault` and `athanor-backups/ente` present; case-insensitive Apple-platform scan → one match, the verbatim user quote in S2 only, with no client recommendation or artifact. No deterministic code tests apply to this planning document.

**L5** — lane opened 2026-11-24: `wt switch --create feat/ente-photos-deployment --base forgejo/main` (base `02637694d65e10c45081ee193d6e57388026655f`); header updated with `Status: Active`, `Lane: none`, mirror topic. The principal checkout was not used for implementation.

**L6** — T1 read-only verdict recorded in `## Tasks`: repo evidence confirmed for data class, Tailnet-only exposure, storage class + backup, secret shape, priority class, and the chart/CNP/observability rules. PROVISIONAL rows: exposure (live route absence), chart vehicle (native chart/pin unverified), storage class + backup (live PVC/engine state), CNP lane (peer list and live/cached CCNP census), S3 endpoint (UNDECIDED pending live read), observability (`/metrics` probe, target UP and zero Hubble drops unproven). No cluster access, no manifest/HelmRelease/CNP/Kustomization file, no secret value and no skill-defined default was authored or chosen; only the feature doc changed.

**L7** — commits on this lane: `a6e105e68` (feature doc, commit #1) and `9e50f9823` (T1 verdict). Parent spot check first corrected a verdict cell to `longhorn-postgres`, then corrected it again after ADR-145 was found in the base: ADR-145 retires that dedicated class, so `longhorn-strict-local` is the single stateful class on `forgejo/main`. The second correction is authoritative. The curated guides referenced in S1/L3 exist only in the principal checkout, not in this worktree; T2–T5 must either use the acceptance text encoded here or port them on a docs slice — do not assume they are present.

**L8** — user request, verbatim: “Ok, empecemos a desbloquear todo lo de Enti, Photos. Pero claramente tenés que expandir más. ¿Cuáles son los trade-offs en el chart nativo de Ente o App Template? Hacé el análisis Markdown Table y Reference. Y crea la ADR Documentation File, ya que es una architectural decision record de punta a punta. Y lo mismo con todos los otros puntos.” Decision: one architectural ADR (chart vehicle, ADR-146) plus one decision-matrix reference covering every remaining open point; extra ADRs are not minted for runbook/config facts already governed by ADR-045/047/052/088/113/145 or for human-supplied values.

**L9** — slice boundary recorded at `e8b9409c` (`docs(ente): decide app-template vehicle and record deployment matrix`, GPG `G`): 5 files, ADR-146 + atomic ADR INDEX row/chain + decision matrix + research INDEX row + this feature doc. `scripts/check-adr.sh` PASS 6/6 on parent replay; scoped link check OK. The full-file link scan reported seven pre-existing broken research INDEX targets (`emu-config-as-code.md`, five `sdrl-*` adapters, `sdrl-ingest-pipeline.md`) already present in `HEAD` — out of scope, not introduced by this slice. ADR-113 was not edited; ADR-145 storage class correction from L7 stands. No push or PR in this phase; delivery strategy not chosen.

**L10** — user request, verbatim: “1: perfecto, ADR-146 pedning exec. 2: todo lo que está pendiente y espera lo mismo analizalo deeply y haz el planning over criteriosamente ya que no puedo decidir todo eso pregunta por pregunta más aún si son detalles mecánicos que tienen que seguir estándares del clúster así que haz ese análisis y repensá y reanalizar de vuelta que preguntas si requieren mi intervención”. Result: ADR-146 stays `Proposed` pending acceptance/execution; blanket "T2 blocked" was over-conservative. Reclassified every open point as A (house standard), B (mechanically derived) or C (human-owned). A/B adopted for planning: Deployment Intent draft, `photos.athanor.local`, CORS shape, admin policy, restore procedure, image-pin rule. Five C gates remain batched: phone-reachable S3 lane (T3/T4), `db.sslmode` (T4), accepted Museum/web pin (T4), quota + admin identities (T5), named restore-drill owner/date + Android proof (T6). T2 is unblocked and can be authored with placeholders.

**L11** — human answers to the batched gates, verbatim: 1) “HTTPRoute interno S3 (recomendado)”; 2) “require (recomendado)”; 3) “Digests GHCR actuales (recomendado)”; 4) “el multi-user sera posterior, asi que primero quiero asegurar MI storage, pone 100G para mi”. Consequences: T3 owns CNPG TLS + internal S3 HTTPRoute; T4 pins the accepted GHCR digests and `sslmode: require`; T5 is resequenced to owner-only with 100 GB and family onboarding deferred. Restore-drill named owner/date and Android proof remain open for T6; owner role defaults to the human operator.

**L12** — T2 envelope authored: namespace + Kustomize label SSOT, HelmRelease with two app-template controllers using the accepted immutable tag+digest pins, real HTTP probes, ADR-052 pod label via `defaultPodOptions.labels`, two standalone CNPs (Gate B whitelist traced to `extraSelectorLabels`), and one internal-gateway HTTPRoute `photos.athanor.local`. Out of scope and untouched: CNPG/ESO, `museum.yaml` config, CORS/apps.*, RustFS S3 route, restore drill. Verification: the writer's `mise run validate-kustomize` was unavailable (no such task — recorded, not retried); parent used the repo-supported commands `mise exec -- bash scripts/validate-kustomize.sh apps/ente/base apps/ente/production` → `PASS: 3 | FAIL: 0 | SKIP: 0` (exit 0) and `mise exec -- bash scripts/validate-kubeconform.sh apps/ente` → `13 resources ... Valid: 13, Invalid: 0, Errors: 0` (exit 0). No cluster, network-changing call, or secret value was used. S4 exposure shape is present; live proof stays T4.

**L13** — T2 slice boundary `b78e177f` (`feat(ente): add app-template workload envelope`, GPG `G`): 9 files, 317 insertions. Full GHCR tag+digest pins were resolved from the public package pages (no credentials) and replace the earlier truncated digest notes in the decision matrix. Next runnable unit is T3 (CNPG + ESO + internal S3 route + TLS for `require`), not started in this turn.

**L14** — owner confirmation 2026-11-24, verbatim selection: “Sí, aceptar y seguir con T3+T4”. ADR-146 flipped from `Proposed` to `Accepted` with atomic INDEX row + chain update and `Last Reviewed: 2026-11-24`; `check-adr.sh` replayed by parent. T3 and T4 are authorized next.
