# Tea Agent Standard (XDG, Login, Remote, Redaction)

Normative core for agents driving `tea` 0.16.0 in this repo. Command reference
lives in the skills (`.opencode/skills/tea-core`, `.opencode/skills/tea-pr-workflow`);
this file owns the four rules every agent session must follow. Operational
runbook (re-verification, re-pin, troubleshooting) lands here in T6.

## 1. XDG_CONFIG_HOME is mandatory

`tea` reads its config from `$XDG_CONFIG_HOME/tea`. In sandboxes where
`XDG_CONFIG_HOME` is unset or points elsewhere, `tea` sees zero logins even
though they exist. Every invocation uses the prefix (or an exported variable):

```sh
export XDG_CONFIG_HOME=/home/aner/.config
tea logins list   # athanor must show as default
```

The same prefix applies to `mise` in this repo: without it, `mise` fails
evaluating the `read_file` age-key template (pre-existing sandbox quirk, not a
`tea` problem).

## 2. Login selection

| Login | URL | Use |
|---|---|---|
| `athanor` (default) | `https://forgejo.athanor.local` | All feature work |
| `local` | `http://localhost:3000` | Local Forgejo debugging |
| `codeberg` | `https://codeberg.org` | Mirror read-only |

Bare commands hit the default (`athanor`). Anything else passes `--login`
explicitly. When auth breaks (401/403), run `tea logins status` and read login
*names* only — never re-print tokens, never mint a replacement silently; report
which login failed and stop.

## 3. `forgejo` remote is canonical

`git remote -v` shows `forgejo` (canonical) plus `github`, `github-backup`,
and `origin` (Codeberg) as mirrors. Push branches to `forgejo`; resolve
ambiguous `tea` context with `--remote forgejo`; never open feature PRs against
mirrors. Branch moves follow `docs/conventions/update-strategy.md`: rebase on
private branches, merge-only on shared/`main`, with `git rev-parse @{u}` as
pre-check evidence before any rebase/merge/force-push.

## 4. Token redaction

Print login names only (`athanor`, `local`, `codeberg`). Never print token
values, never `grep` inside `$XDG_CONFIG_HOME/tea`, never paste tokens into PR
bodies, logs, or skill output (precedent:
`docs/rotation-debt-2026-10-10.md` — a past `grep` leaked `tea` tokens).

## References

- `.opencode/skills/tea-core/SKILL.md` — login/XDG/remote/api command reference.
- `.opencode/skills/tea-pr-workflow/SKILL.md` — template PR lifecycle.
- `docs/conventions/forgejo-pr-body.md` — `--description-file` enforcement.
- `docs/conventions/branch-worktree-naming.md` — `<type>/<slug>` vocabulary, closure via `tea` PR.
- `docs/conventions/update-strategy.md` — rebase-private / merge-shared rule.
