# Forgejo PR Body Enforcement

Every `tea pr create` MUST use `--description-file` with the full template
filled. Short `-d` one-liners lose the template; the web UI autocompletes it
only from the default branch, so CLI must pass the complete body explicitly.

Template: `.forgejo/PULL_REQUEST_TEMPLATE.md` (single template, must land in
`main` to autocomplete the web UI).

## Rule

1. Copy the template to a temp file, fill every section, keep all headers.
2. Create the PR with `--description-file` pointing at the filled file.
3. `Linked task` is optional (`odd/tasks/<name>.md` or `n/a`) — never a
   `Closes #N` gate. The `| File | Change |` table MUST match the diff scope.

## Blocked definition

A PR missing template sections, with an empty table, or opened via short
`-d` instead of `--description-file`, is blocked until the body is completed.

## Example

```sh
cp .forgejo/PULL_REQUEST_TEMPLATE.md /tmp/opencode/pr-body.md
# fill every section in /tmp/opencode/pr-body.md
tea pr create --title "docs(scope): short summary" --description-file /tmp/opencode/pr-body.md --base main
```

## Why

`branch-worktree-naming.md` + `AGENTS.md` mandate "PR with template", but only
the exact `--description-file` command makes it real for `tea`. Long templates
get ignored, so this standard adds the minimum: linked task, change table,
conventional/no-attribution reminder, and the CLI note — nothing else.

## Non-goals

No issue-first gate, no `type:*` labels, no self-approval checkbox (single-dev
theater), no screenshots (IaC repo), no L6/`flux diff` in CI (never runs blind;
shift-left is schema + render only).
