# ODD — Storage Management Guide + Skill + ADR Drift Fix (PLAN ONLY)

Two-line header: assemble the scattered storage standards into
`docs/guides/storage-management.md`, add a dedicated `storage` agentic skill,
and resolve the ADR-vs-manifest drift (possibly via a superseding ADR).
Execution lives in a `feat/storage-management` worktree (human-born via `wt`);
this document travels there as its first commit. PLAN ONLY: no push/PR/merge
without operator order.

## Specs

- **S1**: `docs/guides/storage-management.md` assembles (not invents): 8
  StorageClasses, ADR-023/041/079/082/098, PVC-lifecycle convention, skill
  triage Q0–Q2, ntfy rationale. Closes the 8 genuine gaps with explicit rules:
  PVC sizing methodology, fleet-wide CNPG-vs-sqlite-vs-local-path matrix,
  snapshot/Barman/Velero ownership arbiter, VSC naming, minimal-CNPG backup
  minimum, Longhorn-S3 on-demand schedule standard, class decision tree,
  drift migration path (`strict-local` CNPG → `longhorn-postgres`).
- **S2**: New agentic skill `storage` covering the 8 depth pieces the
  `workload-decision-review` triage lacks: sizing, CNPG-vs-sqlite matrix,
  ownership arbiter, VSC selection + RecurringJob standard, `longhorn-postgres`
  migration rule, minimal-DB backup minimum, lifecycle-gate ownership, class
  decision tree. Split HOW owned by the skill; WHAT stays in the guide.
- **S3**: ADR drift resolved: (a) all three CNPG clusters pin
  `longhorn-strict-local`, ADR-023 mandates `longhorn-postgres`; (b) forgejo-db
  carries `velero-backup` + `rustfs-backup` labels alongside Barman, ADR-082
  says no byte twice. Resolution amends or supersedes per ADR-053 lifecycle
  (read ADR-053 + skill `adr-author` in execution); new ADR only if lifecycle
  demands it, never by default.
- **S4**: Manifest drift fixed: linkding `volume-snapshot.yaml` cites
  nonexistent `longhorn-snapshot-vsc` (real: `longhorn-snap`/`longhorn-bak`)
  + stale source-PVC name; atuin CNPG gains a backup stanza (Barman minimum
  per S1 matrix — additive, safe).
- **S5**: Guards: TDD off (docs/yaml/markdown — verify by effect: CI gates +
  `kube-linter`/`kubeconform` where applicable, link checks on guide refs);
  secrets MATERIAL never touched (contract FORMA only); `mise` backends only;
  base `forgejo/main` + `check-base-integrity.sh --base forgejo/main --all`
  before any push; ask-on-risk; no push/PR/merge without operator order.
- **S6**: Route: delegated direct (writer trigger: 2+ non-trivial files).
  Guide + skill + ADR = one behavior unit per file-group; manifest fixes ride
  together. Scouts return file:line evidence; coordinator synthesizes; workers
  read this doc through `## Log`.

## Tasks

- [x] **T0** — Reconcile: done 2026-10-29. Base `forgejo/main@253f74d7`
  (`check-base-integrity.sh --base forgejo/main --all`: PASS ancestry +
  tree-drift). 3 scouts returned file:line evidence: 8 live SCs +
  1 reference-only; ADRs 023/041/079/082/098 summarized; guide + skill
  confirmed absent; "Velero owns VSS" = NONE (ADR-082 says the opposite).
  Drift confirmed: 3/3 CNPG pin `longhorn-strict-local` vs ADR-023
  `longhorn-postgres`; forgejo double-label + Barman true; linkding VSC
  ref nonexistent true / stale-PVC claim FALSE (name verified live);
  atuin zero backup true; Velero zero live Schedule/Backup true.
- [x] **T1** — Author `docs/guides/storage-management.md` (S1): done
  2026-10-29, 313 lines, evidence commit `docs(storage)` below. Upstream
  research (Velero CSI + Longhorn docs via explore worker) overturned the
  "Velero owns VSS" hypothesis: Velero owns transient CSI snapshots only
  (cascade-delete + data-movement required); Longhorn owns persistent/
  ops VSS. SPLIT + 5-lane WHEN table adopted per operator decision.
  Snippets decision: full YAML set in skill assets (T2). Velero scope
  decision: promote `velero-backup-track` to live in this ODD (T4b).
  ADR route decision: draft first, then choose amend vs supersede (T3).
- [x] **T2** — Storage skill (S2): done 2026-10-29, evidence commit
  `d8147ac7` (`feat(skill): storage HOW skill + 6 YAML baselines`).
  Split-HOW only, WHAT stays in guide; 8 pieces covered; 6 assets
  (Velero pair TARGET-STATE, do-not-apply); 1-line hook in
  `workload-decision-review` (reference, no duplication). Validation:
  17 referenced paths resolve, MATERIAL scan clean (refs only),
  kubeconform PASS (placeholder-substituted), kustomize atuin+linkding OK.
- [x] **T3** — ADR drift (S3): done 2026-10-29, evidence commit
  `docs(adr)` below. Route: new ADR-103 (partial supersede of ADR-023
  per ADR-053 §3 — Accepted text untouched; 082 related-only).
  `scripts/check-adr.sh --base forgejo/main`: 7/7 PASS.
- [x] **T4** — Manifest fixes (S4): done 2026-10-29, evidence commit
  `053ba20a` (`fix(storage): atuin Barman minimum + linkding VSC ref`).
  linkding VSC → `longhorn-snap`, source PVC kept (verified live).
  atuin backup stanza added + `atuin-backup` ExternalSecret (refs only).
  Validation: `kustomize build` atuin + linkding exit 0, kubeconform
  `-strict -ignore-missing-schemas` clean. Follow-up (live, human):
  `secrets/contract.yaml` atuin entry (safety-blocked in sandbox) +
  `mise run bao:converge` + verify S3 keys exist in OpenBao.
- [x] **T4b** — Velero live (promote `velero-backup-track`): done
  2026-10-29, evidence commit `feat(velero)` below. existingSecret
  `velero-s3` + templated `cloud` INI (refs only), node-agent on,
  CSI initContainer removed (aws pin v1.10.0 chart-blessed),
  `longhorn-snap` VSC label, pilot Schedule headscale-system 11:00
  TTL 30d (CNPG excluded), production wires `../base`, vendored
  `values-velero.yaml` deleted (ADR-065), track flipped In execution.
  Validation: kustomize base (5 docs) + production exit 0, kubeconform
  exit 0, secret scan clean, zero `values-velero` manifest refs.
  Follow-up (live, human): BSL reachability, ESO sync of
  `k8s/velero/velero` s3 keys + `secrets/contract.yaml` entry +
  `bao:converge`, first backup + restore test on pilot.
- [x] **T5** — Close: done 2026-10-29. Checks: base-integrity PASS
  (base `d8b9e133`, 3 behind sin overlap; rebase al momento del PR),
  `check-adr.sh` 7/7 PASS, kustomize + kubeconform GREEN en todo lo
  tocado, árbol limpio, espejo memoria id 1242. RDD off: sin review
  nativo. Live-side DIFERIDO a follow-up ODD (merge queue con muchos
  worktrees; sin reconcile en este turno): converge pende de decisión
  `token` velero (preserve sin record → converge atómico no escribe
  nada; s3 keys atuin+velero minteadas y exportadas, listas para
  re-correr); ESO atuin/velero NotFound esperado (sin wiring Flux);
  go-live = uncomment `./velero/production` + verify BSL + pilot
  backup+restore; onboarding atuin (wiring + `atuin-db-creds` +
  borrar ES muerto `atuin-secrets`) va en su propio ODD. Evidencia:
  `secrets/contract.yaml` (bloques operador, commit abajo) + skills
  `secret-contract-proposal` + `shell-paste-harness`. Sin push/PR
  (sin orden). Review en sesión fresca antes del PR.

## Log

- **L1 (user verbatim, 2026-10-29)**: "si, de acuerdo con todo, y tambien
  arreglá el drift de ADR, quiza incluso necesitemos crear una nueva ADR que
  la supersedée. Ejecutá esto de punta a punta"
- **L2 (T0 evidence, 2026-10-29)**: base `forgejo/main@253f74d7`, integrity
  PASS. Operator Q&A resolved: (a) VSS ownership = SPLIT (research
  overturned Velero-owns-all; ownership-by-creator); (b) arbiter = 5-lane
  WHEN table adopted; (c) snippets = full YAML set in skill assets;
  (d) Velero scope = promote `velero-backup-track` to live (T4b);
  (e) ADR route = draft first (T3). Operator verbatim follow-ups: Velero
  confusion origin answered (transient-vs-persistent); confusion conceded,
  opposite approach standardized.
- **L3 (T1+T4 evidence, 2026-10-29)**: T4 commit `053ba20a`
  (kustomize + kubeconform GREEN). T1 guide 313 lines committed below.
  Risk: none for guide (docs-only); T4 Risk: item 6 — kubeconform ran
  with `-ignore-missing-schemas`, CNPG/VSS CRD shapes unchecked against
  live schemas (no kubeconfig in sandbox); atuin S3 keys not verified
  live (contract blocked + bao:converge pending).
- **L4 (T2+T3 evidence, 2026-10-29)**: T2 skill commit `d8147ac7`
  (8 files, 271 insertions; kubeconform + MATERIAL scan clean).
  T3 ADR-103 written + ADR-023 status flip + INDEX row + chain entry
  (atomic per maintenance rule); `check-adr.sh --base forgejo/main`
  7/7 PASS. 023 Context/Decision untouched (status line only).
  Risk: none (docs-only; 103 Proposed until accepted).
- **L5 (T4b evidence, 2026-10-29)**: velero-track T2 promoted per
  operator order. Risk: item 6 — no kubeconfig in sandbox; BSL/ESO/first
  backup+restore unverified live (human follow-up above). No MATERIAL
  values in diff (refs + gopass names only).
