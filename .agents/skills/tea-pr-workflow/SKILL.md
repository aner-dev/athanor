---
name: tea-pr-workflow
description: "Trigger: tea pr, pull request, forgejo PR, PR review, merge PR, draft PR, PR template. Create, list, review, and merge Forgejo pull requests with the repo template body and branch-naming conventions."
license: Apache-2.0
metadata:
  author: aner
  version: "0.0.1"
  status: experimental
  tags: "tea,forgejo,pr,pull-request,merge,review"
  adr: ""                           # optional: governing ADR number
---

# Tea PR Workflow

Create, list, review, and merge Forgejo PRs with `tea pulls`. Assumes
`tea-core` (XDG export, login selection, `forgejo` remote). All flags below
verified against tea 0.16.0 via `tea pulls <subcommand> -h`.

While the `:443` front door answers 403 (upstream `cilium/cilium#49297`), reach
Forgejo through `scripts/tea-forgejo.sh` — it takes the same arguments as `tea`
and injects `--login athanor --repo <slug>` for you
(`docs/guides/tea-agent-skills.md` §5).

## Activation Contract

Apply when opening, listing, checking out, reviewing, or merging a PR. Output
feeds the merge commit and worktree closure. This skill never pushes code —
push the branch to the `forgejo` remote first, then create the PR.

## Hard Rules

- **PR body comes from the template file, never inline `-d`.** Copy
  `.forgejo/PULL_REQUEST_TEMPLATE.md` to a temp file, fill every section (the
  `| File | Change |` table MUST match the diff scope), and pass
  `--description-file <file>`. A PR opened with short `-d` or with missing
  template sections is blocked until the body is completed
  (`docs/conventions/forgejo-pr-body.md`).
- **Branch names follow the closed vocabulary.** `<type>/<slug>` per
  `docs/conventions/branch-worktree-naming.md`: `feat/`, `fix/`, `refine/`,
  `docs/`, `pilot/`, `chore/`. The squash-merge message follows Conventional
  Commits and the branch slug SHOULD match the commit scope. Never invent a
  new prefix without amending the convention.
- **Use plural forms.** `tea pulls ...` everywhere: prefer plural forms
  (`tea <plural> <subcommand> -h`, e.g. `tea pulls create -h`); singular
  aliases resolve help but scripts use the plural for consistency.
  `tea pr` / `tea pull` execute as aliases.
- **Out of scope — do not document here:** wiki, SSH-keys, webhooks,
  time-tracking, org-labels. (They exist as `tea` entities but belong to
  other skills.)

## Decision Gates

| Need | Decision | Command |
|---|---|---|
| Open a PR | `--title` + `--description-file`, `--base`/`--head` | `tea pulls create ...` |
| Early / not ready | `--draft` (prepends `WIP: `) | create with `--draft`, or edit with `--draft` later |
| Ready for review | Strip the `WIP:` prefix | `tea pulls edit <idx> --ready` |
| Request reviewers | `--add-reviewers` / `--remove-reviewers` | `tea pulls edit <idx> --add-reviewers <users>` |
| Approve / request changes | `approve [<comment>]` / `reject <reason>` (reason required) | `tea pulls approve 12`, `tea pulls reject 12 "reason"` |
| Land it | `--style merge\|rebase\|squash\|rebase-merge` (default `merge`) | `tea pulls merge <idx> --style squash` |
| Withdraw / restore | `close` / `reopen` | `tea pulls close 12`, `tea pulls reopen 12` |

## Execution Steps

1. **Push first, then create.** `git push -u forgejo <type>/<slug>`, then:
   ```sh
   cp .forgejo/PULL_REQUEST_TEMPLATE.md /tmp/opencode/pr-body.md
   # fill every section in /tmp/opencode/pr-body.md
   tea pulls create --title "<scope>: short summary" \
     --description-file /tmp/opencode/pr-body.md \
     --base main --head <type>/<slug>
   ```
   Verified create flags: `--head`, `--base/-b`, `--draft`, `--agit`,
   `--topic`, `--edits/--allow-maintainer-edits`, plus shared
   `--title/-t`, `--description/-d`, `--description-file`,
   `--labels/-L`, `--assignees/-a`, `--milestone/-m`, `--deadline/-D`.
   `--head` defaults to the current branch; `--base` defaults to the repo
   default branch — pass both explicitly.
2. **List and inspect.** `tea pulls list --state open --limit 10 -o simple`;
   `tea pulls <idx>` shows detail. List supports `--fields/-f`, `--state
   (all|open|closed)`, `--page/--limit`, `--login/--repo/--remote/--output`.
3. **Check out for review.** `tea pulls checkout <idx> --branch/-b` creates
   the local branch when missing. Interactive line review is `tea pulls
   review <idx>`.
4. **Edit metadata.** `tea pulls edit <idx>` — verified flags:
   `--title`, `--description`, `--description-file`, `--add-labels/
   --remove-labels`, `--set-assignees/--add-assignees/--remove-assignees`,
   `--milestone`, `--deadline`, `--add-reviewers/--remove-reviewers`
   (comma-separated usernames), `--draft` (idempotent `WIP:` prepend),
   `--ready` (strips leading `WIP:`/`[WIP]`). Unset a property with an empty
   string (e.g. `--milestone ""`).
5. **Approve or reject.** `tea pulls approve <idx> [<comment>]`;
   `tea pulls reject <idx> <reason>` — the reason is a required positional
   argument. Both take `--login/--repo/--remote/--output` only.
6. **Merge.** `tea pulls merge <idx> --style <merge|rebase|squash|
   rebase-merge> --title "<msg>" --message "<body>"`. Default style is
   `merge`; squash message follows Conventional Commits, no
   `Co-Authored-By`.
7. **Close/reopen without merging.** `tea pulls close <idx> [<idx>...]`,
   `tea pulls reopen <idx> [<idx>...]`.

## Output Contract

Return: the PR index and URL; the `--base`/`--head` pair; the merge style
used; whether the body came from `--description-file` (must always be yes
for real PRs); the filled template file path.

## References

- `.forgejo/PULL_REQUEST_TEMPLATE.md` — the single PR template (canonical body).
- `docs/conventions/forgejo-pr-body.md` — `--description-file` enforcement, blocked definition.
- `docs/conventions/branch-worktree-naming.md` — `<type>/<slug>` vocabulary, worktree closure via `tea` PR.
- `tea pulls create -h`, `tea pulls edit -h`, `tea pulls merge -h`, `tea pulls checkout -h` (canonical flag source, tea 0.16.0).
- deevus/tea-skills — upstream tea skill, read once for command coverage.
- pkulik0/gitea-skill — upstream Gitea skill, read once for API patterns.
