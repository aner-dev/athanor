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

### Pre-draft duplicate search

Before composing the body, run a duplicate search and paste the top-5 hits
into the draft so the human sees possible duplicates before confirming:

```sh
gh search issues --repo OWNER/NAME <keywords>
```

Show the top 5 (number + title + URL). If a hit looks like the same issue,
flag it in the draft and wait for the human call — never silently retitle
to dodge a duplicate.

### Pre-body YAML form awareness

Before composing the body, check whether the target repo uses a YAML issue
form:

```sh
gh api repos/OWNER/NAME/contents/.github/ISSUE_TEMPLATE
```

- When the listing shows a YAML form (`.yml`/`.yaml` with `template_choices`
or form frontmatter), honor its `template_choices` / required fields when
  composing the body.
- When a YAML form exists, still keep the 6-section body as the fallback
  content, mapped onto the form's fields.
- Never invent required answers: a required form field with no known value
  is left explicit (`N/A` / `unknown`) and flagged in the draft for the
  human to fill.
- When no `ISSUE_TEMPLATE` directory exists (404), use the 6-section body
  as-is.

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

**Who publishes decides the credential:**

- **The human, interactively**: `--profile human` → C1 (the OAuth login in
  the keyring). The maintainer on the other side answers the identity they
  recognise.
- **An agent, unattended**: `--credential c1a` → the agent's own narrow
  credential, materialised from OpenBao, agent profile, no keyring read:

  ```sh
  mise run gh:issue:new -- --credential c1a --repo OWNER/NAME --title "..." --body-file /tmp/issue.md
  ```

  The agent MUST NOT publish with the human's C1: the keyring holds one
  credential per (host, account), so borrowing C1 means acting as the human
  with no visible boundary.

## 2. Confirm

Show the human the exact repo, title and body, and wait. If the human edits
any of them, re-draft and re-confirm.

## 3. Publish

```sh
mise run gh:issue:new -- --profile human --repo OWNER/NAME --title "..." --body-file /tmp/issue.md --publish
```

The wrapper prints the **acting account** first (`publishing as <login>`) —
confirm it is the identity the human expects, because an upstream issue is
written under it — then creates the issue, then verifies the owner, then
runs the post-publish readback as verifiable proof:

```sh
gh issue view <n> --repo OWNER/NAME --json number,state,author,title,url
```

Keep that readback output with the draft record: it proves the issue number,
state, author, title and URL independently of the create-call output, in
addition to the existing owner-URL check. It exits
`3` when the returned URL points at a different owner than the one requested
— that is the rename-redirect case below, and it needs a human decision, not
a retry.

If the acting account cannot be resolved, the publish is refused (exit 2):
never file an issue under an unknown identity.

An agent publishes the same way, with its own credential:

```sh
mise run gh:issue:new -- --credential c1a --repo OWNER/NAME --title "..." --body-file /tmp/issue.md --publish
```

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

Opening an issue on an **external** repo needs a credential that can write
outside your own repositories, and a GitHub App cannot do that (it is not
installed there) nor can a fine-grained PAT (it is bound to repositories you
own).

- **Human**: C1 — the OAuth login in the keyring (`gh auth login`). If the
  login is a fine-grained PAT (`gh auth status` shows no `Token scopes` line
  and the token starts with `github_pat_`), it will NOT open an upstream
  issue: the account needs an OAuth login or a classic PAT with `repo` scope.
- **Agent**: **C1a** — its own narrow classic PAT in OpenBao, materialised
  by the harness (`--credential c1a`). The scope is not yet proven: GitHub's
  scope table does not enumerate "issues" under any scope, so `public_repo`
  is the candidate narrowest scope and the runbook carries the probe
  (`docs/guides/github-credentials-runbook.md`, C1a → "Scope verification").

See `gh-core` for the profile rules and
`docs/conventions/github-cli-standard.md` §2 for the class matrix.

## References

- `docs/conventions/github-cli-standard.md` §6 — the normative issue standard.
- `.agents/skills/gh-core/SKILL.md` — profiles, credentials, `gh api`.
- `scripts/gh-harness.sh` — the `issue-new` wrapper.
- `docs/conventions/pr-standard.md` — the Forgejo PR body shape (same discipline).
- `gentle-ai-issue-creation` skill — the general issue-creation discipline
  this flow follows without duplicating; the executable gates above
  (`--body-file`, draft→confirm→publish, acting-account) stay authoritative
here.
