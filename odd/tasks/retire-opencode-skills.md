# Retire the .opencode skill tree

Completes the consolidation started in PR #908. That PR made `.opencode/skills/`
point at `.agents/skills/` for the six names that existed in both trees; five
skills still lived only under `.opencode/`, so the tree survived. This lane moves
them and deletes the tree, which is what the repo's own standard already requires.

Lane: `chore/retire-opencode-skills`, base `forgejo/main` (`c8c08965e`).

## Specs

- **S1** — `odd/tasks/agentic-harness-standard.md` **S15** (binding, quoted): *"All
  house skills live in `.agents/skills/`. `.opencode/` is retired (12 skills, 2
  agents, `tui.json`, and the 891-line `_shared/snippets.md` already declared
  deprecated by `docs/conventions/skill-snippet-assets.md`). … A check prevents a
  house skill from landing outside `.agents/skills/`."*
- **S2** — `docs/conventions/skill-snippet-assets.md:8` (binding, quoted):
  *"`.opencode/skills/_shared/snippets.md` (the 891-line all-CRD dump) is
  deprecated: migrate per skill, then delete. No new snippets go there."*
- **S3** — `docs/adr/148-three-homes-for-crd-knowledge.md` decision 4: the deprecated
  title dump "is deleted in a follow-up slice, not migrated into a new directory".
- **S4** — owner order: *"podes fixéar y cerrar las deudas abiertas?"* — the
  duplication is closed only when one skill tree exists, not when two are kept in
  sync by a checker.
- **S5** — no content may be lost: every skill under `.opencode/skills/` keeps its
  body, moved to `.agents/skills/<name>/`, and no skill name may collide
  (verified: all six target names are free).
- **S6** — no check may be weakened. `tests/scripts/test-storage-class-convergence.sh:13`
  greps a path list that includes the deleted dump; the path must leave the list in
  the same change that deletes the file, or the guard silently stops covering it.

## Tasks

| ID | Task | Specs | Risk |
| --- | --- | --- | --- |
| T1 | This document, commit #1 | — | none |
| T2 | Move the five `.opencode`-only skills into `.agents/skills/`: `adr-author`, `net-probe`, `repository-lookup`, `values-review`, `victoriametrics-ops` | S1, S5 | item 3 — other skills and conventions cite these paths; every live reference is updated in the same change |
| T3 | Move `_shared/SKILL_TEMPLATE.md` to `.agents/skills/_shared/`; delete `_shared/snippets.md` | S2, S3 | none |
| T4 | Delete the six symlinks and the now-empty `.opencode/skills/` tree | S1 | item 3 — rollback is `git revert`; content lives in `.agents/skills/` |
| T5 | Rewrite `scripts/check-skill-parity.sh` to enforce the single-tree invariant (a skill directory outside `.agents/skills/` fails) instead of comparing two trees | S1 | none |
| T6 | Update live consumers: `arr-stack-agentic-skills/SKILL.md`, `tests/scripts/test-storage-class-convergence.sh`, `docs/conventions/skill-snippet-assets.md`, the `pr-gate` job comment | S2, S6 | item 3 — a missed reference is a dead path in doctrine |
| T7 | Gates, slice commits, push, PR | — | none |

Deliberately out of scope: `.opencode/tui.json` (S15 lists it in the retirement, but
it is the owner's local editor-tool configuration with no bearing on the skill
duplication, and removing it has nonzero risk for their tooling with zero benefit
for this debt). Recorded here so the deviation is visible instead of silent.

## Log

**L1 — owner request (verbatim).** "2: podes fixéar y cerrar las deudas abiertas?
mergeá #904 y demas PRs si hay y son tuyos, tira post-merge y testing. y segui
ejecutnado lo siguiente y posterior a ello".

**L2 — why this lane exists at all.** PR #908 removed the *drift* but kept *two
trees*: it converted six shared names to symlinks and left five skills living only
under `.opencode/`. Measured after that merge: `.opencode/skills/` still held 6
symlinks + 5 real skill directories + `_shared/` with a template and the 892-line
deprecated dump. The debt named "duplicate skill tree" was therefore reduced, not
closed, and the repo's own S15 had already specified the end state.

**L3 — the reference sweep.** A `rg -uu` sweep (dotted directories are skipped
without `-uu`) found `.opencode/skills` referenced from: one live skill
(`arr-stack-agentic-skills/SKILL.md:90`), one test path list
(`test-storage-class-convergence.sh:13`), one convention
(`skill-snippet-assets.md:8`), the `pr-gate` job comment, and roughly a dozen
**historical** records (`odd/tasks/*` closed items, `docs/research/*`,
`docs/skills/*` dated defect reports, accepted ADRs). The historical ones are
dated evidence and are **not** rewritten: editing a closed tracker to say a path
that existed then never existed is revisionism, and the ADRs are immutable records
by ADR-053.
