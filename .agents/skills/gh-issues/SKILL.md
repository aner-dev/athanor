---
name: gh-issues
description: >
  File and manage GitHub issues through the `gh` CLI with this repo's
  standard. Use when an agent must open an issue upstream, comment on or
  close an existing issue, or draft a bug / feature / upstream-request
  report. Covers the body format, the draft -> confirm -> publish gate,
  identity verification after a rename redirect, and the per-type templates.
license: Apache-2.0
---

# GitHub Issues (draft, confirm, publish)

You file issues on GitHub with `gh`. Doctrine lives in
`docs/conventions/github-cli-standard.md` §6; THIS skill is the executable
layer. When doctrine and this skill disagree, doctrine wins and this skill
gets fixed.

An issue is a **write against a third party's repository**. Treat it like a
pull request: it is not yours to publish without a human saying so.

## The flow (non-negotiable)

```
1. DRAFT     compose repo + title + body; show it; publish nothing
2. CONFIRM   the human explicitly confirms repo + title + body
3. PUBLISH   create the issue, then verify the returned URL
```

Step 2 is a human act. Silence is not confirmation. Auto-publishing is
forbidden — including for obvious upstream reports and for issues the human
already described in words. When the user asks you to "file an issue", that
authorises the draft; the publish still needs the confirmation.

## 1. Draft

Write the body to a file, then run the harness in draft mode:

```sh
mise run gh:issue:new -- --profile human --repo OWNER/NAME --title "bug: short symptom" --body-file /tmp/issue.md
```

It prints the draft — repo, title, body, profile and the **acting account**
— and publishes nothing. Equivalent direct call:

```sh
scripts/gh-harness.sh issue-new --profile human --repo OWNER/NAME --title "..." --body-file /tmp/issue.md
```

`gh issue create --body-file` (not `--body`) is mandatory: it keeps the
markdown intact and keeps the body out of argv.

`--profile human` is the default and the right choice for **external**
repositories: C1 (OAuth) lives in the human profile's credential store, and
a GitHub App or a fine-grained PAT cannot write outside the repositories you
own. Use `--profile agent` only for work on our own repositories (C2/C3).

## 2. Confirm

Show the human the exact repo, title and body, and wait. If the human edits
any of them, re-draft and re-confirm.

## 3. Publish

```sh
mise run gh:issue:new -- --profile human --repo OWNER/NAME --title "..." --body-file /tmp/issue.md --publish
```

The wrapper prints the **acting account** first (`publishing as <login>`) —
confirm it is the identity the human expects, because an upstream issue is
written under it — then creates the issue, then verifies the owner. It exits
`3` when the returned URL points at a different owner than the one requested
— that is the rename-redirect case below, and it needs a human decision, not
a retry.

If the acting account cannot be resolved, the publish is refused (exit 2):
never file an issue under an unknown identity.

Direct `gh` call, if you need it:

```sh
gh issue create --repo OWNER/NAME --title "..." --body-file /tmp/issue.md
```

## Body format

Every body uses these sections, in this order, with the section names kept
verbatim. A section that does not apply says `N/A`; it is never deleted, so
the shape stays comparable across issues.

```markdown
## Summary
<one paragraph: what is wrong and what the reporter wants>

## Environment
<version, platform, configuration that matters>

## Reproduction
<numbered steps that reproduce the issue>

## Expected
<what should happen>

## Actual
<what happens instead, including exact error text>

## Additional Context
<logs, links, prior attempts — optional>
```

## Templates by type

| Type | Title shape | Required sections | Extra rule |
|---|---|---|---|
| Bug | `bug: <short symptom>` | Summary, Environment, Reproduction, Expected, Actual | include the exact error text |
| Feature | `feat: <short capability>` | Summary, Environment (or `N/A`), Expected, Additional Context | state the use case, not the solution |
| Upstream request | `upstream: <short ask>` | Summary, Environment, Additional Context | name the repo explicitly, link the local context |

## Identity verification (after publishing)

Renames redirect **silently**: `sst/opencode` lands on `anomalyco/opencode`
(issue #56102). The issue is created, but on a repository you did not name.

After every publish:

1. Read the owner from the returned URL (`https://github.com/<owner>/...`).
2. Compare it with the owner you requested.
3. If they differ, record the **real home** in the tracker and report it to
   the human. Do not retry into the redirected repo.

The `gh-harness` wrapper does this check and exits `3` on a mismatch.

## Lifecycle commands

```sh
gh issue list --repo OWNER/NAME --state open
gh issue comment 123 --repo OWNER/NAME --body-file /tmp/comment.md
gh issue edit 123 --repo OWNER/NAME --add-label bug
gh issue close 123 --repo OWNER/NAME --reason completed
```

Comments and edits are writes too: draft the text, confirm it, then send it.

## Language

External repositories get **English**. Use the language of the target
context when that context is not English (a Spanish thread, a Spanish
tracker, a Spanish user request). This repo's own artifacts stay English
unless the user asks otherwise.

## Credentials

Opening an issue on an **external** repo uses the human OAuth login (C1) —
a GitHub App is not installed there, and a fine-grained PAT is bound to the
repositories you own. If the human profile's login is a fine-grained PAT
(`gh auth status` shows no `Token scopes` line and the token starts with
`github_pat_`), it will NOT be able to open an upstream issue: the account
needs an OAuth login (`gh auth login`) or a classic PAT with `repo` scope.

See `gh-core` for the profile rules and
`docs/conventions/github-cli-standard.md` §2 for the class matrix.

## References

- `docs/conventions/github-cli-standard.md` §6 — the normative issue standard.
- `.agents/skills/gh-core/SKILL.md` — profiles, credentials, `gh api`.
- `scripts/gh-harness.sh` — the `issue-new` wrapper.
- `docs/conventions/pr-standard.md` — the Forgejo PR body shape (same discipline).
