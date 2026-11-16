# Gt Agent Standard (Host, User, Repo, Redaction)

Normative core for agents driving `gt` 1.2.0 (`gitea/cli`, the official
successor to `tea`) in this repo (re-probed 2026-11-13 on
17.0.1+gitea-1.22.0). Command reference lives in the skills
(`.agents/skills/gt-core`, `.agents/skills/gt-pr-workflow`); this file owns the rules every
agent session must follow. Operational runbook (re-verification, re-pin,
troubleshooting) lands here in §6.

## 1. Config and credentials live outside the repo

`gt` keeps per-instance accounts in `hosts.yml` under the gitea-cli config
dir (`gt config path` prints the files) and tokens in the system keyring (or
a private file with `--credential-store file`). There is no single env var
that hides all accounts — instance selection is explicit per command (§2).

- `gt auth status` — shows every account gt can use, the active one per
  instance, and how each authenticates. Tokens are never printed, but every
  stored credential is resolved to report validity — so it reads the keyring
  once per account and is a **human** command. An agent diagnoses with
  `mise run gt:doctor`.
- `gt auth status --verify` — checks each credential against its instance
  (fails with exit 4 when a credential is missing or rejected; with `--json`
  it exits 0 either way — read `credential_available`, `verified`, `error`).
- **NEVER run `gt auth token`** — it prints the access token to stdout.
  Diagnose auth with `status [--verify]`, never with `token`.

## 2. Account selection

`gt auth status` on this machine (measured 2026-10-30):

| Instance | Account | Credential |
|---|---|---|
| `https://forgejo.athanor.local` | `forgejo_admin` | keyring, valid |

The `forgejo_admin` account carries the scopes (`read:repository` +
`read:issue` + `read:package` measured; `write:repository` proven 2026-10-29,
PR #200). Selection per command: `--host` (instance URL), `--user` (account),
`-R OWNER/REPO` (or `--repo`), `--remote` (git remote), or env
(`GITEA_CLI_HOST`/`GITEA_INSTANCE_URL`, `GITEA_CLI_USER`, `GITEA_CLI_REPO`).
`GITEA_TOKEN` with `GITEA_CLI_HOST` replaces the stored credential env-only —
no persisted login needed (resolves `gitea/tea#1149`).

Because bare commands resolve instance/repo from the environment and remotes,
always scope explicitly in scripts (`--host`, `-R`). An agent goes through
`mise run gt:agent -- <gt args>`, which runs `scripts/gt-forgejo.sh` and injects
`--host/--user/-R` for it; the bare wrapper is the human-shell path (§5).

Account names only — never print token values.

**An agent never reads that keyring.** Every keyring-backed `gt` invocation
resolves the token again, which is one KeePassXC prompt per command. The agent
path is `mise run gt:agent -- <gt args>`: `scripts/gt-harness.sh` reads
`secret/data/host/agent/gt` property `forgejo_admin_token` from OpenBao and
hands it to the child process as `GITEA_TOKEN`, with `GITEA_CLI_HOST` and
`GITEA_CLI_USER` pinned so the credential and the account cannot disagree.
Env-only, exactly one credential in play, and a missing record refuses rather
than falling back to the keyring. The keyring stays with the human login.
Normative rule and boundaries: `docs/conventions/host-credential-standard.md`.

## 3. `forgejo` remote is canonical

`git remote -v` shows `forgejo` (canonical) plus `github`, `github-backup`,
and `origin` (Codeberg) as mirrors. Push branches to `forgejo`; resolve
ambiguous `gt` context with `--remote forgejo`; never open feature PRs against
mirrors. Branch moves follow `docs/conventions/update-strategy.md`: rebase on
private branches, merge-only on shared/`main`, with `git rev-parse @{u}` as
pre-check evidence before any rebase/merge/force-push.

## 4. Token redaction

Print account names only (today: `forgejo_admin`). Never print token values,
never run `gt auth token`, never paste tokens into PR bodies, logs, or skill
output (precedent: `docs/rotation-debt-2026-10-10.md` — a past `grep` leaked
`tea` tokens).

## 5. Access via `:443` (front door live)

`https://forgejo.athanor.local` (`:443`) is live **200**. Two layers, one
credential plane and one context plane:

| Path | How | Survives gateway incidents? |
|---|---|---|
| **`mise run gt:agent -- <args>`** (the agent path) | `scripts/gt-harness.sh`: materializes `GITEA_TOKEN` from OpenBao, pins instance + account, then runs `scripts/gt-forgejo.sh`. No keyring read, no pop-up. | **Yes** — same front door, direct. |
| **`scripts/gt-forgejo.sh`** (human shell; context only) | Injects `--host/--user` (global) plus `-R <slug>` only where the resolved leaf declares `-R/--repo`, then `exec`s `gt`. No tunnel. `auth` paths get no injection; org-scoped (`--owner/--org`) and repo-less `api` endpoints skip `-R`. The credential, when no `GITEA_TOKEN` is exported, comes from the keyring. | **Yes** — direct over the front door, no bypass lane involved. |

**Agent path first: `mise run gt:agent -- <gt args>`.** `scripts/gt-harness.sh`
materializes `GITEA_TOKEN` from OpenBao and then runs `scripts/gt-forgejo.sh`,
so an agent never names the wrapper: passing it as gt args
(`mise run gt:agent -- scripts/gt-forgejo.sh pr create ...`) nests the wrapper
inside the materializer, which injects nothing and leaves `pr create` with no
repo resolved. Always pass explicit `-R <owner>/<repo>` too — without it an
SSH-remote checkout reports `read:organization` on `pr create`/`pr edit`, and
the remedy is the explicit `-R`, never more scopes.

**Human shell keeps the bare wrapper.** `~/.local/bin/gt-forgejo` is a PATH shim
for the same script, and it takes the same arguments as `gt`:

```sh
mise run gt:agent -- issue list --limit 1        # agent shape (canonical)
scripts/gt-forgejo.sh issue list --limit 1       # human shell, token from the keyring
scripts/gt-forgejo.sh pr create -R forgejo_admin/athanor --title "fix: ..." --body-file body.md --base main --head fix/foo
```

Your own `--host/--user/-R/--remote` (or the `GITEA_*` env vars) win over the
injected ones, so the wrapper is safe to use for a one-off against another
instance.

Two footguns worth knowing up front. First, `-R/--repo` is an **inherited**
flag: only subcommands that list it in their help accept it (`gt auth status`
does not), so the wrapper probes the leaf help and injects `-R` only where it
resolves. Second, `gt run`/`gt workflow` are only half-usable against this
Forgejo (S3, `gitea/cli#53`, re-probed 2026-11-13 on gt 1.2.0): `gt run list`
lists and exits 0, warning on stderr that workflow listing is unsupported,
while `gt run view`/`gt run logs`/`gt workflow list` still fail. `gt pr
checks <n>` covers head-commit checks, the `gt api` routes
(`repos/<o>/<r>/actions/runs`, `.../runs/<id>/jobs`) cover run/job JSON, and
`fj-ex` (`mise run ci:logs`, `mise run ci:rerun-failed`) covers job
logs/reruns.

## Operational runbook (T6)

Re-run this sequence after any `gt` bump, account change, or when an agent
reports `gt` misbehaving.

### Re-verify the install

```sh
gt --version                            # expect 1.2.0 (pinned, §Re-pin)
mise which gt                           # must resolve inside this repo
mise install --locked                  # green: lockfile + checksums enforced
gt auth status                          # forgejo_admin on forgejo.athanor.local, keyring
gt auth status --verify                 # each credential valid, names only
scripts/gt-forgejo.sh doctor            # :443 health + auth + gt doctor, read-only
mise run gt:doctor                      # credential plane (OpenBao record names) + the above
```

### Re-verify command coverage

Every `gt` command cited in the skills must keep resolving:

```sh
gt issue create --help && gt pr create --help && gt pr edit --help   && gt pr merge --help && gt label create --help   && gt milestone create --help && gt release create --help   && gt pr checks --help && gt api --help && gt package list --help
```

Live `list` rows additionally need a valid credential (see troubleshooting).

### Re-pin `gt`

Pinned in `mise.toml` as `"forgejo:gitea/cli" = { version = "1.2.0",
api_url = "https://gitea.com/api/v1", rename_exe = "gt" }` (forgejo backend;
raw single-file asset renamed to the `gt` shim; checksums land in
`mise.lock` per platform and `mise install --locked` enforces them). To bump:

1. Set the new version in `mise.toml` (plain `1.2.0` style — the forgejo
   backend resolves the upstream `v`-prefixed tag on its own).
2. Run `mise lock` (refreshes `mise.lock`; `mise install` also does it), then
   `mise install --locked` to confirm green.
3. Re-run this runbook's verification above and record the new version in
   `odd/tasks/gt-migration.md`.

Contract note for 1.x: `GITEA_TOKEN` now requires `GITEA_CLI_HOST` (or
`GITEA_INSTANCE_URL`) and fail-fasts otherwise (`Error: GITEA_TOKEN requires
GITEA_CLI_HOST or GITEA_INSTANCE_URL naming its instance`, exit 2). The
harness exports both, so the agent paths are covered; a bare `gt` with the
token alone is not.

### Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `gt auth status` empty or exit 4 | No account stored — human runs `gt auth login --host <url> --with-token` (refresh needs `--yes`); env-only alternative is `GITEA_TOKEN` + `GITEA_CLI_HOST` |
| `gt-harness: cannot read the Forgejo credential from OpenBao` | The host record is missing, `BAO_TOKEN` expired, or the vault is unreachable at `BAO_ADDR` (first move: `BAO_ADDR=https://bao.athanor.local`; the manual port-forward is break-glass only). `mise run gt:doctor` names which; seed `secret/data/host/agent/gt` property `forgejo_admin_token` (`docs/conventions/host-credential-standard.md` §6). Never "fix" it by exporting a keyring token |
| `gt-harness: an env token (GITEA_TOKEN) is already set` | Exactly one credential in play: unset it, or ask for it explicitly with `--credential env` |
| `auth status --verify` fails for a repo-scoped token | Same class as the old `tea logins status` false negative: diagnose with `scripts/gt-forgejo.sh doctor`, never by reading the token |
| Mutating call fails mid-flight: missing scope | Missing scope discovered too late. Gate first: `mise run gt:check-scopes -- --user <name> --require <scope> [...]` (minute 1, with remedy). Normative lifecycle: `docs/conventions/forgejo-token-lifecycle.md` |
| `gt run list` warns `workflow listing is unsupported` | Normal on gt 1.2.0 + this Forgejo — the run table still prints (exit 0, stderr). Parse stdout only, or use `gt api 'repos/<o>/<r>/actions/runs'` |
| `gt run view` / `gt run logs` / `gt workflow list` fail | Upstream gap S3 (`gitea/cli#53`): `invalid JSON response` / `workflow listing is unsupported`. Use `gt pr checks` + `gt api '<run>/jobs'` + `fj-ex` (`mise run ci:logs`) |
| `gt package list`: needs scope error | `read:package` missing — fail-fast explicit (S5). Gate with `gt:check-scopes` |
| `gt-forgejo: ... needs a repo slug` | No `forgejo` remote in `$PWD` and `GT_FORGEJO_REPO` unset — fix one, or pass `-R` |
| `pr create`/`pr edit` fails with `read:organization` | The repo was never resolved (typically an SSH-remote checkout with no `-R`), not a missing scope. Add explicit `-R <owner>/<repo>`; never grant more scopes |
| `mise` fails on `read_file` age-key template | Sandbox `XDG_CONFIG_HOME` not set — export per the old §1 pattern (pre-existing quirk) |

## References

- `.agents/skills/gt-core/SKILL.md` — `gt-core`: host/user/repo/api command reference.
- `.agents/skills/gt-pr-workflow/SKILL.md` — `gt-pr-workflow`: template PR lifecycle.
- `scripts/gt-forgejo.sh` — `--host/--user/-R` injection wrapper (§5); `~/.local/bin/gt-forgejo` is a PATH shim for it.
- `scripts/gt-harness.sh` — credential plane: OpenBao → `GITEA_TOKEN`, then `scripts/gt-forgejo.sh` (`mise run gt:agent`, `mise run gt:doctor`).
- `docs/conventions/host-credential-standard.md` — the one-pop-up rule and the per-CLI routes (normative).
- `scripts/gt-forgejo.sh doctor` — read-only health + auth diagnostics.
- `docs/conventions/forgejo-pr-body.md` — `--body-file` enforcement.
- `docs/conventions/branch-worktree-naming.md` — `<type>/<slug>` vocabulary, closure via `gt` PR.
- `docs/conventions/update-strategy.md` — rebase-private / merge-shared rule.
