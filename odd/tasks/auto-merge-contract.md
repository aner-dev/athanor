# auto-merge-contract — write the delivery contract the repo already enforces

Branch `chore/auto-merge-contract`, base `forgejo/main` (`35640ad7`). Docs only; no code, no workflow, no manifest.
Delivery: one PR — and with auto-merge armed it will merge itself at green, so the scope below is final at push time.

## Specs

- **S1** (user, verbatim): "Sí, tengo auto-merge armado" — answered 2026-10-31 to "¿Tenés auto-merge armado en Forgejo (o un script que mergea al verde)? Porque en dos slices seguidos el merge llegó 45 s y 6 s después del run verde, y mi orden era no mergear."
- **S2** (user, verbatim): "Sugerencia, no pedido: el contrato de auto-merge hoy vive sólo en mi memoria. Escribirlo en `branch-worktree-naming.md` §closure o en el PR template le sirve a cualquier agente futuro sin este contexto" + "Limpiá el ref y armá el slice".
- **S3** (user, verbatim selection): "Plegarlo al próximo slice" — the stranded commit `62c64a66` (CI evidence for `odd/tasks/ci-watch-selector-drift.md`) rides in this slice.
- **S4** (inherited constraints): `forgejo` canonical; `scripts/check-base-integrity.sh --base forgejo/main --all` before push; no secrets printed; append-only for historical logs; `Risk:` per task.

## Problem

Two measured incidents, one cause:

- PR **#254** merged 45 s after its run went green; PR **#256** merged **6 s** after (run concluded 17:12:50, merged 17:12:56). Both times the operator had asked for "push + PR, no merge" — because auto-merge was armed, the merge happened anyway.
- Acting on the old assumption, a post-green doc commit (`62c64a66`) was pushed to #256's branch. `default_delete_branch_after_merge: true` had already deleted that branch at merge, so the push **recreated** it (git reported `[new branch]`) and moved the merged PR's `head.sha`. The ref had to be deleted again to restore the post-merge state.

The repo already states the adjacent rule — `worktree-workflow.md` ("the tracker's terminal state must be committed BEFORE the PR", because `wt remove` deletes the branch) — but nowhere states that with auto-merge the deadline is **green**, not "when a human merges". An agent reading only the conventions concludes it has a window after CI goes green. It does not.

## Scope

1. `docs/conventions/branch-worktree-naming.md` §Worktree rules — the closure bullet: state the merge style actually in force (`merge --no-ff`, `update-strategy.md` rule 4 — the line currently says "Squash message follows Conventional Commits", which is the same stale assumption the PR template carried), and add the auto-merge facts (armed; PR lands itself at green; scope final at push).
2. `docs/conventions/worktree-workflow.md` — the ordered-closure list: the "terminal state before the PR" step gains the sharpened deadline (green, not merge) and the post-green failure mode.
3. `.forgejo/PULL_REQUEST_TEMPLATE.md` — one bullet in Merge notes so a contributor sees it where they write the PR.

## Non-scope

Changing the auto-merge setting or the merge style; touching any workflow; rewriting history of the incidents; any evidence or claim about a ceremony nobody recorded.

## Tasks

| ID | Spec | Route | State |
|----|------|-------|-------|
| T1 | S1, S2 | inline (3 doc edits; wording is policy, done by the parent) | done — see Evidence |
| T2 | S3 | inline (cherry-pick `62c64a66`) | done — `4cc7b309` |

## Log

- **L1** (user, verbatim): "ok, done? o queda algo mas en esta session y/o worktree?" → then "Limpiá el ref y armá el slice".
- L2 (state before this slice): stale remote ref `fix/ci-permissions-warnings` (555618ed, survived the merge because auto-delete was still off then) deleted with `git push forgejo --delete`. Both earlier worktrees still exist; `homelab.fix-ci-watch-selector-drift` holds only the stranded `62c64a66`.

## Evidence

- `docs/conventions/branch-worktree-naming.md`: the closure bullet no longer assumes squash (it said "Squash message follows Conventional Commits" — the same stale assumption the PR template carried) and now states `merge --no-ff` (`update-strategy.md` rule 4), PR title as merge subject, auto-merge armed, branch deleted at merge, and that scope/evidence are final at push.
- `docs/conventions/worktree-workflow.md`: the ordered-closure step that already said "terminal state before the PR" now names the sharpened deadline (green, not merge) and the post-green failure mode, with the measured incident.
- `.forgejo/PULL_REQUEST_TEMPLATE.md`: one Merge-notes bullet so it is read where the PR body is written.
- `odd/tasks/ci-watch-selector-drift.md`: the CI-evidence section that was stranded on the merged branch (`62c64a66`) rides here as `4cc7b309`.
- `scripts/check-base-integrity.sh --base forgejo/main --all` → PASS before push.
- `scripts/check-adr.sh`: n/a (no `docs/adr/**` change). L2/L3 render+schema gates: n/a (no manifest touched) — the PR gate still runs them.

## Risk

- **T1 — Risk: none.** Prose in two conventions files and the PR template. No setting, workflow, manifest or secret touched; the merge behavior itself is unchanged (it was already `--no-ff` + auto-merge — this only stops the docs from claiming otherwise and from implying a post-green window that does not exist).
- **T2 — Risk: none.** Doc append already reviewed on its original branch; cherry-picked unchanged.
- **L3 (correction caught by observation, 2026-10-31):** PR #257 went green (run index 485, 11/11 jobs, 158 s) and **did not merge** — `state: open`, branch still on the remote. So auto-merge is not a repo-wide "merge any green PR" switch: the operator arms it **per PR** after creation, which is why #254/#256 landed 45 s and 6 s after green and #257 sits open. The first version of this slice said "auto-merge is armed on this repo" — too strong, and the evidence contradicted it hours later. Corrected in all three edited files: armed-per-PR, and **never infer a merge from a green run; check the PR state**.
