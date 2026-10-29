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

- [ ] **T0** — Reconcile: fresh session, `mem_context` + `mem_search` +
  read this doc through Log; verify the 8 gaps + drift evidence still true
  on `forgejo/main` tip; record base SHA.
- [ ] **T1** — Author `docs/guides/storage-management.md` (S1). Tests/docs
  with behavior; Conventional Commit.
- [ ] **T2** — Author storage skill (S2), split-HOW only, referenced from
  `workload-decision-review` (1-line hook, no duplication).
- [ ] **T3** — Resolve ADR drift (S3): amend vs supersede per ADR-053;
  draft via `adr-author`; atomic INDEX update.
- [ ] **T4** — Manifest fixes (S4): linkding VSC ref + source name; atuin
  backup stanza. Validate with applicable gates.
- [ ] **T5** — Close: full applicable checks, L-entries, commit evidence,
  report + next step (review session in fresh context before PR).

## Log

- **L1 (user verbatim, 2026-10-29)**: "si, de acuerdo con todo, y tambien
  arreglá el drift de ADR, quiza incluso necesitemos crear una nueva ADR que
  la supersedée. Ejecutá esto de punta a punta"
