# Forgejo PR Body Enforcement

Every `gt pr create` MUST use `--body-file` with the full template
filled. Short `-b` one-liners lose the template; the web UI autocompletes it
only from the default branch, so CLI must pass the complete body explicitly.

Template: `.forgejo/PULL_REQUEST_TEMPLATE.md` (single template, must land in
`main` to autocomplete the web UI).

## Rule

1. Copy the template to a temp file, fill every section, keep all headers.
2. Create the PR with `--body-file` pointing at the filled file.
3. `Linked task` is optional (`odd/tasks/<name>.md` or `n/a`) — never a
   `Closes #N` gate. The `| File | Change |` table MUST match the diff scope.

## Blocked definition

A PR missing template sections, with an empty table, or opened via short
`-b` instead of `--body-file`, is blocked until the body is completed.

## Docs-only scopes

No manifests, no contract, no code: L1-L4 entries are honestly `n/a` with
the reason (nothing in scope for the checker to render). The CI PR Gate
(L2/L3) running green on the branch IS the evidence — never invent local
checker output, and never skip the gate.

## Example

```sh
cp .forgejo/PULL_REQUEST_TEMPLATE.md /tmp/opencode/pr-body.md
# fill every section in /tmp/opencode/pr-body.md
# title carries the branch: Forgejo list hides source branch (#5009/#6522)
gt pr create --title "docs(scope): short summary [docs/<slug>]" --body-file /tmp/opencode/pr-body.md --base main
```

## Why

`branch-worktree-naming.md` + `AGENTS.md` mandate "PR with template", but only
the exact `--body-file` command makes it real for `gt`. Long templates
get ignored, so this standard adds the minimum: linked task, change table,
conventional/no-attribution reminder, and the CLI note — nothing else.

## Non-goals

No issue-first gate, no `type:*` labels, no self-approval checkbox (single-dev
theater), no screenshots (IaC repo), no L6/`flux diff` in CI (never runs blind;
shift-left is schema + render only).
