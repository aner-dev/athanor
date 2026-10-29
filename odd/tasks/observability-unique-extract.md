# ODD: Observability unique-value extract (B3/B4 residue)

**Status:** executing — authorized by user 2026-10-29 ("ejecutá" la chain de extract en worktree nuevo).
**Branch:** `feat/observability-unique-extract` @ worktree `~/workspaces/homelab.feat-observability-unique-extract`
**Base:** `forgejo/main` (tip at cut time; re-verified per step).
**Remote:** `forgejo` (canonical). No pushes elsewhere, no local-main writes, no `wt merge`.

## Objective

Land on `forgejo/main`, via PR, the 4 hunk families from stale branches
`feat/observability-data-lifecycle` (B3, 613feead) and
`feat/observability-plane-restore` (B4, adae2dd5) that have **no main-side
equivalent** — and nothing else. Wholesale merge of either branch is
explicitly rejected: it would drop INDEX rows (095/097/098/100), re-add the
`athenor.io` typo, resurrect pruned files, and revert docs to stale
snapshots (evidence: read-only review 2026-10-29).

## Specs

- S1: `plane.lifecycle.rules` group (MetricsBackupStale,
  MetricsStorageNearFull, MetricsCardinalityCeiling) appended to
  `.../rules/plane-coverage-rule.yaml`. ADR-093 documents these alerts;
  no rule file on main implements them.
- S2: ADR-060 + ADR-063 acceptance blocks (2026-10-21 re-verification
  note). Both records still read `Proposed` on main.
- S3: `docs/adr/INDEX.md` 060/063 rows → `Accepted` + `016↔051↔060`
  chain `Updated 2026-10-21` sentence (textual, from B3 — not rewritten).
- S4: `docs/guides/labels-taxonomy.md` §5 rewrite + §6 REOPENED bullet
  (main text still claims "no relabeling" with stale counts).
- S5 (optional, docs-only): two T8 payload-contract comments
  (`external-secret.yaml` head, `metrics-db-vmsingle.yaml` secretKeyRef).
  Mapping already encoded in `secrets/contract.yaml`; zero behavior change.

## Tasks

- [x] T1: register worktree, verify clean tree + base == forgejo/main tip
- [x] T2: fail-fast re-verification (UNIQUE hunks still absent on base `98f2e00f`)
- [x] T3: apply E5 (S1) + E1–E4+E6 (S2–S5), anchored, fail-closed (2 self-found defects repaired: INDEX chain duplication, double blank line)
- [x] T4: gates green — `check-vmrules.sh` (0 NEW/0 stale), `check-scrape-labels.sh`,
  `check-adr.sh` (6/6), `check-base-integrity.sh --base forgejo/main --all`,
  `check-adr.sh --base forgejo/main` (7/7)
- [ ] T5: work-unit commit (Conventional Commits) + push to `forgejo` only
- [ ] T6: open `tea` PR against `forgejo`; report PR + merge/close steps
  (merge + `wt remove` stay human / fresh-session review per repo policy)

## Constraints / non-goals

- No wholesale merge/cherry-pick of B3/B4 commits. No INDEX wholesale
  (stale: drops post-branch ADR rows). No main-local writes. No pushes
  outside `forgejo`. No `wt merge`, no `wt remove`, no checkout changes
  outside this worktree.
- Verification: repo gates only (docs + alert-rule change; no cluster
  mutation, L6 never runs in CI).

## Log

- L1 (2026-10-29): user original (verbatim): "wts -c
  feat/observability-unique-extract --base forgejo/main … creada. Podes
  ejecutar toda la command chain vos en ese worktree y luego mergear y demas
  ejecuciones para achieve el clean state? ejecutá"
- L2: prior read-only verdict (ABANDON B1/B2, EXTRACT B3/B4) is the evidence
  base for S1–S5; per-hunk landing/absence commits recorded there.
