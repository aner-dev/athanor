# Skill Snippet Assets Convention

Snippets live with the skill that owns them, never in a shared monolith.

## Rule

- Every skill keeps its own baseline snippets under its `assets/` directory (e.g. `.agents/skills/helmrelease-baseline/assets/helmrelease-envelope.json`).
- `.opencode/skills/_shared/snippets.md` (the 891-line all-CRD dump) is deprecated: migrate per skill, then delete. No new snippets go there.
- `SKILL.md` stays concise and points at its assets; templates, schemas, and boilerplate never live in the skill body.

## Snippet shape

- One snippet = one homelab-opinionated baseline, with repo defaults already filled (namespaces, labels, intervals, resource shapes). Never a generic upstream skeleton.
- VSCode snippet JSON (`prefix`, `body`, `description`) so humans and agents share the same mold.
- Each snippet names its source norm (ADR or convention) in `description`.

## Why

Progressive disclosure: an agent authoring a CNP loads the CNP baseline only, not every CRD in the repo. A shared dump taxes every task with irrelevant tokens and rots silently because nobody owns any single entry.

## References

- Skill style guide (body concision, `assets/` vs `references/` split).
- `docs/conventions/branch-worktree-naming.md` — same philosophy applied to branches.
