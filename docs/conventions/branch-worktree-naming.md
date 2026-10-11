# Branch & Worktree Naming Convention

`<type>/<slug>` for every branch. Worktrees derive from branches via worktrunk, so naming the branch names the worktree.

## Format

```
<type>/<slug>
```

- **type:** one of the closed set below. Never invent a new prefix without amending this file.
- **slug:** lowercase `a-z`, digits, hyphens only. No leading/trailing/consecutive hyphens, no underscores, no spaces (mirrors [conventionalbranch.org](https://conventionalbranch.org) + git `check-ref-format`).
- Keep the slug under ~30 chars: it becomes a directory name (`homelab.<slug-with-dashes>`) and shows in `wt list`, logs, and merge commits.

## Type vocabulary (closed)

| Prefix | Use for | Example |
|---|---|---|
| `feat/` | New workload, capability, or deployment | `feat/headscale` |
| `fix/` | Bug fix on existing behavior | `fix/vmagent-selectors` |
| `refine/` | Refactor/polish pass over a deployed area, no new workload | `refine/victoriametrics` |
| `docs/` | Docs, ADRs, guides, conventions only | `docs/adr-audit` |
| `pilot/` | Time-boxed evaluation, report-only first | `pilot/flux-schema-migration` |
| `chore/` | Tooling, pins, hygiene, no behavior change | `chore/mise-pins` |

`pilot/` branches must state the evaluation question and the no-enforcement default in their tracker (`odd/tasks/`). `refine/` never sneaks in a new deployment — that is `feat/`.

## Worktree rules (worktrunk + herdr)

- Default `worktree-path` (sibling dirs, `{{ repo }}.{{ branch | sanitize }}`) stays. Never nest worktrees inside the repo — it pollutes Flux `kustomization` globs and `rg` results.
- The principal worktree stays on `main`; feature work lives in secondaries. `main` is just a ref any worktree *could* hold, so this is convention, not a Git imposition — it exists so the principal is always a predictable mirror of the default branch.
- The agent never checks out a different branch inside the worktree it was given; it works where placed.
- Base new work off `main` HEAD unless stacking (`--base=@`); stacked branches say so in the launch prompt. Stacked flow is parent-first: merge the parent to `main`, then `git rebase --onto main <old-parent> <child>`, then merge the child. Merging a child that still contains its parent's commits drags the parent's changes into `main` unreviewed — either merge the parent first or deliberately merge the parent *into* the child for a single joint review.
- Parallel agent worktrees (herdr + gentle-shell long-term): set a marker (`wt config state marker set`) or `vars` owner per branch so `wt list` shows who runs where. Two orchestrators on overlapping paths is a collision, not parallelism.
- Worktrunk owns worktrees (`switch/list/remove`). Closure goes via `tea` PR (push branch, open PR with template, green L2+L3, fresh-session review, `tea pr merge` or Forgejo UI, then `wt remove`). `wt merge` reserved for trivial single-commit docs exceptions with explicit justification in the PR body — never the default. Squash message follows Conventional Commits — branch slug SHOULD match the commit scope (`refine/victoriametrics` → `fix(observability): …`).
- Delete the branch on merge (`remove.delete-branch` default). Stale branches are not archives — history lives in `main` + ADRs.

## Examples

Good: `feat/headscale`, `refine/victoriametrics`, `fix/vmagent-selectors`, `docs/adr-audit`, `pilot/kopiur-eval`
Bad: `refine/victoriametrics-observability` (redundant — victoriametrics IS observability here), `fix_the_thing`, `Feature/Headscale`, `headscale` (no type), `wip/stuff`

## References

- [conventionalbranch.org](https://conventionalbranch.org) — `<type>/<description>` grammar (note: our `refine/` + `pilot/` are homelab extensions, documented above).
- [Worktrunk tips & patterns](https://worktrunk.dev/tips-patterns/) — stacked branches, agent handoffs, per-worktree markers/vars.
- [Worktrunk config](https://worktrunk.dev/config/) — `worktree-path` templates and `sanitize` filter.
