# known-red-baseline — classify the L2/L3 known-red baseline by cause

L2 (`validate-kustomize.sh`) reports PASS 133 / FAIL 8, L3 (`validate-kubeconform.sh`) reports
FAIL 18 / PASS 115, and both are hard merge GATES (`.forgejo/workflows/pr-gate.yaml:149-151,177-179`),
so no PR can merge today. Both layers were regenerated from the scripts and reconciled line by line:
the 26 failures are **5 + 3 distinct causes**, not 26 defects — split into genuinely invalid manifests
and validator gaps, with zero upstream-chart debt.
Branch `fix/known-red-baseline` from `forgejo/main` @ `38001a4c` (created with `wt`, worktree
`~/workspaces/homelab.fix-known-red-baseline`; baseline re-measured there, identical to this doc).
Delivery: `ask-on-risk` — one PR, two commit families (validator vs manifests, S3), forecast ≈250
authored lines, under the 400-line chain trigger. Test runner:
`bash tests/scripts/test-validate-classification.sh` (created by T9; none existed), plus the gates
themselves: `bash scripts/validate-kustomize.sh`, `bash scripts/validate-kubeconform.sh`.

## Problem

Required reads done first: `docs/guides/testing-and-validation.md` (L2/L3 are gates, L6 needs a
cluster), `docs/conventions/kustomize-overlays.md` (§3 overlay shapes, §4 stub-only-in-production),
`docs/conventions/external-secrets-contract.md` + ADR-088 (§6 rejects SOPS only as a *Tofu payload*
store, not as an in-cluster delivery vehicle), ADR-029 (Accepted) and ADR-071 (Accepted, Option A,
2026-10-16: alerting-plane credentials MUST be FluxCD-native SOPS/Age, with a placement clause naming
`apps/observability/ntfy/**` and the alerting-plane Secrets), ADR-090 (RDD off for this clone, TDD on
`scripts/validate-*`), `docs/conventions/ci-workflow-standard.md` (`ATHANOR_CI_GATE` carries no
strictness — it only keeps workstation key material out of CI), and both validator scripts.

**Baseline regenerated, zero drift** (S1): L2 → `PASS: 133 | FAIL: 8 | SKIP (empty): 3`, exit 1;
L3 → `FAIL overlays: 18 | PASS overlays: 115 | SKIP (build): 8 | SKIP (empty): 3`, exit 1, bundle
`1194 resources … Invalid: 19`. The 38 L3 attribution occurrences (32 × `additional properties 'sops'
not allowed`, 2 × `additional properties 'spec' not allowed`, 4 × `linkding-db`) come from **5 distinct
artifacts**. Measured twice — harness worktree and execution worktree at `38001a4c` — identical.

**Order (decided, not arbitrary).** The gates are independent CI jobs, so either order merges; but L3
*skips every overlay whose `kustomize build` fails* (`scripts/validate-kubeconform.sh:73-79`), so fixing
L2 **expands L3's rendered surface** by the 8 currently-skipped dirs. L3-first would leave its green
untrustworthy and force a second L3 round once L2 landed. Therefore: L2 causes first (all dead-tree,
zero live-cluster effect — lowest risk first), then L3 causes over the final surface. Inside each family,
validator commits and manifest commits stay separate (S3).

### L2 render — 8 failures, 5 causes

| # | Cause | Class | Evidence | Live? |
|---|---|---|---|---|
| C1 | `keda/base/kustomization.yaml` is a **byte-identical copy of blocky's** file (sha256 `a67942bc…` = `…/networking/blocky/base/kustomization.yaml` = `…/blocky-ui/base/kustomization.yaml`): `namespace: blocky` (`:4`), `blocky-config` generator over a nonexistent `config.yaml` (`:12-15`), blocky name/instance labels (`:24-26`), keda's own `observability/*` + `repository-oci.yaml` unlisted; `repository-oci.yaml` is **0 bytes** so `chartRef.name: keda-oci-chart` has no source; `keda/README.md` is blocky's DNS essay. **Root cause is not the copy-paste**: `33c1ddcf` (2026-10-08, "remove KEDA from extended controllers") deliberately deleted this whole tree, and `cc36b50d` (2026-10-19, a 100+ file re-land from a stale branch committed as "docs(adr): add the secret payload contract record") **resurrected it verbatim**. | (a) real — accidental re-land | `…/keda/base/kustomization.yaml:1-31`, `…/keda/base/repository-oci.yaml` (0 bytes), `…/keda/base/helm-release.yaml:5-11`; `git log --diff-filter=A -- …/keda/base/helm-release.yaml` → `cc36b50d` | dead (`…/extended/system/kustomization.yaml:6` comments out `./keda/production/`) |
| C2 | `…/extended/system/kustomization.yaml` is **comment-only** (all resources commented, `#TODO: deploy KEDA!`): zero declared resources, which kustomize rejects as "kustomization.yaml is empty" while the script's emptiness test is size-based. | (b) validator mechanism | `…/extended/system/kustomization.yaml:1-7` vs `scripts/validate-kustomize.sh:39-42` | dead (`…/extended/kustomization.yaml:9` comments out `./system`) |
| C3 | Two app-root files named `kustomization.yaml` are **Flux Kustomization CRs**, not kustomize configs — and **byte-identical to each other** (sha256 `410ca98e…`), carrying `metadata.name: cert-manager-crds` and `spec.path: ./infrastructure/crds/cert-manager`, a path that does not exist (`infrastructure/crds/` holds `external-snapshotter`, `flux-operator`, `gateway-api`, `system`). | (b) filename collision + (a) wrong identity/path | `infrastructure/controllers/core/security/cert-manager/kustomization.yaml:4-18`, `…/extended/security/trust-manager/kustomization.yaml:4-18` (same sha), `ac1f3ab1` | dead: aggregators reference `production/` (`…/core/kustomization.yaml:6`, `…/extended/security/kustomization.yaml:6`) |
| C4 | velero `base/` has **no `kustomization.yaml` at all** (`helm-release.yaml`, `namespace.yaml`, `repository-helm.yaml`, `security/`, `storage/` sit unassembled), and `base/storage/kustomization.yaml` declares an **empty `resources:`** — a shape §4 allows only in `production/`, and here with zero manifests behind it. Scope-protected: ADR-082 is **Proposed**, `odd/tasks/velero-backup-track.md:6-8` says "Do NOT branch a worktree or edit manifests from this file until the Open Questions below are resolved". | (a) real, unfinished | `…/velero/base/` (listing), `…/velero/base/storage/kustomization.yaml:5`, `…/velero/production/kustomization.yaml:5-6`, `docs/adr/082-velero-kopia-backup-plane.md:5`, `odd/tasks/velero-backup-track.md:6-8` | dead (`…/extended/storage/kustomization.yaml:7-8` comments velero out) |
| C5 | `infrastructure/kustomization.yaml` references three directories that do not exist — `sources/`, `storage/`, `gateway-api/` (only `controllers/` resolves) — the fossil of the pre-`70983ca9` (2026-03-10) topology. No Flux `spec.path` resolves to `./infrastructure`. | (a) real, dead reference | `infrastructure/kustomization.yaml:5-8` vs `ls infrastructure/` | dead: five entrypoints are the specific subpaths (`clusters/athanor/01-crds.yaml:18`, `02-…:18`, `03-…:21`, `04-…:21`, `05-…:22`) |

**Every L2 failure is outside the live Flux tree** (each one's aggregator entry is commented out, or the
file is not a layer a `spec.path` resolves to): L2 red is dead-tree debt with zero live blast radius.
Three of the five causes are fixed by *deletion* — C1 restores the removal `33c1ddcf` already decided,
C3 and C5 remove files that are duplicated or reference topology that never existed. None of those
deletions lowers a count by exclusion: each removes the artifact that produced the failure.

### L3 schema — 18 failing overlays, 3 causes

| # | Cause | Class | Evidence | Live? |
|---|---|---|---|---|
| C6 | **SOPS envelope reaches the strict schema.** `sops:` is a top-level key of the rendered Secret document; `-strict` (`scripts/validate-kubeconform.sh:49`) rejects it. Three files account for all 32 occurrences: `ntfy-server-auth`, `ntfy-auth`, `ntfy-webhook-auth`. They are **correct by construction**: Flux strips the envelope at reconcile and all three layers wire `spec.decryption.provider: sops`. They are **doctrine, not debt** — ADR-029 + ADR-071 Option A *require* SOPS on the alerting plane (ESO is explicitly rejected there; the ADR-071 placement clause authorizes `apps/observability/ntfy/**`), so migrating them to ExternalSecret would *introduce* an ADR violation. | (b) validator gap | `apps/observability/ntfy/base/security/ntfy-server-auth.yaml:22`, `infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/ntfy-auth.yaml:13`, `infrastructure/controllers/extended/observability/victoriametrics/base/security/ntfy-webhook-auth.yaml:13`; decryption wired at `clusters/athanor/02-controllers-core.yaml:25`, `03-controllers-extended.yaml:25`, `05-applications.yaml:26` | **live** (`apps/kustomization.yaml:27`; the other two are core/extended controllers) |
| C7 | `ClusterRole` declares `spec: rules:` — a ClusterRole has top-level `rules`, no `spec`. | (a) real | `infrastructure/controllers/core/security/agent-observer/base/rbac.yaml:18-25` (header `:3-6`: "intentionally not yet referenced by any Kustomization above it") | dead |
| C8 | `Cluster linkding-db` puts `retentionPolicy` **inside** `barmanObjectStore`; CNPG moved it to `spec.backup.retentionPolicy`. **Confirmed against the live CRD** (`clusters.postgresql.cnpg.io` v1, operator image `1.30.1`): `spec.backup.properties` = `[barmanObjectStore, retentionPolicy, target, volumeSnapshot]`; `barmanObjectStore.properties` = 11 keys **without** `retentionPolicy`. The live, passing forgejo Cluster already uses the correct location. | (a) real | `apps/linkding/base/storage/database-postgres.yaml:53-55` vs `apps/forgejo/base/storage/database-postgres.yaml:78-79`, `schemas/postgresql.cnpg.io/cluster_v1.json`, chart `0.29.1` (`…/cloudnative-pg/base/repository-oci.yaml:14`) | dead (`apps/kustomization.yaml:26` comments linkding out) |

C6 alone produces 15 of the 18 failing overlays (ntfy crosses three layers, so each layer and its
parents inherit it); C8 produces 2, C7 produces 1.

### (c) upstream chart debt: none in these 26 failures

The only (c) present is already neutralized at script level: `-skip=VMProbe,VMSingle`
(`scripts/validate-kubeconform.sh:53`) exists because the CRDs-catalog schemas for those two kinds are
stale (comment `:12-21`). That skip is blanket — a latent hole of the same family as C6 (a genuinely
broken VMProbe would pass) — but it is out of scope and must not be widened.

### What cannot be measured without a cluster (and the measurement proposed)

1. **CLOSED 2026-10-21.** CRD reality vs vendored schema: measured live (`clusters.postgresql.cnpg.io`
   v1, operator `1.30.1`) — `spec.backup.retentionPolicy` exists, `barmanObjectStore.retentionPolicy`
   does not. The vendored schema agrees, so C8 is (a) by the cluster's own authority.
2. **That the three SOPS Secrets really land.** Whether layers 02/03/05 are `Ready=True` *with*
   `spec.decryption` active, i.e. the envelope is truly stripped on-cluster. Proposed: read the owning
   Kustomization conditions plus the Secret **existence and key names only** (`-o go-template`), never
   `.data` — per AGENTS.md a value is never printed or derived. (T10)
3. **That the dead tree is dead.** The L2 evidence is git-only. Proposed:
   `kubectl get kustomizations.kustomize.toolkit.fluxcd.io -A -o custom-columns=NAME:.metadata.name,PATH:.spec.path`
   to confirm no `spec.path` points at `./infrastructure` or the velero/keda app roots, and to see
   whether an orphan `cert-manager-crds` Kustomization exists from a hand-apply. (T10)
4. **Native schema currency.** `-schema-location=default` resolves `master-standalone-strict` schemas
   (`scripts/validate-kubeconform.sh:54`), not the cluster's minor version, so "invalid" can mean "valid
   for 1.x but not for a future master". Proposed: `kubectl version` against the resolved schema URL. (T10)
5. **Chart-rendered correctness for keda/velero/trust-manager.** Needs a chart pull/`helm template`, not
   a cluster. Moot for this feature: no chart configuration is added — keda is deleted (C1) and velero
   is parked (C4).

## Specs

- **S1** "Regenerá ambos con los scripts y compará contra estos números ANTES de proponer nada." Check: both scripts re-run from the branch and diffed against `PASS: 133 | FAIL: 8 | SKIP (empty): 3` and `FAIL overlays: 18 | PASS overlays: 115`; reproduced twice, zero drift (Problem).
- **S2** "Clasificá cada una de las dos capas en causas distintas, con evidencia file:line: (a) manifiesto realmente inválido; (b) hueco del validador (p.ej. el sobre SOPS que llega al schema strict, o el schema de CNPG que no se resuelve); (c) deuda de chart upstream." Check: every one of the 8 L2 and 18 L3 failures carries exactly one class and one `file:line`; the tables above are that check.
- **S3** "La distinción (a) vs (b) es el corazón del plan: arreglar el validador y reescribir 32 manifiestos son features distintas." Check: validator changes (T1, T2) touch no manifest and manifest changes (T3-T8) touch no script; the PR body groups them as two commit families and no commit mixes them.
- **S4** "Los números tienen que bajar POR CAUSA, no por exclusión." Check: T9's negative control proves a genuinely invalid Secret and a misplaced Flux CR still fail after T1/T2, and the before/after differential shows only the intended overlays changing state.
- **S5** "No tocar el plumbing de CI (runner, workflows, imágenes), no borrar manifiestos para bajar números, no sed masivo, no "arreglar" keda/velero/cert-manager sin leer el chart." Check: no `sd`/`sed` rewrite; each deletion is named in a task with its git evidence (C1, C3, C5) or its convention basis (C4) and no chart value is invented. The clause forbidding CI plumbing was superseded by explicit authorization (L19): two harness steps were added inside the existing jobs, with no runner, image, action, job or toolchain change.
- **S6** "Decime explícitamente qué NO sabés medir hoy sin cluster y qué medición proponés." Check: items 2-4 of Problem §"What cannot be measured" each name the exact command; item 1 is closed with a live measurement.
- **S7** "READ-ONLY. Podés explorar, medir, clasificar y escribir UN plan ODD. NO edites manifiestos, NO toques el cluster, NO abras PR, NO crees worktrees. Si querés implementar, pedilo y esperá." Check: honored during the read-only phase (this doc was the only write, no branch/cluster/PR command); the phase ended when the user authorized implementation, branch, and the cluster read in L6.
- **S8** "NO lo commitées: es draft hasta que yo autorice implementación." Check: honored — the draft was never committed in the read-only phase; it becomes the branch's first commit only after authorization (L6).
- **S9** "Modelos permitidos: deepseek-v4.1-flash-1017 o glm-5.3-flash wafer. Nunca muse-spark." Constraint on any worker this feature delegates to; no delegation is needed at this size.
- **S10** "Leé antes de proponer: docs/guides/testing-and-validation.md, docs/conventions/ (kustomize-overlays, external-secrets-contract), ADR-088 e INDEX, y los dos scripts." Check: done before any task existed; the ADR-029/ADR-071 read is what flipped C6 from "3 manifests to migrate" to "(b) validator gap" — doctrine, not the count, decided the class.
- **S11** Acceptance: both gates exit 0 with no `-skip` widened, no CI plumbing touched, and every removed overlay attributable to a cause above.

## Tasks

- T1 [x] S2,S3,S4 — L3: strip the `sops` envelope from the rendered bundle before `kubeconform`, so doctrine-sanctioned SOPS Secrets validate as the documents Flux actually applies; do **not** migrate the three Secrets to ESO. Route: inline (one script + fixtures). RED first: a SOPS-wrapped fixture must fail today. — commit `ed6297b8`.
- T2 [x] S2,S4 — L2: replace the size-based emptiness test (`scripts/validate-kustomize.sh:39`) with a semantic "declares no resources" rule that classifies 0-byte and comment-only files as parking (SKIP, reported), and a rule that a `kustomization.yaml` holding a Flux Kustomization CR is a targeted FAIL (`rename: a Flux CR named kustomization.yaml shadows the kustomize config and can never be built`). Decision recorded: FAIL for the CR (a placement error must stay loud), SKIP for parking (the sanctioned stub is `resources: []`, and an unreferenced parked file cannot break a parent). Route: inline. RED first. — commit `400d9ea6`.
- T3 [x] S2 — `agent-observer` ClusterRole: `spec.rules` → top-level `rules` (`rbac.yaml:24-25`). Route: inline. — commit `6da9ac48`.
- T4 [x] S2 — linkding Cluster: `retentionPolicy` from `barmanObjectStore` to `spec.backup` (`database-postgres.yaml:53-55`), matching the live CRD and the forgejo form. Route: inline. — commit `94240731`.
- T5 [x] S2,S5 — keda: delete `infrastructure/controllers/extended/system/keda/` (restores `33c1ddcf`; the tree exists only because `cc36b50d` re-landed it), keeping the aggregator's `#TODO: deploy KEDA!`. Route: inline (deletion authorized in L6; git history is the evidence). — commit `1d9ae678`.
- T6 [x] S2,S5 — velero: `production/kustomization.yaml` becomes the sanctioned `resources: []` not-adopted stub (ADR-082 Proposed, track draft); drop `base/storage/` (empty `resources:`, zero manifests, illegal in `base/`). No velero manifest is assembled or configured. Route: inline. — commit `556b73a2`.
- T7 [x] S2,S5 — delete the two app-root Flux Kustomization CRs named `kustomization.yaml` (byte-identical, `metadata.name: cert-manager-crds`, nonexistent `spec.path`); a CRD-sync Kustomization belongs in `clusters/` with a real path if ever wanted. Route: inline. — commit `d491fce4`.
- T8 [x] S2,S5 — delete `infrastructure/kustomization.yaml` (fossil of the pre-`70983ca9` topology; no Flux `spec.path` resolves to `./infrastructure`). The comment-only `extended/system` aggregator needs **no edit**: T2 classifies it as parking and its TODO survives. Route: inline. — commit `1480c750`.
- T9 [x] S4,S3 — `tests/scripts/test-validate-classification.sh`: fixtures proving (a) a SOPS-wrapped Secret passes L3 **and** a secret with an unknown field still fails, (b) comment-only/0-byte kustomizations are parking while a misplaced Flux CR is a targeted FAIL; plus the before/after differential of both scripts. Route: inline (TDD; ADR-090 §5 puts `scripts/validate-*` under TDD while manifests stay on the L1→L4 ladder). — commit `400d9ea6+ed6297b8`.
- T10 [x] S6 — execute the three remaining cluster-only measurements (Problem items 2-4), read-only, and record results. Route: inline (pending: cluster authorization is granted per L6, run at close). — commit `live, no commit`.
- T11 [x] S4,S5 — docs: `docs/guides/testing-and-validation.md` (L2/L3 class vocabulary) and `docs/conventions/kustomize-overlays.md` §3/§4 ("builds every non-empty kustomization it finds" becomes false) updated to the new rules; no CI plumbing touched. Route: inline. — commit `eb368440`.

## Log

- L1 (user, verbatim, 2026-10-21): "## Regla de esta sesión
   READ-ONLY. Podés explorar, medir, clasificar y escribir UN plan ODD. NO edites manifiestos,
   NO toques el cluster, NO abras PR, NO crees worktrees. Si querés implementar, pedilo y esperá.
   Modelos permitidos: deepseek-v4.1-flash-1017 o glm-5.3-flash wafer. Nunca muse-spark.

   ## Contexto ya resuelto (NO re-investigar)
   El CI de Forgejo quedó FUNCIONAL ayer, verificado por efecto (tasks 907-920):
   5 de 7 jobs verdes; L2 y L3 fallan con exactamente el baseline local. Mergeado y vivo:
   --url y DEFAULT_ACTIONS_URL = https://forgejo.athanor.local:9443/, CA interna en la imagen
   pineada (debian-runner@sha256:db03dace…), --dns=192.168.100.242, sentinel ATHANOR_CI_GATE=1
   a nivel workflow. Doc: docs/guides/ci-runner-images.md y docs/conventions/ci-workflow-standard.md.
   Para leer logs de jobs sin drift: /data/actions_log/<owner>/<repo>/<xx>/<task>.log.zst en el pod
   de Forgejo + zstd -d. Ojo: esta terminal hard-wrapea one-liners largos; confirmá toda medición.

   ## Baseline medido (referencia, NO es "verde")
   scripts/validate-kustomize.sh    → PASS 133 | FAIL 8 | SKIP (empty) 3
     FAIL: infrastructure; …/core/security/cert-manager; …/extended/security/trust-manager;
           …/extended/storage/velero/base/storage; …/extended/storage/velero/production;
           …/extended/system; …/extended/system/keda/base; …/extended/system/keda/production
   scripts/validate-kubeconform.sh  → FAIL overlays 18 | PASS 115 | SKIP (build) 8 | SKIP (empty) 3
     38 recursos inválidos: 32 × "additional properties 'sops' not allowed",
     2 × "additional properties 'spec' not allowed", y linkding con schema file:// de CNPG.
   Regenerá ambos con los scripts y compará contra estos números ANTES de proponer nada.

   ## Lo que necesito de vos
   1. Clasificá cada una de las dos capas en causas distintas, con evidencia file:line:
      (a) manifiesto realmente inválido; (b) hueco del validador (p.ej. el sobre SOPS que llega
      al schema strict, o el schema de CNPG que no se resuelve); (c) deuda de chart upstream.
      La distinción (a) vs (b) es el corazón del plan: arreglar el validador y reescribir 32
      manifiestos son features distintas.
   2. Leé antes de proponer: docs/guides/testing-and-validation.md, docs/conventions/
      (kustomize-overlays, external-secrets-contract), ADR-088 e INDEX, y los dos scripts.
   3. Escribí odd/tasks/known-red-baseline.md (todas las S# citando mis palabras textuales, tareas
      T1..Tn con Route:, Log con L1 = este prompt) y pasame el resumen en 10 líneas.
      NO lo commitées: es draft hasta que yo autorice implementación.
   4. Decime explícitamente qué NO sabés medir hoy sin cluster y qué medición proponés.

   ## No-goals
   No tocar el plumbing de CI (runner, workflows, imágenes), no borrar manifiestos para bajar
   números, no sed masivo, no "arreglar" keda/velero/cert-manager sin leer el chart. Los números
   tienen que bajar POR CAUSA, no por exclusión."
- L2 (evidence, 2026-10-21): baseline reproduced with zero drift in two worktrees. L2 `PASS: 133 | FAIL: 8 | SKIP (empty): 3`; L3 `FAIL overlays: 18 | PASS overlays: 115 | SKIP (build): 8 | SKIP (empty): 3`, bundle `Invalid: 19`. The 38 occurrences collapse to 5 distinct artifacts (3 SOPS Secrets, 1 ClusterRole, 1 CNPG Cluster) — a count is not a defect list.
- L3 (decision, 2026-10-21): C6 classified (b), not (a), on doctrine rather than convenience. ADR-029 (Accepted) plus ADR-071 (Accepted, Option A, 2026-10-16) require FluxCD-native SOPS for alerting-plane credentials and reject ESO there; the placement clause authorizes SOPS under `apps/observability/ntfy/**`. Migrating those three Secrets to ExternalSecret would *introduce* an ADR violation. The strict schema validates pre-decryption output, so the gap is the validator's. Corollary: while this gap stands the L3 gate can never be green while doctrine is followed.
- L4 (evidence, 2026-10-21): the keda family is an **accidental re-land**, not a repair job. `git log --diff-filter=A` shows `cc36b50d` ("docs(adr): add the secret payload contract record") re-created `keda/base/{helm-release,kustomization}.yaml` after `33c1ddcf` ("remove KEDA from extended controllers", 2026-10-08) deleted them. `3b86f612` was a pure R100 rename, so the blocky copy-paste predates the move. Repairing the copy would maintain manifests whose removal was the last explicit decision → T5 becomes a deletion.
- L5 (state, 2026-10-21): no ".skip" is widened and no manifest is deleted to move a count (S4). Every deletion has its own cause: C1 restores `33c1ddcf`, C3 removes byte-identical duplicates with a nonexistent path, C5 removes references to directories that never existed after the 2026-03 refactor, C4 parks an app whose ADR is still Proposed. Nothing was committed, pushed, or created during the read-only phase (S7/S8).
- L6 (user, verbatim, 2026-10-21): "1: autorizo, pero el orden te lo dejo a vos, analizalo thoroughly y elegí el mas optimo. \n2: tambien las autorizo, hay que hacer cleanup y/o refactor. \nAlgo mas necesitas? para comprobar si cluster.postgresql.cnpg.io acepta esa spec, quieriealo, o fetchea internet, te autorizo a eso tambien."
- L7 (decision, 2026-10-21): implementation, worktree creation, the three deletions and the cluster read are authorized. Order chosen L2 → L3 for the coupling above. One PR, two commit families: ~250 authored lines is under the 400-line chain trigger, and splitting into chained PRs would double the ceremony without shrinking the review surface.
- L8 (evidence, 2026-10-21): CNPG question closed against the cluster, not the internet: CRD `clusters.postgresql.cnpg.io` (note the plural — `cluster.postgresql.cnpg.io` does not exist) v1, operator image `ghcr.io/cloudnative-pg/cloudnative-pg:1.30.1`; `spec.backup` exposes `retentionPolicy`, `barmanObjectStore` does not. C8 stays (a); the vendored schema is in sync with the deployed CRD on this field.
- L9 (evidence, 2026-10-21): the commit slice counter reports 153k authored lines because it measures against `origin/main` (the codeberg mirror, far behind). The real slice against the delivery base is `git diff --stat forgejo/main...HEAD` — after the plan commit: 1 file, +170. Recorded so the warning is answered with evidence, not ignored.
- L10 (evidence, 2026-10-21): T10 items 2 and 3 measured live. No `keda` namespace, no KEDA CRDs, no `velero` namespace, and no orphan `cert-manager-crds` Kustomization: the deletions below have no cluster effect. The six applied `spec.path` values are `clusters/athanor`, `./infrastructure/crds`, `./infrastructure/controllers/core`, `./infrastructure/controllers/extended`, `./infrastructure/configs`, `./apps` — none is `./infrastructure`, which confirms C5 is dead.

- L11 (evidence + process, T2, 2026-10-21): the L2 walker is now semantic: 0 bytes, comments/blanks only, or boilerplate plus a bare `resources:` is `SKIP (empty placeholder)`; a `kustomization.yaml` holding a Flux Kustomization CR fails before any build with the reason and the fix; `resources: []` still builds, so the sanctioned stub stays a PASS. The delegated worker **corrected my handoff**: the literal rule I gave it (filter `/^\s*(#|$)/`) would not have classified the real `extended/system` file, which keeps non-comment `apiVersion:`/`kind:`/`resources:` lines — it implemented the plan's semantic rule instead and pinned both readings. TDD evidence: RED 3/6 cases failed against the old script (comment-only, the real shape, misplaced CR), GREEN 6/6. Differential, old script vs new script on this branch tree: exactly one line differs (`extended/system` FAIL → SKIP), exit 1 → 0, everything else byte-identical. Repo-wide L2: `PASS: 134 | FAIL: 0 | SKIP (empty): 4`. Handoff envelope (T2): `odd/known-red-baseline/handoff/l2-walker`.

- L12 (evidence, T3, T4, T5, T6, T7 and T8, 2026-10-21): the five non-script causes are closed, and three of them were closed by deleting what generated the failure: the KEDA tree `cc36b50d` had re-landed (restoring `33c1ddcf`), the two byte-identical Flux CRs named `kustomization.yaml`, and the pre-`70983ca9` root aggregator. velero's production overlay became the sanctioned `resources: []` stub because ADR-082 is Proposed and its track says not to edit its manifests; its contentless `base/storage` stub was dropped. agent-observer's ClusterRole moved `rules` out of `spec` (3/3 valid before, 3/3 after) and linkding's `retentionPolicy` moved onto `backup` (14 resources: 13 valid + 1 skipped before, 13 valid + 1 skipped after). Live verification for all of them: no `keda` namespace, no KEDA CRDs, no `velero` namespace, no orphan `cert-manager-crds` Kustomization, and the six applied `spec.path` values match the six layers — so nothing here had cluster effect. Handoff envelope (T3, T4, T5, T6, T7, T8): `odd/known-red-baseline/handoff/l2-manifests`.

- L13 (evidence, T1, 2026-10-21): the SOPS strip is textual and indentation-bounded (`strip_sops()` awk: a column-0 `sops:` key, its indented children, ended by the first non-indented line or `---`), applied to the bundle **and** to the per-overlay attribution pipeline so both phases validate the same text. No YAML re-serialization, no new tool, no manifest and no CI change. TDD: `tests/scripts/test-validate-kubeconform-sops.sh` RED 2/4 (the SOPS Secret rejected; a broken body hidden behind its envelope), GREEN 4/4. The negative controls are the point: an unknown non-sops field and a list-typed `stringData` still fail, so counts fell by cause and not by exclusion. Repo-wide L3: `PASS: 134 overlays | SKIP (build): 1 | SKIP (empty): 3`, `Invalid: 19 -> 0`, exit 0. Handoff envelope (T1): `odd/known-red-baseline/handoff/l3-sops`.

- L14 (evidence, T10, 2026-10-21): the last cluster question is closed, by effect and without reading a value. All six Kustomizations are `Ready=True`; `spec.decryption.provider: sops` is present on exactly layers 02, 03 and 05 and absent on 01, 04 and flux-system, matching where the SOPS files live. The three envelope-carrying Secrets exist with their expected key names only — `flux-system/ntfy-auth` → `headers`; `victoriametrics/ntfy-webhook-auth` → `token`; `ntfy/ntfy-server-auth` → `NTFY_AUTH_ACCESS`, `NTFY_AUTH_TOKENS`, `NTFY_AUTH_USERS` (key names via `-o go-template`, never `.data`). That is the proof C6 needed: the envelope never reaches the API server, so the strict schema was rejecting a pre-decryption artifact. Handoff envelope (T10): `odd/known-red-baseline/handoff/measurements`.

- L15 (evidence + residual, T11, 2026-10-21): `testing-and-validation.md` now states L2's three outcomes and that L3 validates the post-SOPS document; `kustomize-overlays.md` §3 no longer claims the walker builds "every non-empty kustomization" and now says to prefer `resources: []` over an empty file. **Residual, not fixed and not hidden:** `scripts/validate-kubeconform.sh` still has its own size-based emptiness test, so `infrastructure/controllers/extended/system` is labelled `SKIP (build)` there while L2 correctly calls it `SKIP (empty placeholder)`. That is consistent with the L3 header's stated doctrine (it defers classification to L2) and it cannot mask a misplaced Flux CR, because the L2 gate fails that case loudly first. Sharing one classifier between the layers is a follow-up, not part of this cause set. Handoff envelope (T11): `odd/known-red-baseline/handoff/docs`.

- L16 (evidence, T9, 2026-10-21): the anti-regression harness exists and bites. `tests/scripts/test-validate-classification.sh` (L2, 6 cases) and `tests/scripts/test-validate-kubeconform-sops.sh` (L3, 5 cases) run in plain bash over `mktemp -d` fixtures, assert exit code plus exact class/summary lines, and each was observed RED against the base script and GREEN against the branch one. Both carry an explicit negative control (`e`: a real render error still FAILs; `b`/`c`: an unknown field and a broken body still FAIL), which is what makes S4 auditable: the numbers fell because the causes were classed correctly, not because a check was widened. They were deliberately **not** wired into CI at that point — S5 forbade touching workflows — so they started as a manual harness; L20 supersedes that after explicit authorization. Handoff envelope (T9): `odd/known-red-baseline/handoff/tests`.

- L17 (verification + advisory, 2026-10-21): an independent read-only verifier ran over the whole committed range, prompted by a read-only `assess` that returned `nativeRisk: high` and, after escalating item 2 (the diff touches a ClusterRole), required a separate verifier. Verdicts: **C-A PASS** (both gates exit 0 with the claimed lines), **C-B PASS** (no unintended weakening: on its own fixtures the broken-path render, the unknown-field Secret and the list-typed `stringData` all still fail identically; only the intended classifications move), **C-C PASS** (the re-land history holds, nothing references a deleted path, aggregators still resolve), **C-D PASS** (the six apiGroups/resources/verbs pairs identical base vs branch; `30d` preserved), **C-E PASS** (both harnesses green, both RED against the base scripts, none wired into CI). It found **no evidence that the numbers fell by exclusion**. Advisories accepted as follow-ups, not fixed here: (i) the two harnesses are not executed by CI — wiring them is a CI-plumbing change this feature's S5 excludes; (ii) L2 and L3 disagree on the label for a parking file (already recorded in L15); (iii) it proposed a repo-wide dangling-reference guard, declined here with a reason: a resurrected tree of that shape already fails L2 loudly, and a text-level reference check would false-positive on commented aggregator lines. One of its three probes was already covered (the boilerplate-retaining placeholder is case `c2`); the multi-document probe was added — and pinning it exposed a real flaw in my own test, see L18. Handoff envelope (verification): `odd/known-red-baseline/handoff/verify`.

- L18 (evidence + process, 2026-10-21): the new multi-document case initially passed against a broken strip, because kustomize sorts rendered documents and the SOPS Secret was named last, so the envelope sat at the end of the stream where a swallow mutation drops nothing. Fixed by naming the SOPS document to sort first (`aaa-`/`zzz-`) and proved by mutation: reverting the boundary reset in `strip_sops()` makes cases (c) and (e) fail; against the pre-change script the harness reports `FAILED CASES: 3` (a, c, e) while both negative controls still pass. Recorded because a test that cannot fail is decoration, and the first version was exactly that.

- L19 (user, verbatim, 2026-10-21): "si, pusheá y abri PR/ \n2: si, cablea los harness al gate de CI"

- L20 (evidence, 2026-10-21): both authorizations executed. The harnesses are now gate steps inside the jobs that own them — `L2 walker classification tests (GATE)` before `L2 kustomize build`, `L3 SOPS strip tests (GATE)` before `L3 kubeconform` — deliberately **inside** the existing jobs rather than as a new one: no extra job on the single-node runner, no duplicated mise install, and a rule regression now fails with its own name instead of hiding inside a gate failure. `ATHANOR_CI_GATE=1` is exported in both new steps, both run through `mise exec --`, and the scoped toolchain lists already carry `kustomize`/`kubeconform`, so no toolchain, action, runner image or job topology changed. Verified: `yamllint -c .yamllint` clean, the workflow parses with the expected step order, and both harnesses pass through `mise exec --` exactly as CI will invoke them. This closes advisory (i) from L17 and supersedes the CI clause of S5 by explicit user authorization, recorded here rather than silently. Handoff envelope (CI wiring): `odd/known-red-baseline/handoff/ci-wiring`.

- L21 (review + fix round, 2026-10-22): fresh-session review of PR #107 (head `0bbfcc8f`, base `forgejo/main` `3f2c3948`). Verdict **APPROVE**, no functional defect, three MINOR. Measured independently, not taken from the PR body: L2 `PASS: 134 | FAIL: 0 | SKIP (empty): 4`; L3 `1194 resources — Valid: 1057, Invalid: 0`; both harnesses green, L2 also through `mise exec --`; the base scripts run against the branch tree give L2 `FAIL: 1` (only the `extended/system` classification line) and L3 `FAIL overlays: 15`, all `additional properties 'sops' not allowed` — the differential that proves the count fell by cause; mutating the strip boundary (removing `skip && /^[^[:space:]]/`) makes harness cases c and e fail, so the anti-regression cases bite; the CNPG vendored schema and the `cc36b50d` re-land history both confirm their causes. Fix round in this commit: (1) the "known-red base" claim this feature invalidates is removed from the pre-merge hook header, the workflow header, `pr-standard.md`, `worktree-workflow.md` and the PR template; (2) L16 no longer claims the harnesses are unwired — it points at L20; (3) the strip's real limit is now documented instead of implied away. Follow-up **F1 (open, not started)**: the strip is document-scoped, not layer-aware, so a SOPS file misplaced under 01-crds/04-configs/flux-system would pass L3 and only fail at reconcile; a guard needs the validator to map each overlay to its Flux layer and read `spec.decryption`, which is new gate semantics with its own tests — deliberately not smuggled into a refinement round. Residual: the branch is 2 commits behind `forgejo/main` (`6e3f5c69`, `3f2c3948`) with zero file overlap; update it and let the gate re-run before landing. **Resolved after this entry**: the branch was synced by merge (`d53fad7c`, shared-branch rule §4: no rebase), the fix round was pushed, the PR body was corrected (base-integrity now 17 ahead / 0 behind, review + F1 recorded), and the PR gate re-ran **7/7 green** on the merged head.
