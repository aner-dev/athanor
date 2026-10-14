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

## Operational runbook (T6)

Re-run this sequence after any `tea` bump, login change, or when an agent
reports `tea` misbehaving. All commands assume
`export XDG_CONFIG_HOME=/home/aner/.config` (§1).

### Re-verify the install

```sh
tea --version                          # expect 0.16.0 (pinned, §Re-pin)
mise which tea                         # must resolve inside this repo
mise install --locked                  # green: lockfile + checksums enforced
tea logins list                        # athanor default, local, codeberg present
tea logins status                      # each login: valid or failed, names only
```

### Re-verify command coverage

Every `tea` command cited in the skills must keep resolving. Spot-check the
plural `-h` form (nested `--help` does not resolve — known `tea` quirk):

```sh
tea issues create -h && tea pulls create -h && tea pulls edit -h \
  && tea pulls merge -h && tea labels create -h \
  && tea milestones create -h && tea releases create -h \
  && tea actions runs logs -h && tea api -h
```

Live `list` rows additionally need a valid login (see troubleshooting).

### Re-pin `tea`

Pinned in `mise.toml` as `"aqua:gitea.com/gitea/tea" = "0.16.0"` (aqua
registry: `pkgs/gitea.com/gitea/tea/registry.yaml` upstream; checksums land in
`mise.lock` per platform and `mise install --locked` enforces them). To bump:

1. Set the new version in `mise.toml` (plain `0.16.0` style — aqua resolves
   the upstream `v`-prefixed tag on its own).
2. Run `mise install` (refreshes `mise.lock`), then `mise install --locked`
   to confirm green. Benign warnings: aqua `repo_owner`/`repo_name`
   notices do not block a pinned install.
3. Re-run this runbook's verification above and record the new version in
   `odd/tasks/tea-agentic-skills.md`.

### Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `tea logins list` empty | `XDG_CONFIG_HOME` wrong or unset — re-export per §1 |
| 403 on `/api/v1/user` (`logins status` fails) | Login token dead; pick another `--login`, report which login failed, stop — never mint/print tokens |
| `Error: No help topic` | Singular or `--help` form — use `tea <plural> <subcommand> -h` |
| `mise` fails on `read_file` age-key template | Sandbox `XDG_CONFIG_HOME` not set — re-export per §1 (pre-existing quirk) |
| `mise registry tea` finds nothing | No short-name exists — the pin must use the full `aqua:gitea.com/gitea/tea` backend path |
| Live `list` 403s but flags check out | Token lacks repo scope; flags stay valid, rows stay unverified until access is granted |

## References

- `.opencode/skills/tea-core/SKILL.md` — login/XDG/remote/api command reference.
- `.opencode/skills/tea-pr-workflow/SKILL.md` — template PR lifecycle.
- `docs/conventions/forgejo-pr-body.md` — `--description-file` enforcement.
- `docs/conventions/branch-worktree-naming.md` — `<type>/<slug>` vocabulary, closure via `tea` PR.
- `docs/conventions/update-strategy.md` — rebase-private / merge-shared rule.
