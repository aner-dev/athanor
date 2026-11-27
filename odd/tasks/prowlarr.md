# ODD: feat/prowlarr — L2 indexer SSOT (analyze first, then implement)

Status: Active. Date: 2026-11-10 (last Status change: T1 analysis landed).
Branch `feat/prowlarr` (base `forgejo/main` `5cdbcaff`, fresh).
Lane: disposable-full — namespace + CNP + storage for one workload: the Cilium
CNP needs the dry-run gate from the slice branch. No live pre-merge cluster
access from this worktree, and Prowlarr gets NO HTTPRoute (Tailnet-only, S6).
TDD: disabled (manifests/shell/docs; verify by effect, never invent RED).
Delivery: `ask-on-risk`.
Worktree: `~/workspaces/homelab.feat-prowlarr`. Read this file until `## Log`
before any work.

## Specs

- **S1** (foundation scope, verbatim `arr-stack-first-deployment.md:110`):
  "Second flow `arr-stack baseline deploy` installs only
  `gluetun + qbittorrent + prowlarr + one *arr` (music-first: Lidarr) +
  one consumer (Navidrome) against the 7 decisions above."
  Note: music-first is STALE there; movies-first (Radarr) is DECIDED. Prowlarr
  itself is unaffected by that dispute.
- **S2** (user verbatim 2026-11-10): "crea el worktree y commitea el ODD para
  analizar prowlarr en sesion fresca ahora, no en esta".
- **S3** (L0.5 DECIDED 2026-11-10): single `media` namespace for the whole family.
  Prowlarr lives in `media`. (Citation amended 2026-11-10 by T1 — the
  `arr-stack-storage-strategy.md` / ADR-114 pair this line originally pointed
  at does not exist in-tree nor on `forgejo/main`; the volume decision lives
  in `odd/tasks/arr-stack-first-deployment.md` constraint 1 and the family
  invariants in `docs/guides/arr-stack-standards.md` L0. The namespace
  decision itself has no durable home yet — see F4 and T2.)
- **S4** (L2 invariants): Prowlarr is the tracker/indexer SSOT, Sync Level
  `Add and Remove Only`. Prowlarr does NOT sync download clients — qBit is
  configured per *arr later, so end-to-end grab is NOT proven in L2.
  Prowlarr mounts NO `/data`; its sqlite goes on `longhorn-strict-local`.
- **S5** (secrets): values never in git. Prowlarr API key + indexer keys go via
  contract entry (human applies with `secret-contract-proposal`) →
  `mise run bao:converge` → `ExternalSecret` → `bao:audit --live`.
- **S6** (explicit NON-goals for this slice): NO Jackett as base (Prowlarr is the
  SSOT; Generic Torznab only if a private tracker is missing), NO qbit_manage
  here (L1.5 before first VPN burn), NO download-client wiring (per-*arr),
  NO HTTPRoute (Tailnet-only), NO `/data` mount.
- **S7** (operator decision 2026-11-10, relayed via a peer session, not
  re-litigated): **NO family-level CCNP** for the arr-stack. Network policy does
  not govern mounts (PVCs attach intra-namespace by K8s/RBAC; Cilium sees
  packets, not volumes), the repo has zero family-CCNP precedent — all nine
  CCNPs are platform — and `ccnp-infra-controllers` carries an internal warning
  against broad heterogeneous rules. What `media` carries instead: one
  namespace-scoped CNP with an **allow-arr-family-internal** rule using
  ADR-040 namespace-prefixed labels, plus per-workload egress whose domains come
  from T1.

- **S8** (operator decision 2026-11-10, relayed via a peer session): tracker
  egress is **enumerated `toFQDNs`, never `toEntities: [world]`** for Prowlarr.
  qBittorrent holds the world lane because it speaks to arbitrary peers,
  trackers and DHT; that argument does not transfer. Prowlarr's peer set is
  finite and known in config, it concentrates every indexer API key (maximum
  value ⇒ minimum privilege), and the toil objection is phantom — changing
  indexers is already a config commit and the CNP lives beside it. The only
  permitted exception is one indexer whose domains rotate non-enumerably,
  recorded per indexer with its reason; never a blanket world rule. Domains come
  from the owner's list, never invented.
- **S9** (2026-11-11, T-UI verbatim): "Exposición UI solo-interna: HTTPRoute al gateway interno + ReferenceGrant (molde linkding) + CNP ingress solo desde ns gateway + auth Forms + URL base/bind + DNS interno. Explícito: NINGUNA ruta externa."
- **S10** (2026-11-11, T-grace verbatim): "`terminationGracePeriodSeconds: 30` (verificar si ya está; si sí, solo evidencia)."
- **S11** (2026-11-11, T-restore verbatim): "Restore drill desde backup Longhorn (`/api/v1/system/backup`): probar en k3d que la DB de indexadores vuelve."
- **S12** (2026-11-11, T-trackers verbatim): "Decisión F6: base URLs alternativas primero; FlareSolverr diferido como workload separado si algún indexer lo exige sin alternativa."
- **S13** (2026-11-11, T-sync-criteria verbatim): "Solo criterios (no ejecución): indexer añadido en Prowlarr aparece en Radarr sin config manual + búsqueda manual con resultados. Se ejecutan en el slice Radarr como entry criteria."

## T1 findings (2026-11-10, fresh session, read-only census)

Evidence is `path:line` in-repo; `[web]` marks external primary-source
citations that the repo cannot answer (allowed only where the task doc
admits an open question; no manifest was written from them).

### F1 — Vehicle: app-template 5.3.0 (no vendor chart, no official image)

- Doctrine: vendor chart wins when it exists, else bjw-s app-template, raw
  manifests only for the CronJob/static-route class (`docs/conventions/chart-vehicle.md:6-16`,
  `docs/adr/113-chart-vehicle-default.md:13`).
- Prowlarr has **no first-party chart**: upstream repo has no `charts/` or
  `Chart.yaml`, the wiki install page lists Docker only, `prowlarr.com/helm-charts/`
  is a stub [web: github.com/Prowlarr/Prowlarr tree, Servarr/Wiki `prowlarr/installation.md`].
  Community charts exist (`media-servarr/prowlarr`, `bdclark/prowlarr`) and are
  third-party; `k8s-at-home/charts` is archived since 2022 [web: api.github.com].
- Repo pin to reuse: `oci://ghcr.io/bjw-s-labs/helm/app-template` `5.3.0` + digest
  (`infrastructure/controllers/core/system/app-template/base/repository-oci.yaml:12,16,21`).
  Envelope to copy: `apps/qbittorrent/base/helm-release.yaml:1-17`.
- **Decision:** vehicle = app-template, no new chart source, no `mirrors/` entry
  (`mirrors/configs/upstream.yaml:6` holds no charts).

### F2 — Image: linuxserver, pinned tag+digest resolved at T3

- Servarr publishes no official image; the wiki names exactly two maintained
  third parties [web: Servarr/Wiki `prowlarr/installation/docker.md`]:
  `lscr.io/linuxserver/prowlarr` and `ghcr.io/hotio/prowlarr`. Latest upstream
  release at analysis time `v2.7.0.5723` (2026-10-27) [web: api.github.com releases].
- Repo precedent for the LinuxServer class + identity env:
  `apps/qbittorrent/base/helm-release.yaml:110-121` (`PUID`/`PGID`/`UMASK 002`),
  identity block `:270-272` (runAsUser/fsGroup 568).
- **Decision:** `lscr.io/linuxserver/prowlarr`, `/config` only, `PUID=PGID=568`,
  `UMASK=002`. Tag+digest are read from the registry at T3 authoring time —
  never an invented tag (ADR-015 exact pin, `renovate.json:9` `pinDigests`).

### F3 — Port and probes: 9696, keyless `/ping`

- Default port `9696`, base URL blank [web: Servarr/Wiki `prowlarr/settings.md`,
  `ConfigFileProvider.cs`]. `GET /ping` is `[AllowAnonymous]` and returns 200
  `{"status":"OK"}` (500 on DB/config failure) [web: `Prowlarr.Http/Ping/PingController.cs`].
  There is no root `/health`; `/api/v1/health` and `/api/v1/system/status` are
  API-keyed [web: `Prowlarr.Api.V1/openapi.json`].
- **Decision:** liveness + readiness on `/ping:9696`, `custom: true` probe idiom
  (`apps/headplane/base/helm-release.yaml:47-60`). No keyed readiness probe —
  that would put the API key in a probe spec.

### F4 — The `media` namespace does not exist, and S3 is unbacked

- No `media` namespace manifest, no `namespace: media` anywhere; 16 app
  namespaces only, `apps/` has no `media/` dir. `media` today is only a
  `part-of` label value (`apps/qbittorrent/base/kustomization.yaml:19`).
- Creation precedent to copy: `apps/qbittorrent/base/namespace.yaml:1-27`
  (`athanor.io/network-zone: apps`, `athanor.io/metrics-scrape: "true"`, no
  `gateway`/`s3-client`, owner + docs-reference annotations); enrollment in
  `apps/kustomization.yaml:23`; label contract `docs/guides/namespace-label-contract.md:24-27`.
- **S3 is a dead citation:** `docs/guides/arr-stack-storage-strategy.md` is
  absent from this branch **and** from `forgejo/main`; ADR-114 does not exist
  (`docs/adr/` stops at 113). `odd/tasks/arr-stack-first-deployment.md`
  constraint 1 decides the *volume*, not the namespace, and `:45-47` still
  lists the namespace set as UNDECIDED. So the L0.5 single-`media`-ns decision
  lives only in this ODD doc and in conversation.
- **Consequence:** T0 writes the namespace decision into the L0 section of
  `docs/guides/arr-stack-standards.md` (plus this doc's citations) before T2
  authors a namespace on a citation that resolves to nothing.
- PSS: no convention fixes a level, only per-namespace files (headplane
  `baseline` `apps/headplane/base/namespace.yaml:8-11`, qbittorrent `privileged`
  with a recorded reason `:17-23`). **Decision:** `baseline` enforce, with the
  reason recorded in the manifest comment; `restricted` is a later stretch,
  not a T2 requirement (LSIO supports `--user`/read-only rootfs [web: docs.linuxserver.io]).

### F5 — Storage: 1Gi `/config` on `longhorn-strict-local`, own RecurringJob group

- Class shape: `infrastructure/crds/system/storage-classes/storage-classes.yaml:63-75`
  (replicas 1, `Retain`, `strict-local`, ext4); role row
  `docs/guides/storage-management.md:24` ("stateful single-node canonical sqlite").
- Backup is opt-in per app, never class-wide: `docs/conventions/longhorn-recurring-jobs.md:20-26,66-70`;
  working exemplar `apps/headplane/base/storage/recurring-jobs.yaml:28-52`;
  lane norms daily snapshot `0 3 * * *` retain 7 / weekly S3 `0 4 * * 0` retain 4
  (`docs/guides/storage-management.md:171-172`).
- Sizing by closest precedent, not by guess: 1Gi (headplane
  `apps/headplane/base/helm-release.yaml:96`, atuin `:101`, forgejo-runner
  `:281`); growth rule `docs/guides/storage-management.md:116-135`.
- **Decision:** one PVC `/config` 1Gi `longhorn-strict-local`, `strategy: Recreate`
  (`apps/qbittorrent/base/helm-release.yaml:27-31`), RecurringJob group
  `prowlarr`. **No `/data` PVC** — S4/S6 hold, and Prowlarr needs no media mount.
  Side effect to know: an opt-in S3 backup of `/config` also captures indexer
  credentials typed in the UI (see F7).

### F6 — CNP: `toFQDNs` is legal; the tracker list is the one open product question

- Default-deny baseline `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-global-zero-trust-baseline.yaml:2-20`;
  DNS inherited from `ccnp-coredns.yaml:2-25` and a workload CNP never opens
  `:53` (`design-cilium-policy/SKILL.md:35-37`).
- `toFQDNs` in-house precedents: `apps/ddns-updater/base/networkpolicy.yaml:33-42`,
  `apps/renovate/base/networkpolicy.yaml:50-68` (`matchName` + `matchPattern`).
- Prowlarr's own default egress, evidenced upstream: `indexers.prowlarr.com`
  (definition sync), `prowlarr.servarr.com` (update/cloud API),
  `releases.servarr.com`, all 443 [web: `IndexerDefinitionUpdateService.cs`,
  `ProwlarrCloudRequestBuilder.cs`]. Blocking them costs fresh indexer
  definitions and update checks; the app still serves.
- **Tracker domains: nothing recorded.** No domain list exists in `mirrors/`,
  `.agents/skills/torrent-plane/`, or the arr docs; the only tracker-class
  precedent is entity-wide, port-pinned egress
  (`apps/qbittorrent/base/networking/cnp.yaml:30-42`, `toEntities: [world]` 443).
- **Open question (blocks only the last CNP rule, not the skeleton):** either
  (a) the human names the indexers → precise `toFQDNs` list, or (b) the tracker
  class follows the qbittorrent `toEntities: [world]` 443 precedent with a
  written reason. T2 lands default-deny + DNS + the three Prowlarr hosts either way.
- **Metrics: absent, and the T2 "metrics scrape label" was wrong.** Prowlarr
  exposes no `/metrics` — the string is absent from the API surface and there
  is no metrics controller [web: `Prowlarr.Api.V1/openapi.json`,
  `Prowlarr.Http` tree]. Family rule for that case: declare the absence in the
  app README (`docs/guides/arr-stack-standards.md:17`, headplane precedent).
  **Decision:** do **not** set `athanor.io/metrics-scrape` on the `media`
  namespace — the label only opens `ccnp-metrics-target-ingress`
  (`…/ccnp-infra-observability-baseline.yaml:150-180`) for a target that does
  not exist.

### F7 — Secrets: contract shape known, API-key generator is the T4 decision

- Path/payload contract: `k8s/<namespace>/<app>` mount-relative, `secret/data/…`
  is API-level only (`docs/conventions/external-secrets-contract.md:31-43,105-125`);
  entry fields `:46-60`; name `<app>-<responsibility>` `:70-78`;
  `responsibility: secrets` is in the closed vocabulary `:44`.
- Manifest template (names/refs only): `apps/qbittorrent/base/security/external-secret.yaml:1-41`
  (`external-secrets.io/v1`, `refreshInterval: 1h`, `ClusterSecretStore openbao-store`,
  `creationPolicy: Owner`, per-key `data[]`). House form is `data[]`, not `dataFrom.extract`.
- Prowlarr **generates its own API key on first run**
  (`ApiKey => _authOptions.ApiKey ?? GetValue("ApiKey", GenerateApiKey())`)
  [web: `ConfigFileProvider.cs`], so T4 must pick one of:
  (a) seed it from the contract — requires the env-var spelling for the options
  binding, **which is unverified** and must be proven by rendering/reading the
  image before it is written into a manifest; or
  (b) leave generation to the app, adopt the value once from `/config/config.xml`,
  record it as `generator: preserve` with an external rotation owner.
- Second-order consequence (decide with F5): indexer API keys typed in the UI
  live in Prowlarr's sqlite, so an S3 backup of `/config` carries them into
  `athanor-backups`. Mitigation options: exclude `/config` from the S3 lane, or
  own indexer credentials in the contract and drive indexers as code later
  (`docs/guides/arr-stack-standards.md:24-25`).

## Tasks

Refined by T1. Mapping from the original plan: old T2 → T3, old T3 → T4,
old T4 → T5, old T5 → T6. T2 is new and blocking (F4). Every task is a
signed (`git commit -S -s`) work-unit commit on `feat/prowlarr`.

- T1 [x] S1, S3, S4, S5 — Analyze (read-only census): vehicle per ADR-113, image/probes, indexer egress, secret shape, sqlite sizing, `media` placement. Route: delegated (3 read-only `gentle-ai-explore`: in-repo census A + B, upstream primary sources). Evidence: L2 + `odd/prowlarr/handoff/t1-analysis`.

  Output is F1–F7 above plus this plan. Nothing was written outside this doc,
  and no other line started with `- T` because none of it is forward work.
- T2 [x] S3 — Docs home for the namespace decision + citation repair. Route: inline (one mechanical doc edit, already understood).

  Append the single-`media`-ns invariant to the L0 section of
  `docs/guides/arr-stack-standards.md` and record the `/config`-backup
  consequence (F7) beside it. Blocks T3.
  Checks: read-back of the anchors it cites; `check-adr.sh` n/a (no
  `docs/adr/**`); `check-base-integrity.sh` at close.
- T3 [x] S3, S6 — `media` namespace + labels + CNP (was T2). Route: inline (the writer launch was refused by the harness for a missing `Spec:` marker and the harness directed the parent to write it; one namespace + one CNP made that the cheap path). Evidence: L5, re-closed with the family-internal rule by L8.

  `baseline` enforce with the reason in-file, `network-zone: apps`, **no**
  `gateway` and **no** `metrics-scrape` label (F6), enrolled in
  `apps/kustomization.yaml`; CNP = default-deny-shaped egress + DNS inherited
  + `toFQDNs` 443 to `indexers.prowlarr.com`, `prowlarr.servarr.com`,
  `releases.servarr.com`. The tracker rule lands only after the open question
  is answered (F6).
  Checks: L1 `validate-kustomize.sh`, L2/L3 `validate-kubeconform.sh`,
  `check-values-subset.sh` GATE, ADR-040/081 selector gates, CNP dry-run.
- T4 [x] S4 — `/config` PVC + RecurringJobs + HelmRelease app-template (was T3). Route: inline (same launch refusal; donor files read and copied). Evidence: L6.

  1Gi `longhorn-strict-local`, RecurringJob group `prowlarr` (daily snapshot /
  weekly S3 per lane norms), `strategy: Recreate`, `extraSelectorLabels`
  (ADR-085 A), LSIO image pinned tag+digest resolved from the registry at
  authoring time, `PUID/PGID 568` + `UMASK 002`, probes on `/ping:9696`.
  Checks: `helm template` against the pinned app-template schema clean,
  L1–L3 green, values-subset GATE.
- T5 [ ] S5 — Secret contract proposal + `ExternalSecret` (was T4). Route: inline (proposal block + one manifest).

  `k8s/media/prowlarr`, `<app>-<responsibility>` naming, per-key `data[]`,
  names/refs only. The open decision inside this task = API-key generator
  (seed vs `preserve`, F7) and the `/config`-backup mitigation. Human applies
  contract + `bao:converge` + `bao:audit --live` — the agent never writes the
  contract file. **Analysis done (L7)**, decision = `preserve` + documented
  adoption ceremony; the `ExternalSecret` lands with the human's contract
  application, never before (a manifest without a payload is an
  `unknown-manifest` ERROR). **Proposal + gap analysis:
  `odd/prowlarr/handoff/t5-secret-proposal.md`** — waits on the human (contract
  application + one adoption ceremony). **APPROVED by the operator 2026-11-10**
  with three conditions, all written into the proposal: (a) first boot must
  tolerate the secret being absent — deploy → app mints → extract over the
  tailnet → `kv patch` → `bao:converge` → `audit --live` → restart → verify by
  effect, and nothing may hard-require the projected Secret; (b) the re-ceremony
  trigger is documented (sqlite wipe / `Recreate` ⇒ Prowlarr regenerates the key
  and the contract value goes stale silently); (c) the `bao kv patch` is run by
  the human under an explicit per-operation root-token authorization — the agent
  announces T5 and waits, never fetches a token.
- T6 [ ] S1, S2, S6 — Verify by effect + PR (was T5). Route: inline (coordinator synthesis, no source edits).

  Render/schema/gate evidence, README declaring the metrics absence (F6);
  live `curl /ping` deferred post-merge per lane rules; push needs the human's
  authorization.
- T7 [ ] S9 — UI solo-interna (T-UI): HTTPRoute al gateway interno + ReferenceGrant (molde linkding) + CNP ingress solo desde ns gateway + auth Forms + URL base/bind + DNS interno. Explícito: NINGUNA ruta externa. Checks: 200 con auth, 401/302 sin ella; `beware: external gateway` n/a. Route: inline doc-only en este slice (el HOW lo dueña `internal-app-exposure` + `design-cilium-policy`; aquí solo se registra el criterio).
- T8 [ ] S10 — grace (T-grace): `terminationGracePeriodSeconds: 30` (verificar si ya está; si sí, solo evidencia). Checks: rollout restart limpio, sin WAL corrupta. Route: inline (verificación por lectura, sin exec en esta sesión).
- T9 [ ] S11 — restore drill (T-restore): drill desde backup Longhorn (`/api/v1/system/backup`) en k3d de que la DB de indexadores vuelve. Checks: drill con timings registrado en Log; si falla, reabrir T4. Route: diferido a lane k3d-local-dev (no se ejecuta en esta sesión read-only).
- T10 [ ] S12 — trackers (T-trackers): base URLs alternativas primero; FlareSolverr diferido como workload separado si algún indexer lo exige sin alternativa. Checks: lista de indexers con URL final por indexer. Route: inline doc-only (decisión F6, sin dominios inventados).
- T11 [ ] S13 — sync criteria (T-sync-criteria): SOLO criterios, no ejecución. Indexer añadido en Prowlarr aparece en Radarr sin config manual + búsqueda manual con resultados. Se ejecutan en el slice Radarr como entry criteria. Route: inline doc-only.

## Delivery decision (2026-11-10)

Owner delegated PR slicing to the coordinator. Verdict: **one PR from
`feat/prowlarr` covering T1–T4 + T6's static half**, because T5 cannot close
without a human ceremony (contract application + API-key adoption) and cutting
child branches would mean switching branches inside the worktree the session was
handed, which the repo forbids. Boundary: this branch = docs (T1, T2) + the
`media` namespace, CNP and Prowlarr workload (T3, T4); T5 lands as a follow-up
commit on the same branch after the ceremony, with its `ExternalSecret` in the
same commit. Rebase onto `forgejo/main` before opening the PR, and run
`check-base-integrity.sh --all` + `check-adr.sh` at cut time.

## Checks applicable to every task

`scripts/validate-kustomize.sh` (L1) → `scripts/validate-kubeconform.sh`
(L2/L3) → `check-values-subset.sh` GATE (no `networkpolicies` key) →
`check-adr.sh` only if `docs/adr/**` touched. No `Co-Authored-By`, every
commit `git commit -S -s`.

## References (read before writing manifests)

- `odd/tasks/arr-stack-first-deployment.md` (7 constraints; 5 UNDECIDED VPN,
  7 UNDECIDED overlays/pinning — resolve only what L2 needs)
- `docs/guides/arr-stack-standards.md` L0 (single `/data` + `media-retain`
  verdicts, sqlite on `longhorn-strict-local`, identity 568, CNP mold, no
  `/metrics` rule) — **this is the in-tree storage reference**; the previously
  cited `arr-stack-storage-strategy.md` / ADR-114 do not exist (F4)
- `.agents/skills/arr-movies-series/SKILL.md` (L2+L3a invariants)
- `docs/conventions/chart-vehicle.md` + ADR-113 (vehicle doctrine)
- `docs/conventions/external-secrets-contract.md` + ADR-088 (payload shape,
  generator vocab, converge/audit ceremony)
- `.agents/skills/design-cilium-policy/SKILL.md` (CNP gates, no `:53`, no
  per-workload metrics lane)

## Log

- L1 — User verbatim (2026-11-10): "crea el worktree y commitea el ODD para
  analizar prowlarr en sesion fresca ahora, no en esta, hago 'wt switch' y
  listo". Context: L0.5 just DECIDED (single `media` ns, recorded in strategy
  doc + foundation constraint 1); feat/qbittorrent-server merged in #356 and
  its agent told to stand down; storage decision closed in ADR-114 (Proposed).
  Scope authorized: this doc as commit #1; T1 analysis in a fresh session;
  no implementation, no push until T1 findings land.
- L2 — T1 analysis landed (2026-11-10, fresh session in
  `~/workspaces/homelab.feat-prowlarr`). Method: 3 delegated read-only
  explorations (in-repo census ×2 via `gentle-ai-explore`, upstream primary
  sources via the same agent) — no manifest written, nothing pushed.
  Verdicts: vehicle = app-template 5.3.0 (F1); image = `lscr.io/linuxserver/prowlarr`
  pinned at authoring time (F2); probes = keyless `/ping:9696` (F3); storage =
  1Gi `/config` strict-local + opt-in RecurringJob group `prowlarr` (F5).
  Two defects found in this doc's own premises: (i) S3 pointed at
  `docs/guides/arr-stack-storage-strategy.md` and ADR-114, neither of which
  exists on this branch or on `forgejo/main`, so the single-`media`-ns
  decision had no durable home — new blocking task T2 writes it into
  `arr-stack-standards.md` L0; (ii) "metrics scrape label" in old-T2 is void
  because Prowlarr ships no `/metrics` (F6), so the namespace must **not**
  carry `athanor.io/metrics-scrape`.
  Open questions for the human (neither blocks T2–T4 scaffolding):
  (1) tracker egress — name the indexers for a precise `toFQDNs` list, or
  accept the qbittorrent `toEntities: [world]` 443 precedent; (2) T5 only —
  seed the Prowlarr API key from the contract (env spelling unverified) or
  let the app generate it and `preserve` it, and whether `/config` (which
  then holds indexer keys) belongs in the S3 backup lane.
  Commit: this doc's T1 update (`docs(odd): prowlarr T1 analysis`).
  Handoff envelope (T1): `odd/prowlarr/handoff/t1-analysis` — raw explorer
  returns, incl. the upstream URLs the plan compresses.
- L3 (handoff, 2026-11-10, T1): envelope written at `odd/prowlarr/handoff/t1-analysis`
  (three explorer returns E1/E2/E3 + the four carried unknowns). Branch was 3
  commits behind `forgejo/main` (`5cdbcaff`) at analysis time; zero file overlap
  with the base changes, rebase before the PR.
- L4 (handoff, 2026-11-10, T2): decision landed at docs/guides/arr-stack-standards.md:13 (L0 list) — single `media` namespace for the family plus the `/config`-holds-indexer-keys consequence. Evidence trail: `odd/prowlarr/handoff/t1-analysis` (F4). `check-vocabulary.sh` clean (0 NEW), `check-odd-plan.sh` PASS.
  Branch was 3 commits behind `forgejo/main` at analysis time (5cdbcaff);
  no overlapping files, rebase before the PR.
- L5 (handoff, 2026-11-10, T3): `apps/media/base/{namespace.yaml,kustomization.yaml,networking/{cnp.yaml,kustomization.yaml},README.md}` + `apps/media/production/kustomization.yaml` + enrolment in `apps/kustomization.yaml`. Evidence trail: `odd/prowlarr/handoff/t1-analysis` E1/E2 (namespace mold, `toFQDNs` mold, pin-escape rule). Namespace: `network-zone: apps`, PSS `baseline` with the reason in-file, **no** `gateway` and **no** `metrics-scrape` label. CNP: `[]` ingress, egress only `toFQDNs` 443 to `indexers.prowlarr.com` / `prowlarr.servarr.com` / `releases.servarr.com`; the tracker rule is left as a written PENDING block because the owner's indexer list has not arrived — no invented domains. Checks: `validate-kustomize.sh` PASS 187/FAIL 0 (the first run failed on missing dir `kustomization.yaml` files in `networking/` and `storage/`, added), `check-namespaces.sh` PASS (33 namespaces, selector cross-reference OK), `check-label-taxonomy.sh` FAIL 1 on `infrastructure/.../alerts-manager-ntfy.yaml:10` — **pre-existing**, the same hit exists on `forgejo/main` and is not in this diff.
- L6 (handoff, 2026-11-10, T4; evidence `odd/prowlarr/handoff/t1-analysis` E1/E3): `apps/media/base/helm-release.yaml` (app-template via `chartRef` OCIRepository `app-template`/`flux-system`) + `apps/media/base/storage/{recurring-jobs.yaml,kustomization.yaml}`. Controller `prowlarr`: Recreate, `extraSelectorLabels` ADR-085 A, image `lscr.io/linuxserver/prowlarr:2.7.0` + digest `sha256:431d7ef…` (crane-verified 2026-11-10, upstream `2.7.0.5723-ls167`, amd64+arm64), `PUID/PGID 568` + `UMASK 002` + `TZ`, probes on keyless `/ping:9696`, ClusterIP 9696, `runAsNonRoot` + fsGroup 568 + seccomp RuntimeDefault + cap drop ALL, no scrape/probe labels (no metrics ingress), no HTTPRoute. Deviation from the task text: `/config` is a **chart-managed** 1Gi PVC (`persistence.config` with `storageClass`, `size`, `helm.sh/resource-policy: keep`, `recurring-job-group.longhorn.io/prowlarr: enabled`) instead of a hand-authored PVC manifest — qbittorrent precedent for `/config`, same result, one ownership surface instead of two. RecurringJobs group `prowlarr`: daily snapshot retain 7 + weekly S3 backup retain 4, wired from `production/` (pin-escape). `/config` is **in** the S3 lane per the owner's decision (recoverability of the app-minted key + indexer config), with the credential-exfiltration consequence written next to the job. Checks: `validate-kubeconform.sh` PASS (187 overlays, 1672 valid, 0 invalid, 0 errors), `check-values-subset.sh` OK (10 app-template HelmReleases, 0 NEVER-key hits), `check-scrape-labels.sh` PASS, `helm template` against the pulled app-template 5.3.0 exit 0 (renders image `…:2.7.0@sha256:431d7ef…`, `strategy: Recreate`, `runAsUser: 568`, Service 9696, PVC `longhorn-strict-local` + group label, `/ping` probes). Unknown #4 from the envelope is settled: `image.digest` **is** schema-legal on 5.3.0 (declared inside `allOf` in `values.schema.json`), so `apps/headplane/base/helm-release.yaml:34-41` is wrong about the pin and qbittorrent's usage is right — out of this slice's surfaces, recorded for a later docs fix.
- L7 (handoff, 2026-11-10, T5 analysis): envelope `odd/prowlarr/handoff/t5-secret-proposal.md`. Prowlarr mints its own API key, and no generator can ingest a value that already lives in a workload (`random:*` generates, `adopt:<OLD>` is intra-record, `preserve`/`human-ceremony` refuse to create, `external:ENV` is env-only with no task feeding it). Decision: contract property `api_key` with `generator: preserve`, `rotationClass: external`, `rotationOwner: prowlarr (app-minted)`, adopted once by the human through `bao kv patch -mount=secret k8s/media/prowlarr api_key=-` (stdin, never argv; `patch` not `put`), then `mise run bao:audit --live`; the `ExternalSecret` lands in the same commit as the contract's effect. Four gaps recorded: no workload→OpenBao ingress, undocumented `preserve` ceremony, audit cannot express "no in-cluster consumer yet", and the cluster write plane has no guarded writer (the host plane has `host-seed.sh`). `host:seed` is explicitly host-plane only and refuses `k8s/*`. Nothing in `secrets/contract.yaml` was written.
- L8 (operator decision relayed 2026-11-10 by a peer session, verbatim): "NADA de CCNP familiar para el arr-stack. Fundamento: las policies de red no gobiernan mounts (los PVC se montan solo intra-namespace por K8s/RBAC; Cilium ve paquetes, no volúmenes) y el repo tiene 0 precedentes de CCNP por familia — las 9 son plataforma, y ccnp-infra-controllers trae nota interna contra reglas anchas heterogéneas. Lo que va en T2: CNP en `media` (allow-arr-family-internal con labels familiares prefijados s/ADR-040) + CNP de egress por workload vía skill design-cilium-policy (los dominios salen de tu T1). Si tu T1 ya asumió CCNP, corregilo antes de escribir manifiestos." → Checked before writing: T1 F6 only *describes* the existing platform CCNPs (baseline default-deny, DNS, metrics ingress); it proposed no family CCNP, and none was written. Applied on T3 (reopened and re-closed, evidence here): `apps/media/base/networking/cnp.yaml` gained the missing **allow-arr-family-internal** ingress rule — `fromEndpoints: [{k8s:io.kubernetes.pod.namespace: media}]` on `9696/TCP`, the ADR-040 namespace sub-prefix standing in for the family because the family shares one namespace by L0.5. Two alternatives rejected in-file with reasons: `app.kubernetes.io/part-of` never reaches pod templates (base labels use `includeSelectors: false`, and no app in this repo sets `includeTemplates`), and an explicit app-name list would silently stop admitting the next *arr app. Scoping stays per-workload egress: the three Prowlarr-owned hosts today, trackers still PENDING the owner's list. Recorded as S7 so the no-family-CCNP constraint is a spec, not folklore. Gates after the edit: `validate-kustomize` PASS 187/0, `validate-kubeconform` 1672 valid / 0 invalid, `check-values-subset` OK, `check-scrape-labels` PASS, `check-namespaces` PASS incl. `[3] selector cross-reference` and `[5] k8s: short-form prefix`.
- L9 (operator decisions relayed 2026-11-10 by a peer session, verbatim). Trackers: "(1) Trackers: ENUMERAR toFQDNs, NO world:443 para Prowlarr. Fundamento: tu set es finito y conocido en config — qBit tiene el lane world por necesidad (habla con peers/trackers arbitrarios + DHT), ese argumento no se transfiere; Prowlarr concentra todas las API keys (máximo valor ⇒ mínimo privilegio); y el 'toil' es fantasma (cambiar indexers ya es un commit de config, la CNP vive al lado). Acción: cuando el operador te pase su lista (públicos + privados con cuenta), derivás dominios y escribís la regla; nada inventado. Solo un indexer con dominios rotativos no-enumerables justificaría excepción documentada, nunca world abierto." Applied as S8 and in the CNP/README prose: the world alternative is gone from both, replaced by "enumerate, per-indexer exception only with a recorded reason". Still waiting on the actual list — the rule itself cannot be written without it. T5: "(2) T5: APROBADO preserve + ceremonia como la proponés (api_key por stdin con patch, put prohibido, audit --live, ExternalSecret en el mismo commit que el efecto del contrato). Condiciones: first-boot tolerante al secreto ausente (deploy → app mintea → extraés por Tailnet → patch → converge → audit → restart → verify por efecto); trigger de re-ceremonia documentado (wipe de sqlite/Recreate ⇒ la key se regenera); el `bao kv patch` lo ejecuta el humano con autorización explícita per-operación (regla root token) — avisá al llegar a T5 y se coordina." All three conditions written into `odd/prowlarr/handoff/t5-secret-proposal.md` and restated in the T5 task line. Nothing in `secrets/contract.yaml` touched, no token fetched.
- L10 (operator instruction relayed 2026-11-10, verbatim): "armá la TABLA CANDIDATA de indexers y presentala para tildar, no elijas por él. Columnas: indexer | clase (público/privado) | dominios derivables de las definiciones Prowlarr Indexers (fuente primaria, cero invención) | nota de calidad/confianza (referencia TRaSH donde aplique). Alcance: set movies-first + anime. Dos datos del operador ya confirmados: Nyaa entra para anime; 1337x es candidato pero verificá vos su dominio actual y estado desde fuentes primarias (el operador duda de su confiabilidad)." Done: candidate table built and handed over at `odd/prowlarr/handoff/t3-indexer-candidates.md` — nothing chosen, nothing written to the CNP. Domains are verbatim `links:` from `Prowlarr/Indexers` (field correction: the YAML uses `type:` + `links:`, not `privacy:`/`baseUrl:`; `legacylinks:` excluded as retired mirrors). Findings that change the shape of the rule: 1337x's doubt is **reachability** (bot-check 403 + the tracker's own PGP-signed status page reporting a sustained IP-blocking attack and the onion switched off), not death — FlareSolverr/proxy territory; The Pirate Bay exposes 18 active links including proxies; AnimeTosho needs a second host (`feed.animetosho.net`) that is not in `links:`; TorrentGalaxy, RARBG, SolidTorrents, SubsPlease, Nyaa Pantsu, AniDex and one HD tracker have **no definition at all** (cannot be added), BitSearch was deleted 2026-04-02; EZTV is TV-only; Kickass is two separate definitions. TRaSH has **no** indexer-selection page (only quality-profile mentions, one of which — the anime profile — says the vast majority of releases are on Nyaa). Waiting on the operator's ticks + his private accounts before deriving the final `toFQDNs` block.
- L12 (2026-11-11, sesión read-only + solo-write odd/tasks, sin exec — skill `workload-decision-review` cargada): data verbatim del operador: T-UI solo-interna (HTTPRoute gw interno + ReferenceGrant molde linkding + CNP ingress solo ns gateway + auth Forms + URL base/bind + DNS interno, NINGUNA ruta externa; 200 con auth, 401/302 sin ella); T-grace `terminationGracePeriodSeconds: 30` (si ya está solo evidencia; rollout limpio sin WAL corrupta); T-restore drill desde backup Longhorn en k3d (timings en Log; si falla reabrir T4); T-trackers base URLs alternativas primero, FlareSolverr diferido como workload separado (lista final por indexer); T-sync-criteria solo criterios (Prowlarr→Radarr sin config manual + búsqueda manual), se ejecutan en slice Radarr. Registrado como S9–S13 / T7–T11; sin manifests, sin exec, sin censos re-medidos en esta sesión por límite explícito del operador.

## Handoff (2026-11-10, cierre de sesión)

**Estado de la rama.** `feat/prowlarr`, 10 commits sobre `forgejo/main`. La rama se puso al día con **merge** (`b2725740`), no rebase: la regla 4 de `docs/conventions/update-strategy.md` lo exige para ramas longevas (>5 commits o >2 días con `main` moviéndose). Un solo conflicto, en el vocabulario del repo, resuelto sumando ambos lados (24 entradas, 0 pérdidas). Backup pre-merge: `backup/pre-merge-prowlarr` @ `2b6a9627`.

**Verificaciones al día de hoy (sobre la rama mergeada).**

| Check | Resultado |
|---|---|
| `check-base-integrity.sh --base forgejo/main --all` | PASS — ancestry PASS, tree-drift PASS, 0 atrás al momento del merge |
| `check-adr.sh --base forgejo/main` | PASS 7/7 sobre 112 ADRs |
| `check-vocabulary.sh` | limpio, 0 hits nuevos |
| `validate-kustomize.sh` | PASS 187 / FAIL 0 |
| `validate-kubeconform.sh` | PASS 187 overlays |
| `check-namespaces.sh` | PASS (33 namespaces) |
| `check-scrape-labels.sh` | PASS |
| `check-odd-plan.sh` | **falla en ~200 planes y falla igual en `forgejo/main`** (verificado en worktree temporal): pre-existente, **0 fallos nuevos** |

**Bloqueos abiertos (los dos son del operador).**
1. **Regla CNP de egress de trackers**: falta su lista tildada de indexers. Sin ella no se escriben dominios; no se inventan.
2. **Cierre de T5**: falta la ceremonia del root token de OpenBao (`kv patch` en un proceso + `bao:converge` + `bao:audit --live`). El `ExternalSecret` aterriza en el mismo commit que el efecto del contrato.

**Hallazgo de cierre, a revisar antes de continuar.** El contrato de payloads que el repo declara MATERIAL (ver `docs/conventions/external-secrets-contract.md`) aparece **modificado y sin commitear**, y **no es de esta slice**: este agente no lo tocó, no lo leyó y no lo commiteó. Hay que decidir si ese cambio es del operador —y se commitea aparte con su ceremonia— o si se descarta. Queda intocado en el árbol.

**Deriva de base a vigilar.** Al cerrar, `forgejo/main` había avanzado **10 commits** más (PRs de observabilidad). El único archivo que ambos lados editaron es `AGENTS.md`; `apps/media/` es **exclusivamente de esta rama** (main tiene 0 archivos ahí), así que el próximo merge debería ser limpio salvo ese archivo. Repetir: merge, `check-base-integrity --all`, gates, y recién entonces PR.

**Fuera de alcance de esta rama.** El trabajo de música (harness, reproductor, tracking) vive en el vault (`feat/musica-harness`) y en `~/code/music-data-acquisition`. No entra acá.

- L13 (2026-11-11, T5 Fase A ejecutada por el humano): contract entry aplicado en `secrets/contract.yaml` (banner `# --- media ---`, `path: k8s/media/prowlarr`, `secretName: prowlarr-secrets`, `keys: api_key: API_KEY` en UPPER por convención de la casa — desvío registrado de la propuesta que decía `api_key` minúscula; el `ExternalSecret` usará `secretKey: API_KEY`). `mise run bao:converge` dio el good-error (`preserve ... must not be generated`, record hueco creado); `bao:audit --live` dio el error esperado (`live-missing-record`, sin manifest todavía) + 1 warning pre-existente (adopt-alias cloudflare). Commit `677f2154` (solo contract, firmado). Fase B (deploy → mint → patch → converge → audit → ExternalSecret → restart → verify) pendiente de merge/deploy del PR.
- L14 (2026-11-11, CI rojo intento 1 de 2): L2 render GATE falló en CI no por el render sino por el gate de contrato dentro del job (`missing-manifest: media/prowlarr-secrets`, run 695 job 2). La secuencia aprobada (manifest en el mismo commit que el efecto del contrato) resultó inaplicable una vez el contrato quedó commiteado solo: CI exige el manifest presente en el PR. Desvío registrado y aceptado: el manifest `apps/media/base/security/external-secret.yaml` (molde qbittorrent, names/refs only, `secretKey: API_KEY` ↔ `remoteRef k8s/media/prowlarr/api_key`, cableado en `base/kustomization.yaml`) aterriza como commit follow-up en el mismo PR. Local: `validate-secrets-contract.sh` PASS (0 errores, 2 warnings pre-existentes allowlisted), kustomize 188/0, kubeconform 1691/0. El ESO quedará un-synced hasta la adopción Fase B; nada lo referencia (condición a).
- L15 (2026-11-12, T5 vault-side cerrada + probe fix): keys `["api_key"]`, `bao:converge` = `Nothing to converge, preserved=41`, `bao:audit --live` = 0 errores + 1 WARN pre-existente (adopt-alias cloudflare), ESO `prowlarr-secrets` = `SecretSynced True`. El `rollout restart` expuso probes rotos: `httpGet :9696/ping` da 400 x11 porque el HostFilteringMiddleware rechaza el Host del kubelet (IP del pod); por `localhost` da 200 (curl/wget existen en la imagen LSIO). Fix en `apps/media/base/helm-release.yaml`: liveness+readiness a `exec: /usr/bin/curl -fs http://localhost:9696/ping` (commit `16b57126`, firmado; kustomize 188/0, kubeconform 1691/0, values-subset OK; `helm template` no corre acá, registry 404 al tirar el OCI). Verify por efecto (`curl -H "X-Api-Key: $KEY" .../api/v1/system/status` = 200) pendiente del reconcile post-merge de este fix.
