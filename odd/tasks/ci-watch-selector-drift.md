# ci-watch-selector-drift — make the CI watcher fail loudly instead of lying, + doc closures

Branch `fix/ci-watch-selector-drift`, base `forgejo/main` (`b9b4d1cc`). TDD on for T1 (a shell script with a real RED: fake `gt-forgejo` wrapper + fixtures, no credentials, no network). Docs tasks are append-only.
Delivery: one PR. Out of scope: Authorized Integrations adoption, `ci-oci-publish` PAT retirement, any cluster write.

## Specs

- **S1** (observed defect, 2026-10-31): `./scripts/ci-watch.sh --repo forgejo_admin/athanor 560` — `560` is the run **id**, but every bare number is taken as `index_in_repo` (`scripts/ci-watch.sh:62-65`), so it polled index 560 while the run was index 482: it emitted `{}` ten times and exited **0** with `ci-watch: run query failed without a conclusive status`. The run was actually green (11/11 jobs, `fj-ex actions jobs --run-index 482`). Exit 0 on "inconclusive" reads as success to any caller — the same class of failure the scoped-gate doctrine already warns about.
- **S2** (user, verbatim): "no quiero 'parches rapidos'. Decidamos eso." — the merge-style question. Decision recorded below.
- **S3** (user, verbatim): "hace falta decidir algo mas? o podes luego de eso crear el slice en el worktree nuevo? deberiamos tambien incluir, o trataría de eso el worktree, el 'authorized integrations discard'? el retiro del PAT, el otro ODD, etc?"
- **S4** (user, verbatim): "decidilo ahora. Cual y porqué? ucal tiene mas logica?" — the `default_delete_branch_after_merge` question. Decision recorded below.
- **S5** (user, verbatim selection): "Sí, T4 ocurrió — te doy el detalle" → T4 of `odd/tasks/forgejo-17-upgrade.md` closes only with the human's verbatim phrase; nothing is invented for the backup/window/rollback facts.
- **S6** (inherited constraints): `forgejo` is the canonical remote; `scripts/check-base-integrity.sh --base forgejo/main --all` before any push; no secret values printed; historical ODD logs are append-only (never rewritten); every task closes with evidence and a `Risk:` line.

## Decisions (2026-10-31)

- **Merge style: keep `merge` (`--no-ff`). Fix the template, not the setting.**
  - `docs/conventions/update-strategy.md:10` (rule 4) is the SSOT: "PRs land with a merge commit (`--no-ff`). Squash only for trivial single-commit PRs … never the default for curated multi-commit branches."
  - Live history agrees: last 60 first-parent commits on `main` → 52 merge commits, 8 non-merge (all `Update from image update automation`).
  - Long-term logic: ODD's work-unit commits are the reviewable trail; squash erases exactly those boundaries and makes "which commit holds task T?" unanswerable in `main`. With merge, `git log --first-parent` is one line per PR and the branch commits stay reachable beneath it.
  - The real defect was `.forgejo/PULL_REQUEST_TEMPLATE.md`: it demanded a squash message while the repo merges. With `--no-ff` the **PR title becomes the merge subject**, so the enforceable rule is "PR title = Conventional Commits".
- **`default_delete_branch_after_merge`: activate (human flips it in the UI).**
  - With `--no-ff`, the branch tip survives as the merge commit's second parent (`git log b9b4d1cc^2`), so deleting the remote ref after merge is lossless. With squash it would garbage-collect the branch commits — the merge decision is what makes this safe.
  - The local half is already covered: `wt remove` deletes the branch when merged ("delete branch if merged"), so the remote ref is the only drift left, and today's stale `fix/ci-permissions-warnings` on `forgejo` is exactly that drift.
  - Auto-delete fires on merge only → reopening an *unmerged* PR is unaffected. Stacked children carry their own refs and the child rebase uses local refs/SHAs, so `git fetch --prune` dropping `forgejo/<parent>` is expected, not harmful.
  - Enforcement path: `gt pr merge --delete-branch` documents its default as "the repository setting", so the setting is what makes CLI merges delete too.
- **Authorized Integrations / PAT retirement: out of scope here.** No code to discard (the no-adopt verdict is already merged in `odd/tasks/ci-permissions-warnings.md`); retiring `ci-oci-publish` through an integration touches credentials (Task Size item 2) and needs its own ODD doc, its own trust-scope decision, and a live end-to-end OCI push proof.

## Tasks

| ID | Spec | Route | State |
|----|------|-------|-------|
| T1 | S1 | delegated writer (script + tests; RED→GREEN with fake `gt-forgejo`) | done — `scripts/ci-watch.sh` + `tests/ci-watch/` |
| T2 | S5 | delegated writer (3 docs, append-only; T4 stays unticked) | done — 3 docs, T4 unticked by design |
| T3 | S2 | delegated writer (template merge-notes line) | done — PR template |
| T4 | S5 | blocked: needs the human's verbatim T4 statement | pending |

## T1 — required behavior

1. A numeric selector resolves against the run **id** *and* `index_in_repo` (the gt runs list carries both).
2. A selector that matches nothing fails fast with exit 2 naming repo + selector and stating the run is absent from the fetched page — never exit 0 with "inconclusive".
3. `--latest` and the SHA-prefix path keep behaving exactly as today (one test each proves it).
4. Read-only: never triggers, reruns, or mutates CI state. No credentials or network in tests.

## Log

- **L1** (user, verbatim): "que hacemos? cambiamos a squash o corregimos la linea? cual es la que tiene mas sentido y logica a largo plazo? no quiero 'parches rapidos'. Decidamos eso. 2: hace falta decidir algo mas? o podes luego de eso crear el slice en el worktree nuevo? deberiamos tambien incluir, o trataría de eso el worktree, el 'authorized integrations discard'? el retiro del PAT, el otro ODD, etc?"
- **L2** (user answer, verbatim): "Sí, T4 ocurrió — te doy el detalle" / "2: Setting del repo `default_delete_branch_after_merge` … — decidilo ahora. Cual y porqué? ucal tiene mas logica? O no tenes la informacion suficiente para poder responderlo satisfactoriamente?"
- L3 (evidence for the decisions): `docs/conventions/update-strategy.md:10`; `git log --first-parent` first-parent tally 52 merge / 8 non-merge over the last 60; `wt remove --help` ("delete branch if merged"); repo API `default_merge_style=merge`, `default_delete_branch_after_merge=false`; `gt pr merge --help` (`-d` default = repository setting).

## Evidence (executed 2026-10-31)

- **T1 RED (independently re-run by the parent, not just reported):** `git stash push -- scripts/ci-watch.sh` (base script) + `bash tests/ci-watch/run.sh` → `Results: Pass=15 Fail=5`; the failures are exactly the two spec'd defects (`1a` selector 560 polled a ghost index; `2` unmatched 999999 polled instead of failing), and the `--latest`/SHA cases already passed pre-change, proving those paths are untouched by design.
- **T1 GREEN:** same command with the change → `Results: Pass=20 Fail=0 ALL GREEN`, exit 0.
- **T1 checks:** `mise exec -- shellcheck scripts/ci-watch.sh` → 10 findings, byte-identical count for the base script (`git show HEAD:scripts/ci-watch.sh` into `shellcheck -`) ⇒ zero new; `bash -n` clean on the script and on all three harness files; the suite runs `env -i` with fake `gt`/`fj-ex` and asserts that no `trigger|rerun|cancel|dispatch|mutate` argv ever appears in either fake log (read-only invariant).
- **Known limitation (accepted, documented not fixed):** the fix matches id **or** `index_in_repo` and takes the first match in list order. Forgejo ids and per-repo indices are different sequences today (id 560 ↔ index 482), so a collision is not reachable now; on a busy instance the ranges converge and a selector could match two runs. A tie-break (prefer exact id, warn on ambiguity) is a follow-up only if it ever bites.
- **T2:** three docs, append-only — `ci-permissions-warnings.md` (T3/S3 row + `L6` closure with PR #254 / run 482 / merge `b9b4d1cc`), `forgejo-17-upgrade.md` (T5 ticked with its recorded gates as evidence; T4 left unticked + one appended line naming the missing human statement), `fix-ci.md` (appended superseded note, history untouched).
- **T3:** `.forgejo/PULL_REQUEST_TEMPLATE.md` merge notes now state the policy actually in force (PR title = merge subject; `--no-ff`; squash only for trivial single-commit PRs).
- `scripts/check-base-integrity.sh --base forgejo/main --all` → PASS (ancestry + tree-drift; no file overlap with the base's newer commits).

## CI evidence (pushed 2026-10-31)

- PR **#256**, `pr-gate` run **index 484 / id 562** on commit `2ee1fb9`: **11/11 jobs success**, workflow duration 150 s (previous PR's run: 3 m 40 s wall — same job set, no new failures).
- Dogfood of the fix itself, on the two paths that matter:
  - **SHA path** (`./scripts/ci-watch.sh --repo forgejo_admin/athanor 2ee1fb99`): resolved SHA → index 484, watched to `run concluded: success`, exit 0 — unchanged behavior, in production.
  - **Numeric id path** (`./scripts/ci-watch.sh --repo forgejo_admin/athanor 562`): the exact class that used to print `{}` and never conclude → now resolves id 562 → index 484 and reports `run concluded: success`.
- Repo setting observed during the run payload: `default_delete_branch_after_merge: true` — the decision recorded above is already in force (human action).
- Merge was NOT performed by the agent: the slice was pushed and left green for a human merge decision.
