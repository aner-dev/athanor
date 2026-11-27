# Skill Snippet Assets Convention

Snippets live with the skill that owns them, never in a shared monolith.

## Rule

- Every skill keeps its own baseline snippets under its `assets/` directory (e.g. `.agents/skills/helmrelease-baseline/assets/helmrelease-envelope.json`).
- There is **one** skill tree: `.agents/skills/`. `.opencode/skills/` is retired (S15 of `odd/tasks/agentic-harness-standard.md`); its 892-line `_shared/snippets.md` all-CRD dump was deleted rather than migrated, and `scripts/check-skill-parity.sh` fails if that tree reappears. No new snippets go anywhere but a skill's own `assets/`.
- `SKILL.md` stays concise and points at its assets; templates, schemas, and boilerplate never live in the skill body. The shared authoring template is `.agents/skills/_shared/SKILL_TEMPLATE.md`.

## Snippet shape

- One snippet = one homelab-opinionated baseline, with repo defaults already filled (namespaces, labels, intervals, resource shapes). Never a generic upstream skeleton.
- VSCode snippet JSON (`prefix`, `body`, `description`) so humans and agents share the same mold.
- Each snippet names its source norm (ADR or convention) in `description`.

## Why

Progressive disclosure: an agent authoring a CNP loads the CNP baseline only, not every CRD in the repo. A shared dump taxes every task with irrelevant tokens and rots silently because nobody owns any single entry.

## References

- Skill style guide (body concision, `assets/` vs `references/` split).
- `docs/conventions/branch-worktree-naming.md` — same philosophy applied to branches.
