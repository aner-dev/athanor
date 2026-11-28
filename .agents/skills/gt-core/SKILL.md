---
name: gt-core
description: "Trigger: gt, gitea-cli, forgejo CLI, gitea CLI, GITEA_TOKEN, gt-forgejo, keyring login, auth status. Log in, select the target instance, and run read-only gt commands with the correct global flags and output formats."
license: Apache-2.0
metadata:
  author: aner
  version: "0.2.2"
  status: experimental
  tags: "gt,gitea-cli,forgejo,gitea,cli,auth,host,user,repo"
  adr: ""                           # optional: governing ADR number
---

# Gt Core

`gt` 1.2.0 (`gitea/cli`, the official successor to `tea`) is the CLI for
Forgejo/Gitea (pinned in `mise.toml`; re-probed 2026-11-13 on
17.0.1+gitea-1.22.0). This skill covers login, instance selection, repo scoping,
global flags, and the `api` escape hatch. PR work lives in
`gt-pr-workflow`.

## Activation Contract

Apply when logging in, picking a Forgejo instance, listing issues/pulls/labels/
milestones/packages, or calling the API directly. Output feeds push/PR commands
and `gt-pr-workflow`. Never mutate state here beyond `auth login` (no
create/edit/close/merge). Never run `gt auth token` — it PRINTS the token.

## Hard Rules

- **Instance selection is explicit: `--host` + `--user`.** `gt` keeps one
  account per instance in `hosts.yml` with the token in the system keyring
  (or a private file). Global flags work before or after the command name:
  `--host URL`, `--user name`, `-R OWNER/REPO` (or `--repo`), `--remote`,
  `--no-input`, `--json/--jq`. Instance resolution order: repo URL, `--host`,
  `GITEA_CLI_HOST`/`GITEA_INSTANCE_URL`, `default_host`, the only instance
  with an account. Always pass `--host` explicitly in scripts, or reach
  Forgejo through `mise run gt:agent -- <gt args>`, which
  runs `scripts/gt-forgejo.sh` (Execution Steps §10) and injects
  `--host/--user/-R` for you.
- **The Forgejo account is `forgejo_admin` on `https://forgejo.athanor.local`.**
  An agent confirms it with `mise run gt:doctor` — instance, account and
  credential source, names only, no keyring read. The stored login is
  `forgejo_admin ... keyring` (verified 2026-10-30); `gt auth status` is the
  human command that shows it, at the pop-up cost named in the rule above.
  Repo scoping: `-R OWNER/REPO`, `GITEA_CLI_REPO`, `git config gt.repository`,
  or a git remote (`--remote forgejo` for feature work; `forgejo` is canonical,
  `github`/`github-backup`/`origin` are mirrors).
- **Env-only auth works (no persisted login needed).** `GITEA_TOKEN` together
  with `GITEA_CLI_HOST` (or `GITEA_INSTANCE_URL`) replaces the stored
  credential for that instance — resolves the original `gitea/tea#1149`
  request. The token must belong to the account `--user`/`GITEA_CLI_USER`
  names. Since 1.x the pairing is mandatory and fail-fast: a token with no
  host exits 2 with `GITEA_TOKEN requires GITEA_CLI_HOST or
  GITEA_INSTANCE_URL naming its instance` (re-probed 2026-11-13 on gt 1.2.0),
  so any script that sets the token alone breaks on the bump.
  Transport only: never persist it, never print it.
- **An agent's credential comes from OpenBao, never from the keyring.** A
  keyring-backed `gt` reads the token on every invocation, so it asks
  KeePassXC for access once per command — the pop-up that
  `docs/conventions/host-credential-standard.md` exists to remove. The agent
  path is `mise run gt:agent -- <gt args>` (`scripts/gt-harness.sh`): it reads
  `secret/data/host/agent/gt` property `forgejo_admin_token` from OpenBao and
  hands it to the child process as `GITEA_TOKEN`, with `GITEA_CLI_HOST` and
  `GITEA_CLI_USER` pinned. Env-only, exactly one credential in play, no
  keyring fallback: a missing record refuses instead of degrading. The
  keyring slot stays with the human login.
- **Scope selection: the default token creates, the seed token administrates.**
  Own-account `repo create` needs `write:repository` (Forgejo v17
  `POST /user/repos`), which the default `forgejo_admin_token` carries —
  `write:admin` is only for `/admin/*` routes (creating under another user or
  org) and is selected per-command with
  `GT_AGENT_TOKEN_PROPERTY=forgejo_agent_seed_token` (measured 2026-11-28:
  asking for the seed property by default caused two wasted unlock rounds).
  The sibling `gh` agent token is issue-filer scoped and cannot
  `createRepository` at all — GitHub repo creation stays human.
- **Never print a credential, and never ask gt to print one.**
  `gt auth token` prints the access token — never call it, never wrap it.
  `gt auth status [--verify]` shows accounts and validity (names only), but it
  resolves every stored credential to do so, which means one keyring read per
  account: it is a human command. An agent diagnoses with
  `mise run gt:doctor` instead. With `--json`, `auth status` exits 0 either way
  (read `credential_available`, `verified`, `error`). Every example in this repo uses placeholders (`<token>`,
  `<run-id>`, `<owner>/<name>`) — never a real token. Verify by **effect**
  (health endpoint, HTTP status, the consumer's log), never by reading a
  credential.
- **Live API objects are covered by that rule too, not just files.** A
  Kubernetes `Secret` is not exempt for living in the API instead of on disk:
  `-o jsonpath='{.data}'` and `-o custom-columns='KEYS:.data'` **dereference the
  map and print the values**. Key *names* only, via
  `-o go-template='{{range $k,$v := .data}}{{$k}}{{"\n"}}{{end}}'`.
- **Actions runs/workflows are a PARTIAL upstream gap (S3, `gitea/cli#53`):
  `run list` was fixed, `run view`/`run logs` were not.** gt 1.2.0 no longer
  aborts run listing when the server lacks `GET /actions/workflows`: `gt run
  list` prints the run table on stdout and the warning `! workflow listing is
  unsupported: the server does not provide
  GET /repos/{owner}/{repo}/actions/workflows` on **stderr**, exit 0
  (re-probed 2026-11-13 on 17.0.1+gitea-1.22.0 with gt 1.2.0). Still broken,
  and broken **differently** on that probe: `gt run view <id>` and `gt run
  logs <id>` exit 1 with `Gitea returned an invalid JSON response`, and `gt
  workflow list` exits 1 with the explicit `workflow listing is unsupported`
  message. On gt 0.2.0 all four failed as `repository <owner>/<name> not
  found`, because that client mapped the `.../actions/workflows` 404 onto a
  repo error (the misleading fingerprint the TIL
  `docs/til/2026-11-13-gt-run-list-404-is-not-the-repo.md` records).
  Read-only run/job JSON still goes through the `gt api` fallback:
  `gt api 'repos/{owner}/{repo}/actions/runs'`,
  `gt api 'repos/{owner}/{repo}/actions/runs/{id}'`,
  `gt api 'repos/{owner}/{repo}/actions/runs/{id}/jobs'`
  (array of jobs), `gt api 'repos/{owner}/{repo}/actions/tasks'`,
  `gt api 'user/actions/runners'` (verified on gt 1.2.0).
  `gt pr checks <n>` DOES list the head-commit checks (the hole `tea` left).
  For job logs and reruns use `fj-ex` (`mise run ci:logs`,
  `mise run ci:rerun-failed`), retained for exactly this.
- **PAT revoke is CLI-only via `gt api`, and DELETE needs basic auth.**
  `gt` has no PAT-management subcommand (re-probed 2026-11-13 on gt 1.2.0 +
  Forgejo 17: the only `token` leaves are `gt auth token`, which PRINTS the
  account's access token, and `gt runner token`, which PRINTS a runner
  registration secret — both are forbidden, never run, never wrap): list with
  names/dates only —
  `scripts/gt-forgejo.sh api users/<user>/tokens --jq '.[] | {id, name}'`
  (IDs are safe; never print values). Delete by ID (name fallback) —
  `DELETE /users/{username}/tokens/{token}` (swagger: "identified by ID
  and if not available by name"). Token auth is rejected on DELETE
  (`auth method not allowed`, 2026-11-09) — retry with basic auth and the
  admin password from KeePassXC in the human shell (`unset` after), never
  a token. Verify by re-listing. Lifecycle:
  `docs/conventions/forgejo-token-lifecycle.md`.
- **Refresh of a stored login requires `--yes`.** Re-running
  `gt auth login --host <instance> --with-token` against an account gt already
  has replaces the credential only after confirmation (or `--yes`).
  Package listing needs `read:package` (fail-fast explicit, S5).
- **Use plural-friendly subcommand forms.** `gt issue list`, `gt pr list`,
  `gt label list`, `gt milestone list`, `gt release list`, `gt package list`
  (`ls` aliases exist; scripts use `list` for consistency).

## Decision Gates

| Need | Decision | Command |
|---|---|---|
| Which instance/account am I using? | Names only; never opens a pop-up | `mise run gt:doctor` (agent) / `gt auth status` (human — resolves each stored credential, one keyring read per account) |
| Need Forgejo from this machine | agent: `mise run gt:agent -- <gt args>` (wrapper runs inside it); human shell: `scripts/gt-forgejo.sh <same args as gt>` | See Execution Steps §10 |
| Env-only session (no persisted login) | `GITEA_TOKEN` + `GITEA_CLI_HOST` | `GITEA_TOKEN=... GITEA_CLI_HOST=https://forgejo.athanor.local gt issue list` |
| Need a Forgejo credential with no KeePassXC pop-up | OpenBao → `GITEA_TOKEN`, instance + account pinned | `mise run gt:agent -- issue list --limit 1` |
| Diagnose the credential plane | Names only; never opens a pop-up | `mise run gt:doctor` |
| Read-only list in scripts | `--limit` + `--json`/`--jq` (or TSV default) | `gt issue list --limit 5 --json number,title` |
| Wrong repo resolved from `$PWD` | Pin it: `-R owner/name` or `--remote forgejo` | `gt pr list -R <owner>/<name>` |
| Endpoint `gt` has no subcommand for | `gt api` with `{owner}`/`{repo}` placeholders | See Execution Steps §5 |
| Revoke a PAT, CLI-only (no UI) | List names/dates, DELETE by ID; basic auth required | `gt api users/<user>/tokens --jq '.[] | {id, name}'`, then basic-auth `DELETE users/<user>/tokens/<id>` |
| Auth broke (403/401) | Check account validity, not the token value | `mise run gt:doctor` (agent) / `gt auth status --verify` (human — resolves each stored credential) |
| Track needs scopes (labels, PR edits) | Fail fast in minute 1: gate the account before mutating | `mise run gt:check-scopes -- --user <name> --require <scope> [...]` (diagnoses + prints the exact remedy; never mints — see Execution Steps §11) |
| Cut/tag a release with files | Positional `<tag>` + repeatable `--asset`, notes via `--notes-file` | `gt release create v1.2.0 --notes-file notes.md dist/app.tar.gz` |
| CI broke on Forgejo | List head checks, then read the job log | `gt pr checks <n>` (works), `mise run ci:logs` (fj-ex; `gt run logs` fails `invalid JSON` — S3) |

## Execution Steps

1. **Verify auth — agent path: `mise run gt:doctor`.** It prints the pinned
   instance/account, the credential source (`GITEA_TOKEN` from OpenBao, or the
   keyring the human logged into) and the OpenBao record's property names; it
   reads no credential, so it opens no pop-up. `gt auth status [--verify]` is
   the human's deeper check and is deliberately NOT an agent step: it resolves
   every stored credential, i.e. one keyring read (KeePassXC pop-up) per
   account, on every invocation.
2. **List with paging and format.** Every list takes `--page`/`--limit`
   (1..1000, default 30) and `--json fields`/`--jq expr` (TSV default):
   `gt issue list --limit 5 --json number,title`,
   `gt pr list --limit 5`.
3. **Scope explicitly.** `--host <URL>` selects the instance;
   `--user <name>` the account; `-R <owner>/<repo>` pins the repository slug;
   `--remote <name>` discovers the repo from a git remote (use `forgejo`).
4. **Manage logins (human act).** `gt auth login`: interactive, or `--host
   <url> --with-token < token.txt`, `--oauth`,
   `--credential-store {keyring|file}`. Companion: `logout`, `switch`,
   `refresh`, `setup-git`, `status`, `token` — `token` PRINTS the secret
   (never run it, never wrap it) and `status` enumerates stored accounts by
   resolving each credential (never an agent step: `mise run gt:doctor`).
5. **Fall through to `gt api`.** Authenticated requests under `/api/v1`;
   `{owner}`/`{repo}`/`{branch}` expand from repo context. Method is GET, or
   POST when fields/`--input` supply a body; `-X` selects another. `-f/--raw-field`
   (string) vs `-F/--field` (typed JSON, `@file`/`@-`); `--paginate` follows
   next-page links; `--jq` filters. Quote endpoints containing `?`/`&`:
   `gt api 'repos/{owner}/{repo}/issues?state=open'`.
6. **Labels and milestones (read side).** `gt label list`, `gt milestone list`
   share `--host/--user/-R/--remote/--limit/--page/--json`. Create side:
   `gt label create <name>` (`--color/--description/--force/--org`),
   `gt milestone create` (`--title/--description/--deadline/--state/--force`).
   `--org` switches labels to organization scope (no `-R` needed).
7. **Cut releases.** `gt release create [<tag>] [<file>...]` — Gitea creates
   the tag at `--target` when missing (default: repo default branch); `--title`,
   `--notes/--notes-file` (file wins), `--draft/-p --prerelease`,
   `--asset <file>` (repeatable), `--verify-tag`. Read side:
   `gt release list` (JSON field is `tag`, not `tag_name`). Push commits/tags
   first — gt never pushes.
8. **Follow Actions runs.** `gt run list` works on gt 1.2.0 (S3,
   `gitea/cli#53`): the run table is stdout, exit 0, and the
   `workflow listing is unsupported` warning goes to **stderr** — script it
   only if that stderr noise is acceptable. `gt run view`/`run logs` and
   `gt workflow list` still fail. `gt pr checks
   [<n>|<url>|<branch>]` shows each check of the head commit (exit 8 pending,
   1 failed, like `gh`); `--watch` waits for completion.

8b. **Register an Actions runner without UI clicks.** gt 1.2.0 added a
`runner` group (`list`/`view`/`token`/`enable`/`disable`/`delete`), but it is
not usable on this instance yet (measured 2026-11-13 on gt 1.2.0 + Forgejo
17): repo-scoped `gt runner list -R <repo>` exits 1 with `Gitea returned an
invalid JSON response`, `--global` is rejected once the wrapper injects `-R`
(`--global cannot be combined with --repo`), and `gt runner token` PRINTS a
registration secret (same forbidden class as `gt auth token`). So every
runner op still goes through the `gt api` escape hatch. List both scopes
read-only
(names/ids only, safe to show): `api 'user/actions/runners'` and
`api 'admin/actions/runners'`. Scope default is Global (decided 2026-11-09,
see the runner naming convention); user scope only for a migration window.
Scope needs: user routes `write:user`, admin routes `write:admin` (a
UI-issued seed property via `GT_AGENT_TOKEN_PROPERTY`, never the keyring).

    Register with `-f` fields (never argv for secrets; never `--input @-`
    under `mise run` — stdin is not forwarded and it fails with
    `open @-: no such file or directory`; tempfile `--input <file>` only
    for raw `gt` outside mise):

    ```sh
    resp="$(mise run gt:agent -- api 'admin/actions/runners' -X POST -f name=athanor-runner-01)"
    uuid="$(printf '%s' "$resp" | jq -er .uuid)"; token="$(printf '%s' "$resp" | jq -er .token)"; unset resp
    ```

    Seed the pair by record class: `k8s/*` records converge from the
    contract (`FORGEJO_RUNNER_UUID`/`FORGEJO_RUNNER_TOKEN` in env +
    `bao:converge -- --rotate <path>.runner_uuid --rotate <path>.runner_token
    --rotate-external`) — `host-seed.sh` REFUSES `k8s/*` (ADR-111 D6);
    host-plane records use the `host-seed.sh` stdin mold. Then `force-sync`
    the ExternalSecret and restart the daemon.
    Verify by effect: the daemon logs `declared successfully` AND the new
    row reads `idle`. Delete dead rows by id only after uuid-verify
    (`-X DELETE -i --silent`, `204` = gone) — and never delete the last
    live row: replacement declares first, deletion second.
9. **Shape JSON with --jq.** Prefer `gt ... --json fields --jq ...` (jq
   built in, no install needed) over scraping human tables in scripts.
10. **Reach Forgejo from this machine.** The `:443` front door
    (`https://forgejo.athanor.local`) is live **200**, and `forgejo_admin` is
    the account. The supported path is `scripts/gt-forgejo.sh`: it injects
    `--host/--user` (global) and `-R <slug>` (where the resolved leaf
    declares `-R/--repo`), then `exec`s `gt`. No tunnel, no port-forward.
    Your own `--host/--user/-R/--remote` (or the `GITEA_*` env vars) win over
    the injected ones. Agent form first, human-shell wrapper after it:

    ```sh
    mise run gt:agent -- pr create -R forgejo_admin/athanor --title "<scope>: ..." --body-file body.md --base main --head <type>/<slug>
    mise run gt:agent -- issue list --limit 1   # credential from OpenBao
    scripts/gt-forgejo.sh issue list --limit 1  # human shell: context only, token from the keyring
    ```

    `mise run gt:agent -- <gt args>` is the canonical agent command and comes
    first: it materializes `GITEA_TOKEN` from OpenBao and then runs this same
    wrapper, so context and credential stay in one place each. `~/.local/bin/gt-forgejo`
    is a PATH shim for the bare wrapper (human shell).

    **Never pass the wrapper path as gt arguments** —
    `mise run gt:agent -- scripts/gt-forgejo.sh pr create ...` nests the wrapper
    inside the credential materializer, which injects nothing. **Always pass
    explicit `-R <owner>/<repo>`** (`-R forgejo_admin/athanor` here): on an
    SSH-remote checkout a missing `-R` surfaces as a misleading
    `read:organization` scope error, and the remedy is the explicit `-R`, never
    more scopes.

    Injection is conditional: `gt auth ...` (credential management) gets no
    injection; `package list --owner/--org` and `label ... --org` are
    org-scoped and skip `-R`; `gt api user`-style repo-less endpoints skip
    `-R` while `repos/{owner}/{repo}/...` endpoints get it. Without a `forgejo`
    git remote and no `GT_FORGEJO_REPO`, repo commands fail fast (exit 2)
    instead of hitting the wrong instance.

11. **Gate scopes before any mutating track.** Run `mise run
    gt:check-scopes -- --user <name> --require <scope> [...]` at session
    start when the track writes anything (labels, comments, PR edits). Exit 0
    means the recorded scopes cover the need; exit 1 prints the missing scopes
    plus the exact human-run remedy. Source of truth:
    `scripts/gt-check-scopes.manifest` (granted = listed, missing = fail
    closed; `read:package` required for registry listing). Full lifecycle
    (mint-use-DELETE, the two mint paths, the pre-approved scope matrix, the
    server-side sunset clause):
    `docs/conventions/forgejo-token-lifecycle.md`.

## Output Contract

Return: the effective host and account name; the scoped repo slug or remote;
the exact command run (tokens redacted); list output in the requested format.

## References

- `gt <command> <subcommand> --help` (canonical flag source, gt 1.2.0);
  `gt help environment` (globals + env vars), `gt help exit-codes`.
- `scripts/gt-forgejo.sh` — `--host/--user/-R` injection wrapper; the supported
  way to reach Forgejo from this machine.
- `scripts/gt-harness.sh` — credential plane: OpenBao → `GITEA_TOKEN`, then
  `scripts/gt-forgejo.sh`; `status` / `doctor` / `run` (`mise run gt:agent`,
  `mise run gt:doctor`).
- `docs/conventions/host-credential-standard.md` — the one-pop-up rule, the
  per-CLI routes, the forbidden list (normative; this skill never restates it).
- `scripts/gt-forgejo.sh doctor` — read-only health + credential-source
  diagnostics (health, `GITEA_TOKEN`/`BAO_TOKEN` presence, `gt doctor`); it
  never runs `gt auth status`, so no keyring read and no pop-up.
- `docs/conventions/forgejo-pr-body.md` — PR body enforcement (consumer).
- `docs/conventions/branch-worktree-naming.md` — branch vocabulary (consumer).
