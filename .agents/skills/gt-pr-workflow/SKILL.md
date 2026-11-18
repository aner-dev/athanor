---
name: gt-pr-workflow
description: "Trigger: gt pr, pull request, forgejo PR, PR review, merge PR, draft PR, PR template. Create, list, review, and merge Forgejo pull requests with the repo template body and branch-naming conventions."
license: Apache-2.0
metadata:
  author: aner
  version: "0.2.0"
  status: experimental
  tags: "gt,forgejo,pr,pull-request,merge,review"
  adr: ""                           # optional: governing ADR number
---

# Gt PR Workflow

Create, list, review, and merge Forgejo PRs with `gt pr`. Assumes
`gt-core` (host/user selection, `forgejo` remote). All flags below
verified against gt 1.2.0 (re-probed 2026-11-13) via
`gt pr <subcommand> --help`.

Reach Forgejo agent-first: **`mise run gt:agent -- <gt args>`** is the one
canonical agent command. `scripts/gt-forgejo.sh` runs INSIDE `gt-agent` — it
materializes the credential from OpenBao and then injects `--host/--user/-R`,
so **never pass the wrapper path as gt arguments**
(`mise run gt:agent -- scripts/gt-forgejo.sh pr create ...` nests the wrapper in
the materializer, which injects nothing). The bare wrapper
(`scripts/gt-forgejo.sh <gt args>`) is the human-shell path
(`docs/guides/gt-agent-skills.md` §5).

Always pass **explicit `-R <owner>/<repo>`** (`-R forgejo_admin/athanor` in this
repo) on `pr create`/`pr edit`. Symptom `read:organization` on `pr create` or
`pr edit` = the repo was not resolved, not a missing scope: the remedy is the
explicit `-R`, never more scopes.

## Activation Contract

Apply when opening, listing, checking out, reviewing, or merging a PR. Output
feeds the merge commit and worktree closure. This skill never pushes code —
push the branch to the `forgejo` remote first, then create the PR.

## Hard Rules

- **PR body comes from the template file, never inline `-b`.** Copy
  `.forgejo/PULL_REQUEST_TEMPLATE.md` to a temp file, fill every section (the
  `| File | Change |` table MUST match the diff scope), and pass
  `--body-file <file>`. A PR opened with short `-b` or with missing template
  sections is blocked until the body is completed
  (`docs/conventions/forgejo-pr-body.md`).
- **Branch names follow the closed vocabulary.** `<type>/<slug>` per
  `docs/conventions/branch-worktree-naming.md`: `feat/`, `fix/`, `refine/`,
  `docs/`, `pilot/`, `chore/`. The squash-merge message follows Conventional
  Commits and the branch slug SHOULD match the commit scope. Never invent a
  new prefix without amending the convention.
- **Every commit signed and signed-off.** `git commit -S -s` always: GPG
  signature + `Signed-off-by` trailer, author = human operator, no AI
  `Co-Authored-By`. Before opening, verify
  `git log --show-signature <base>...HEAD` is all `G`. Crypto is enforced
  by Forgejo branch protection, never by a CI job.
- **Non-interactive by default in scripts.** On a terminal `gt pr create`
  without flags asks for title/body/next-step; any flag (even `--head`)
  skips the questions. A branch not on the remote yet is pushed after
  confirmation — without a terminal pass `--yes`. Always pass `--no-input`
  (or `--yes` where a push/confirmation is intended) in automation.
- **Metadata defaults: assignee + one `type:*` label, always.** Every PR
  leaves with `--assignee <creator>` and exactly one `type:*` label derived
  from the branch prefix via
  `docs/conventions/branch-worktree-naming.md` (Prefix → commit-type →
  PR-label mapping; e.g. `fix/` → `type:bug`). Verify the label exists with
  `gt label list` first — never invent a label; if the mapped one is missing,
  create the PR without it and note the gap. Reviewers, milestone and project
  stay opt-in only (never invented): most tracks use none.
- **Out of scope — do not document here:** wiki, SSH-keys, webhooks,
  time-tracking, org-labels. (They exist as `gt` entities but belong to
  other skills.)

## When the HTTP edge is down

Measured on 2026-11-11, and the asymmetry is the diagnosis:

- **`git push` over `ssh://…:2222` succeeds while `https://forgejo.athanor.local/api/…`
  fails.** That pair isolates the fault to the gateway→pod HTTP leg — never the server,
  never the credential. Do not go hunting for scopes, tokens or `auth status` on a 5xx.
- **`503`** means no healthy upstream behind the Gateway. The documented fingerprint is the
  ~60 s settling window after `kubectl -n kube-system rollout restart ds/cilium`: 503 at
  ~5.0 s with `connect_fail`. Retry after the window; it clears without intervention
  (`odd/tasks/gateway-envoy-repair.md` L47).
- **`403` in single-digit milliseconds** is not an outage: you reached Envoy and/or the app,
  and something answered. Treat it as authorization or routing.
- **`404` on `http://` but a `403`/`200` on `https://`** is a scheme error — the Gateway route
  is TLS-only.
- **There is no verified fallback for `gt pr create` during a true HTTP outage.** The branch
  survives on the remote because the SSH push works, so the recoverable unit is only the PR
  object: create it when the edge returns. Do not invent a substitute path (no
  `--host`-to-ClusterIP recipe is verified here) — record the gap instead.

## Decision Gates

| Need | Decision | Command |
|---|---|---|
| Open a PR | `--title` + `--body-file`, `--base`/`--head`, `-R` | `gt pr create ...` |
| Early / not ready | `--draft` | create with `--draft`, or edit with `--draft` later |
| Ready for review | Strip the `WIP:` prefix | `gt pr ready <n>` (or edit with `--ready`) |
| Request reviewers | `--add-reviewer` / `--add-reviewer-team` | `gt pr edit <n> --add-reviewer <users>` |
| Review: approve / changes / comment | `--approve` / `--request-changes` / `--comment` | `gt pr review <n> --approve --body ...` |
| Land it | `--method/--squash/--rebase/--merge` (default: repo setting) | `gt pr merge <n> --squash` |
| Withdraw / restore | `close` / `reopen` (`-c` leaves a comment first) | `gt pr close 12`, `gt pr reopen 12` |

## Execution Steps

1. **Push first, then create.** `git push -u forgejo <type>/<slug>`, then:
   ```sh
   cp .forgejo/PULL_REQUEST_TEMPLATE.md /tmp/opencode/pr-body.md
   # fill every section in /tmp/opencode/pr-body.md
   # label from the branch prefix mapping; check it exists: gt label list
   mise run gt:agent -- pr create -R forgejo_admin/athanor \
     --title "<type>(<scope>): short summary [<type>/<slug>]" \
     --body-file /tmp/opencode/pr-body.md \
     --base main --head <type>/<slug> \
     --assignee <creator> --label <type:*> --no-input
   ```
   Title suffix `[<type>/<slug>]` is mandatory: Forgejo list hides source branch (#5009/#6522).
   Verified create flags: `-R/--repo` (always pass it explicitly; omitting it
   on an SSH-remote checkout surfaces as `read:organization`), `--head`
   (default: current branch), `--base`
   (default: repo default branch — pass both explicitly), `--draft`,
   `--title/-t`, `--body/-b`, `--body-file/-F` (file wins), `--label/-l`,
   `--assignee/-a`, `--milestone/-m`, `--deadline`, `--reviewer/-r`,
   `--reviewer-team`, `--project/-p`, `--allow-maintainer-edits`,
   `--agit`, `--attachment`, `--editor/-e`, `--fill`, `--topic`, `--web`.
2. **List and inspect.** `gt pr list --state open --limit 10`;
   `gt pr view <n>` shows detail. List filters: `--author/--assignee/-A/-a`
   (`@me`), `--base/-B`, `--head/-H`, `--label/-l` (`repo:`/`org:` prefixes),
   `--milestone`, `--search`, `--sort`, `--state (open|closed|merged|all)`,
   `--draft`, plus `--page/--limit/--json/--jq`.
3. **Check out for review.** `gt pr checkout <n> --branch/-b` creates the
   local branch when missing (`--detach`, `--update` available). Interactive
   line review is `gt pr review <n>` (prompts on a terminal; pass an explicit
   review type + `--body`/`--body-file` in scripts).
4. **Edit metadata.** `gt pr edit <n> -R <owner>/<repo>` — a missing `-R`
   here reports `read:organization` (same unresolved-repo symptom as create;
   fix it with `-R`, not with more scopes). Verified flags:
   `--title`, `--body`, `--body-file`, `--add-label/--remove-label`,
   `--set-labels`, `--set-assignees/--add-assignee/--remove-assignee`,
   `--milestone` (title/ID, `0` clears), `--remove-milestone`,
   `--deadline` (empty clears), `--add-reviewer/--remove-reviewer`,
   `--add-reviewer-team/--remove-reviewer-team`, `--add-project/
   --remove-project`, `--draft` (≡ `ready --undo`), `--ready`,
   `--allow-maintainer-edit`, `--base`.
5. **Review.** `gt pr review [<n>|<url>|<branch>] --approve |
   --request-changes | --comment` with `--body/--body-file`. Subcommands:
   `create`, `list`, `comments`, `reply`, `resolve`, `request`,
   `cancel-request`, `dismiss`/`undismiss`, `delete`, `submit`. Without a
   number, the PR of the current branch is selected.
6. **Merge.** `gt pr merge [<n>|<url>|<branch>]` — `--method
   {merge|rebase|rebase-merge|squash|fast-forward-only|manually-merged}`
   (default: the repository's default style) or shortcuts `--merge/--rebase/
   --squash`; `--title/-t`, `--message/-b`, `--message-file/-F`, `--editor`;
   `--delete-branch`; `--auto` (merge once checks succeed).
7. **Close/reopen without merging.** `gt pr close <n> [<n>...]`,
   `gt pr reopen <n> [<n>...]` (both take `-c/--comment`).

## Output Contract

Return: the PR index and URL; the `--base`/`--head` pair; the merge method
used; whether the body came from `--body-file` (must always be yes
for real PRs); the filled template file path; the signing check
(`git log --show-signature` all `G` + `Signed-off-by` present).

## References

- `.forgejo/PULL_REQUEST_TEMPLATE.md` — the single PR template (canonical body).
- `docs/conventions/forgejo-pr-body.md` — `--body-file` enforcement, blocked definition.
- `docs/conventions/branch-worktree-naming.md` — `<type>/<slug>` vocabulary, worktree closure via `gt` PR.
- `docs/guides/gt-agent-skills.md` — §5 two-layer access (agent shape vs human-shell wrapper).
- `gt pr create --help`, `gt pr edit --help`, `gt pr merge --help`, `gt pr checkout --help`, `gt pr review --help` (canonical flag source, gt 1.2.0).
