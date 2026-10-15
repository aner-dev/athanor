---
name: tea-core
description: "Trigger: tea, forgejo CLI, gitea CLI, login, XDG_CONFIG_HOME, codeberg, athanor, tea api. Log in, select the target instance, and run read-only tea commands with the correct global flags and output formats."
license: Apache-2.0
metadata:
  author: aner
  version: "0.0.1"
  status: experimental
  tags: "tea,forgejo,gitea,cli,logins,api"
  adr: ""                           # optional: governing ADR number
---

# Tea Core

`tea` 0.16.0 is the CLI for Forgejo/Gitea. This skill covers login, instance
selection, remotes, global flags, and the `api` escape hatch. PR work lives in
`tea-pr-workflow`.

## Activation Contract

Apply when logging in, picking a Forgejo instance, listing issues/pulls/labels/
milestones, or calling the API directly. Output feeds push/PR commands and
`tea-pr-workflow`. Never mutate state here beyond `logins add` (no
create/edit/close/merge).

## Hard Rules

- **Export XDG first — the sandbox footgun.** `tea` reads its config from
  `$XDG_CONFIG_HOME/tea`. In sandboxes where `XDG_CONFIG_HOME` is unset or
  points elsewhere, `tea` sees zero logins. Prefix every invocation:
  `XDG_CONFIG_HOME=/home/aner/.config tea ...`. Without the prefix, `tea
  logins list` comes back empty even though the logins exist.
- **Pass `--login` whenever the target is not the default.** Known logins
  (`tea logins list`): `athanor` (default, `https://forgejo.athanor.local`),
  `local` (`http://localhost:3000`), `codeberg` (`https://codeberg.org`).
  Bare commands hit the default (`athanor`); anything else needs
  `--login local` or `--login codeberg` explicitly.
- **`forgejo` remote is canonical for push/PRs.** `git remote -v` shows
  `forgejo` (Forgejo, canonical), plus `github`, `github-backup`, and `origin`
  (Codeberg) — those three are mirrors, never feature-work destinations. Push
  branches to `forgejo`; resolve tea context with `--remote forgejo` when the
  checkout is ambiguous.
- **Use plural subcommand forms.** `tea issues`, `tea pulls`, `tea labels`,
  `tea milestones`. Prefer plural forms (`tea <plural> <subcommand> -h`,
  e.g. `tea pulls create -h`); singular aliases resolve help but scripts use
  the plural for consistency.
- **Token redaction.** Print login *names* only (`athanor`, `local`,
  `codeberg`). Never print token values, never `grep` secrets out of
  `$XDG_CONFIG_HOME/tea`, never paste tokens into PR bodies or logs.

## Decision Gates

| Need | Decision | Command |
|---|---|---|
| Which instance am I talking to? | Default `athanor` unless `--login` says otherwise | `tea logins list` |
| Read-only list in scripts | `--limit` + `-o simple` (or `csv`/`tsv`/`yaml`/`json`) | `tea issues list --limit 5 -o simple` |
| Wrong repo resolved from `$PWD` | Pin it: `--repo owner/name` or `--remote forgejo` | `tea pulls list --repo <owner>/<name>` |
| Endpoint `tea` has no subcommand for | `tea api` with `{owner}`/`{repo}` placeholders | See Execution Steps §5 |
| Auth broke (403/401) | Check login status, not the token value | `tea logins status` (names only) |
| No login matches repo / `localhost` refused | Revive `local`: forward in-cluster Forgejo to :3000, pin `--login local --repo` | See Execution Steps §10 |
| Cut/tag a release with files | `--tag` + repeatable `--asset`, notes via `--note-file` | `tea releases create v1.2.0 --note-file notes.md -a dist/app.tar.gz` |
| CI broke on Forgejo | Filter runs, then read the job log | `tea actions runs list --status failure --branch main`, `tea actions runs logs <id>` |

## Execution Steps

1. **Export and verify.** `export XDG_CONFIG_HOME=/home/aner/.config`, then
   `tea logins list` — `athanor` must show as default.
2. **List with paging and format.** Every list takes `--page`/`--limit`
   (`--lm` alias) and `--output`/`-o` (`simple`, `table`, `csv`, `tsv`,
   `yaml`, `json`):
   `tea issues list --limit 5 -o simple`,
   `tea pulls list --limit 5 -o simple`.
3. **Scope explicitly.** `--login <name>` selects the instance;
   `--repo <owner>/<name>` pins the repository slug; `--remote <name>`
   discovers the login from a git remote (use `forgejo` for feature work).
4. **Manage logins.** `tea logins add -h` owns the verified flags:
   `--name/--url/--token/--scopes/--git-credentials` (plus `--user/--password`
   basic-auth pair). Prefer interactive `tea logins add`; pass `--token` only
   from a redacted source, never inline in shared transcripts.
5. **Fall through to `tea api`.** Authenticated raw requests; `{owner}` and
   `{repo}` expand from repo context. Verified flags: `-X/--method`
   (`GET,POST,PUT,PATCH,DELETE`), `-f/--field key=value` (string body),
   `-F/--Field key=value` (typed body, `@file`/`@-` for file/stdin),
   `-H/--header key:value`, `-d/--data` (raw JSON, `@file`/`@-`, cannot
   combine with `-f`/`-F`). A body via `-f`/`-F`/`-d` defaults to POST unless
   `-X` is set. Quote endpoints containing `?`/`&`:
   `tea api '/repos/{owner}/{repo}/issues?state=open'`.
6. **Labels and milestones (read side).** `tea labels list`, `tea milestones
   list` share the global `--login/--repo/--remote/--output/--page/--limit`
   flags. Create side: `tea labels create` (`--name/--color/--description/
   --file`), `tea milestones create` (`--title/--description/--deadline/
   --expires/--state`).
7. **Cut releases.** `tea releases create [<tag>]` — verified flags: `--tag`
   (Gitea creates the tag if missing), `--target` (branch/commit, defaults to
   the repo default branch), `--title/-t`, `--note/-n`, `--note-file/-f`
   (file wins over `--note`; prefer the file for long notes, same doctrine as
   `--description-file`), `--draft/-d`, `--prerelease/-p`, `--asset/-a
   <file>` (repeatable). Read side: `tea releases list`. Post-hoc assets:
   `tea releases assets create/list/delete`.
8. **Follow Actions runs.** `tea actions runs list` filters: `--status`
   (`success|failure|pending|queued|in_progress|skipped|canceled`),
   `--branch`, `--event`, `--actor`, `--since/--until`, plus
   `--page/--limit`. Detail: `tea actions runs view <run-id>`; logs:
   `tea actions runs logs <run-id> [--job <id>] [--follow/-f]` (`--follow`
   needs an in-progress job); cancel: `tea actions runs delete <run-id>`.
9. **Shape JSON with jq.** Prefer `tea ... -o json | jq ...` over scraping
   human tables in scripts (`jq` pinned in `mise.toml`).
10. **Recover a dead login.** When `--remote forgejo` matches nothing (falls
    back to another login) or `http://localhost:3000` refuses: the `local`
    login needs a live listener, and Forgejo runs in-cluster. Revive it:
    `kubectl port-forward -n forgejo svc/forgejo-forgejo-http 3000:3000 &`,
    verify with `tea pulls list --login local --repo forgejo_admin/athanor
    --limit 1 -o simple`, then scope every command with `--login local
    --repo <owner>/<name>` (`--remote forgejo` never resolves without a
    matching login). Tear down the forward when done.

## Output Contract

Return: the effective login name and instance URL; the scoped repo slug or
remote; the exact command run (tokens redacted); list output in the requested
`-o` format.

## References

- `tea --help`, `tea <plural> <subcommand> -h` (canonical flag source,
  tea 0.16.0; nested `--help` does not resolve, use `-h`).
- deevus/tea-skills — upstream tea skill, read once for command coverage.
- pkulik0/gitea-skill — upstream Gitea skill, read once for API patterns.
- `docs/conventions/forgejo-pr-body.md` — PR body enforcement (consumer).
- `docs/conventions/branch-worktree-naming.md` — branch vocabulary (consumer).
