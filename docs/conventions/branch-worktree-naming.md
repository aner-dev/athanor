# Branch & Worktree Naming Convention

`<type>/<slug>` for every branch. Worktrees derive from branches via worktrunk, so naming the branch names the worktree.

## Format

```
<type>/<slug>
```

- **type:** one of the closed set below. Never invent a new prefix without amending this file.
- **slug:** lowercase `a-z`, digits, hyphens only. No leading/trailing/consecutive hyphens, no underscores, no spaces (mirrors [conventionalbranch.org](https://conventionalbranch.org) + git `check-ref-format`). Homelab is deliberately STRICTER than upstream `gentle-ai-branch-pr` (`[a-z0-9._-]+` allows dots/underscores) — dots and underscores fail homelab review even when they pass the upstream regex. Enforced by the `branch-name` GATE job in `.forgejo/workflows/pr-gate.yaml` (prefixes read from the table below at the base ref — amend the table, not the workflow); human review still owns the taste calls a regex cannot see (e.g. redundant scopes).
- Keep the slug under ~30 chars: it becomes a directory name (`homelab.<slug-with-dashes>`) and shows in `wt list`, logs, and merge commits.

## Type vocabulary (closed, 13)

Upstream base (11, from `gentle-ai-branch-pr` regex
`^(feat|fix|chore|docs|style|refactor|perf|test|build|ci|revert)\/`)
plus 2 homelab extensions (`refine/`, `pilot/`).
Never invent a new prefix without amending this file.

| Prefix | Use for | Example |
|---|---|---|
| `feat/` | New workload, capability, or deployment | `feat/headscale` |
| `fix/` | Bug fix on existing behavior | `fix/vmagent-selectors` |
| `refine/` | Refactor/polish pass over a deployed area, no new workload (homelab extension, commits as `refactor`) | `refine/victoriametrics` |
| `docs/` | Docs, ADRs, guides, conventions only | `docs/adr-audit` |
| `pilot/` | Time-boxed evaluation, report-only first (homelab extension, commits as `docs`) | `pilot/flux-schema-migration` |
| `chore/` | Tooling, pins, hygiene, no behavior change | `chore/mise-pins` |
| `style/` | Formatting only, no logic change (commits as `style`) | `style/format-manifests` |
| `test/` | Test-only change: add/fix tests, smoke manifests (commits as `test`) | `test/vmagent-smoke` |
| `perf/` | Performance improvement (commits as `perf`) | `perf/rustfs-tuning` |
| `build/` | Build system, dependencies, pins (commits as `build`) | `build/bump-flux` |
| `ci/` | CI workflows, gates, checks only (commits as `ci`) | `ci/lint-gates` |
| `revert/` | Revert a previous change (commits as `revert`) | `revert/broken-cilium-policy` |
| `refactor/` | Upstream spelling for refactors; prefer homelab `refine/` for deployed-area polish, use `refactor/` only when matching upstream tooling/docs | `refactor/extract-shared-module` |

`pilot/` branches must state the evaluation question and the no-enforcement default in their tracker (`odd/tasks/`). `refine/` never sneaks in a new deployment — that is `feat/`.

## Prefix → commit-type → PR-label mapping

Single `type:*` label per PR (Forgejo SSOT; see `pr-standard.md`).
Mapping follows `gentle-ai-branch-pr` (homelab extensions in italics):

| Branch prefix | Commit type | PR label |
|---|---|---|
| `feat/` | `feat` | `type:feature` |
| `fix/` | `fix` | `type:bug` |
| `docs/` | `docs` | `type:docs` |
| `refactor/` | `refactor` | `type:refactor` |
| `chore/` | `chore` | `type:chore` |
| `style/` | `style` | `type:chore` |
| `perf/` | `perf` | `type:feature` |
| `test/` | `test` | `type:chore` |
| `build/` | `build` | `type:chore` |
| `ci/` | `ci` | `type:chore` |
| `revert/` | `revert` | `type:bug` |
| *`refine/`* | `refactor` | `type:refactor` |
| *`pilot/`* | `docs` | `type:docs` |
| any `feat!` / `fix!` | breaking | `type:breaking-change` |

Commit regex (upstream): `^(build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test)(\([a-z0-9\._-]+\))?!?: .+`.
Homelab `refine/` and `pilot/` branches still commit with the mapped upstream commit
type (`refactor:` / `docs:`) so commitlint stays green.

## Review budget: it slices PRs, never code

The 400-line budget (`gentle-ai-chained-pr`, `gentle-ai-work-unit-commits`) constrains
how work is **sliced into PRs**, never the code itself. Never delete comments, blank
lines, docs, or tests, never compress or restyle code, to fit the number. One honest
slicing pass; if no cohesive split fits, report the overage and follow `pr-standard.md`.

## Worktree rules (worktrunk + herdr)

- Default `worktree-path` (sibling dirs, `{{ repo }}.{{ branch | sanitize }}`) stays. Never nest worktrees inside the repo — it pollutes Flux `kustomization` globs and `rg` results.
- The principal worktree stays on `main`; feature work lives in secondaries. `main` is just a ref any worktree *could* hold, so this is convention, not a Git imposition — it exists so the principal is always a predictable mirror of the default branch.
- The agent never checks out a different branch inside the worktree it was given; it works where placed.
- Base new work off `main` HEAD unless stacking (`--base=@`); stacked branches say so in the launch prompt. Stacked flow is parent-first: merge the parent to `main`, then `git rebase --onto main <old-parent> <child>`, then merge the child. Merging a child that still contains its parent's commits drags the parent's changes into `main` unreviewed — either merge the parent first or deliberately merge the parent *into* the child for a single joint review.
- **One live feature document per branch.** `odd/tasks/<feature>.md` is that branch's commit #1 (`AGENTS.md`). A round on the same branch — review findings, a fix round — **extends** it: new task IDs, one verbatim `## Log` entry, only the affected `S#` rewritten. Same principle `worktree-workflow.md` already applies to post-merge verification ("a third moment, not a fix round").
- **A second document on the same branch only when the first is `Status: Closed`**, declaring `Parent track: odd/tasks/<parent>.md` in its header. Precedent: `tea-login-harness-9443-fix-round.md` shares a branch with `tea-login-harness-9443.md`. Never **two live documents for one branch**: a fresh session must read exactly one file to know what is in flight.
- **Never the same path on two branches, and never a copy of a sibling branch's document in a new worktree.** The `refine-cilium-skills` add/add (plan on `main`, tracker on the branch) was guaranteed from the moment both existed. Branch from the commit that carries the plan, or record the sibling's file as deferred with a reason.
- **Three or more documents on one subject is a signal, not a habit.** The corpus already carries `fix-ci*` ×10, `headscale*` ×10 and `ntfy-*` ×5 (counted 2026-11-05), and no single document tells the story of any of them. Before the fourth, ask whether the subject needs one live document with a reopened task, not another branch.
- Parallel agent worktrees (herdr + gentle-shell long-term): set a marker (`wt config state marker set`) or `vars` owner per branch so `wt list` shows who runs where. Two orchestrators on overlapping paths is a collision, not parallelism.
- Worktrunk owns worktrees (`switch/list/remove`). Closure goes via `gt` PR (push branch, open PR with template, green L2+L3, fresh-session review, then `wt remove`). `wt merge` reserved for trivial single-commit docs exceptions with explicit justification in the PR body — never the default. Push, PR creation, PR merge (`gt pr merge`), worktree retire (`wt remove`), marker clear and branch delete are the agent's under the authorized session (`AGENTS.md` "Remotes: forgejo is canonical", L99); the human's act is the voice/chat approval token (`mergeá`, `apruebo`, `limpia`), never a UI click. Risk tier changes which gates and evidence are required, never who executes.
- **The operator arms auto-merge per PR, right after it is created; once armed the PR lands itself as soon as its checks go green** (and `default_delete_branch_after_merge` deletes the branch at merge). There is no merge step to wait for and no window after green: a later push *recreates* the deleted branch and moves the merged PR's `head.sha` (measured twice on 2026-10-31, 45 s and 6 s after green). A PR that goes green without being armed simply stays open (observed on #257) — so never assume "it merged" from a green run; check the PR state. Either way the scope, the tracker's terminal state and the evidence are final **at push time**; anything discovered afterwards goes in a follow-up PR. **Superseded by the approval-token doctrine (S5):** the merge is executed by the agent through CLI after the human's `mergeá`/`apruebo` token — arming auto-merge is no longer the path. This paragraph stays as the measured history behind the deadline rule (scope final at push, never infer a merge from a green run).
- Landing style is a merge commit (`--no-ff`, `update-strategy.md` rule 4) and the **PR title is the merge subject** → Conventional Commits on the title; branch slug SHOULD match the commit scope (`refine/victoriametrics` → `refactor(observability): …`). Squash only for a trivial single-commit PR.
- Delete the branch on merge (`remove.delete-branch` default). Stale branches are not archives — history lives in `main` + ADRs.

## Naming authority (agent decides, human overrides)

The agent always proposes the `<type>/<slug>` before `wt switch --create`
(validated: closed type set, slug regex, under ~30 chars, no redundant scope
like `victoriametrics-observability`). Creation needs human authorization — the
session's, not a per-command prompt — but the name itself is agent work: never
ask the human to author branch names or slugs as a permission prompt. The same
session authorization carries the push, the `pr create`, the `pr merge`, the `wt remove`,
the marker clear and the branch delete that follow
(`AGENTS.md` "Remotes: forgejo is canonical", L99); the approval itself (`mergeá`/`apruebo`/`limpia`) stays human. Explicitly
naming branch+base is a human override, not the default input.

## Examples

Good: `feat/headscale`, `refine/victoriametrics`, `fix/vmagent-selectors`, `docs/adr-audit`, `pilot/kopiur-eval`
Bad: `refine/victoriametrics-observability` (redundant — victoriametrics IS observability here), `fix_the_thing`, `Feature/Headscale`, `headscale` (no type), `wip/stuff`

## References

- [conventionalbranch.org](https://conventionalbranch.org) — `<type>/<description>` grammar (note: our `refine/` + `pilot/` are homelab extensions, documented above).
- [Worktrunk standard](worktrunk-standard.md) — adopted/rejected hooks, why worktrunk persists, approvals rigor.
- [Worktrunk tips & patterns](https://worktrunk.dev/tips-patterns/) — stacked branches, agent handoffs, per-worktree markers/vars.
- [Worktrunk config](https://worktrunk.dev/config/) — `worktree-path` templates and `sanitize` filter.
