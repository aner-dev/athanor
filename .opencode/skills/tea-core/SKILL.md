---
name: tea-core
description: "Trigger: tea, forgejo CLI, gitea CLI, login, XDG_CONFIG_HOME, codeberg, tea-forgejo, ClusterIP port-forward, tea api. Log in, select the target instance, and run read-only tea commands with the correct global flags and output formats."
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
- **There is no default login — always pass `--login`.**
  `tea logins list` shows four logins, all `DEFAULT false`:

  | Login | URL | User | Purpose |
  |---|---|---|---|
  | `codeberg` | `https://codeberg.org` | `aner` | portfolio mirror |
  | `local` | `https://localhost:3000` | `forgejo_admin` | Forgejo via wrapper (port-forward); rotated 2026-10-24, scopes `read:user,read:repository,read:issue,write:issue` |
  | `athanor` | `https://forgejo.athanor.local:9443` | `forgejo_admin` | Forgejo direct over the `:9443` bypass lane (dies with the lane revert) |
  | `gitea-upstream` | `https://gitea.com` | `aner` | upstream `tea` issues only (`read:repository,write:issue`); almost never used |

  Because nothing is default, a bare command falls back to the *mirror*:
  `NOTE: no login matched this repository, falling back to login 'codeberg' in
  non-interactive mode.` Always pass `--login local` (Forgejo) or `--login
  codeberg` explicitly, and reach Forgejo through `scripts/tea-forgejo.sh`
  (Execution Steps §10), which injects the right flags for you.
- **The `:443` front door answers 403 — do not mint a login for it.**
  `https://forgejo.athanor.local` is served by the Gateway's Envoy, which denies
  the upstream hop (upstream `cilium/cilium#49297`). That is why no login points
  at the cluster. Use the ClusterIP wrapper instead of inventing a login.
- **`forgejo` remote is canonical for push/PRs.** `git remote -v` shows
  `forgejo` (Forgejo, canonical), plus `github`, `github-backup`, and `origin`
  (Codeberg) — those three are mirrors, never feature-work destinations. Push
  branches to `forgejo`; resolve tea context with `--remote forgejo` when the
  checkout is ambiguous.
- **Use plural subcommand forms.** `tea issues`, `tea pulls`, `tea labels`,
  `tea milestones`. Prefer plural forms (`tea <plural> <subcommand> -h`,
  e.g. `tea pulls create -h`); singular aliases resolve help but scripts use
  the plural for consistency.
- **Never print a credential, and never dereference one.** `tea` keeps its
  access token in `$XDG_CONFIG_HOME/tea/config.yml`: never `cat`, `echo`, or
  `grep` that file, and never paste its contents into a PR body, an issue, a
  TIL, or a skill. Print login *names* only (today: `codeberg`, `local`). Every
  example in this repo uses placeholders (`<token>`, `<uuid>`, `<run-id>`,
  `<owner>/<name>`) — never a real token, runner UUID, `RUNNER_TOKEN`, or UID.
  Verify by **effect** (health endpoint, HTTP status, the consumer's log), never
  by reading the artifact.
- **Live API objects are covered by that rule too, not just files.** A
  Kubernetes `Secret` is not exempt for living in the API instead of on disk:
  `-o jsonpath='{.data}'` and `-o custom-columns='KEYS:.data'` **dereference the
  map and print the values**. Key *names* only, via
  `-o go-template='{{range $k,$v := .data}}{{$k}}{{"\n"}}{{end}}'`. On
  2026-10-18 a `custom-columns='KEYS:.data'` call wrote Forgejo's TLS private key
  into a session transcript, forcing a certificate reissue.

## Decision Gates

| Need | Decision | Command |
|---|---|---|
| Which instance am I talking to? | There is **no** default: bare commands fall back to `codeberg`. Always pass `--login` | `tea logins list` |
| Need Forgejo from this machine | `scripts/tea-forgejo.sh <same args as tea>` — ClusterIP port-forward + `--login local --repo` | See Execution Steps §10 |
| Bare command hit `codeberg` unexpectedly | Expected — no login matches the repo and none is default | `scripts/tea-forgejo.sh` |
| Read-only list in scripts | `--limit` + `-o simple` (or `csv`/`tsv`/`yaml`/`json`) | `tea issues list --limit 5 -o simple` |
| Wrong repo resolved from `$PWD` | Pin it: `--repo owner/name` or `--remote forgejo` | `tea pulls list --repo <owner>/<name>` |
| Endpoint `tea` has no subcommand for | `tea api` with `{owner}`/`{repo}` placeholders | See Execution Steps §5 |
| Auth broke (403/401) | Check login status, not the token value | `tea logins status` (names only) |
| Track needs scopes (labels, PR edits) | Fail fast in minute 1: gate the login before mutating | `mise run tea:check-scopes -- --login <name> --require <scope> [...]` (diagnoses + prints the exact remedy; never mints — see Execution Steps §11) |
| Cut/tag a release with files | `--tag` + repeatable `--asset`, notes via `--note-file` | `tea releases create v1.2.0 --note-file notes.md -a dist/app.tar.gz` |
| CI broke on Forgejo | Filter runs, then read the job log | `tea actions runs list --status failure --branch main`, `tea actions runs logs <id>` |

## Execution Steps

1. **Export and verify.** `export XDG_CONFIG_HOME=/home/aner/.config`, then
   `tea logins list` — expect exactly `codeberg` and `local`, both non-default,
   and **no `athanor`**. Anything else is a login you added yourself.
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
10. **Reach Forgejo from this machine.** The `:443` front door
    (`https://forgejo.athanor.local`) answers **403 from the Gateway's Envoy**
    (upstream `cilium/cilium#49297`), so nothing routes to the cluster through
    it. The supported path is `scripts/tea-forgejo.sh`: it ensures a
    port-forward to the in-cluster Forgejo ClusterIP, health-gates on
    `https://localhost:3000/api/healthz`, injects `--login local` and
    `--repo <slug>` **only where the resolved leaf subcommand declares them**,
    then `exec`s `tea`. Use it exactly like `tea`:

    ```sh
    scripts/tea-forgejo.sh pulls list --limit 1 -o simple
    ```

    `~/.local/bin/tea-forgejo` is a PATH shim for the same script. Because it
    rides the ClusterIP, it keeps working after the temporary `:9443` bypass
    lane is reverted — prefer it over minting a login against a listener that
    is scheduled to disappear. `--remote forgejo` never resolves without a
    matching login, so pass `--repo <owner>/<name>` explicitly.

    Injection is conditional, and that matters for a few commands. `tea`
    declares `--login`/`--repo` **per leaf subcommand**, so the wrapper resolves
    the subcommand path and injects each flag only where that leaf declares it.
    `tea runners list` is the counterexample that forced this: it declares
    neither flag, so injecting them failed with `flag provided but not defined:
    -login`. `runners`, `keys`, `whoami`, `logins`, and bare parents such as
    `tea actions secrets` therefore get **no** flags and fall back to tea's
    *default* login. Nothing is default on this machine, so they target the
    `codeberg` mirror and the command fails (`tea-forgejo runners list` exits
    non-zero); the wrapper warns on stderr rather than leaving you to guess.
    Reaching Forgejo with one of those means `tea logins default local` (a
    machine-global change) or calling `tea` directly with explicit flags.

    If you must hand-roll the forward, keep it pid-based:

    ```sh
    setsid kubectl port-forward -n forgejo svc/forgejo-forgejo-http 3000:3000 &
    echo $! >/tmp/tea-forgejo-pf.pid
    ```

    Never `pkill -f 'kubectl port-forward'`: the pattern also matches the
    invoking shell's own command line and kills it.
11. **Gate scopes before any mutating track.** Run `mise run
    tea:check-scopes -- --login <name> --require <scope> [...]` at session
    start when the track writes anything (labels, comments, PR edits). Exit 0
    means the recorded scopes cover the need; exit 1 prints the missing scopes
    plus the exact human-run remedy. Source of truth:
    `scripts/tea-check-scopes.manifest` (granted = listed, missing = fail
    closed; write scopes stay unlisted until proven by a real operation).
    Full lifecycle (mint-use-DELETE, the two mint paths, the pre-approved
    scope matrix, the server-side sunset clause):
    `docs/conventions/forgejo-token-lifecycle.md`.

## Output Contract

Return: the effective login name and instance URL; the scoped repo slug or
remote; the exact command run (tokens redacted); list output in the requested
`-o` format.

## References

- `tea --help`, `tea <plural> <subcommand> -h` (canonical flag source,
  tea 0.16.0; nested `--help` does not resolve, use `-h`).
- `scripts/tea-forgejo.sh` — ClusterIP access wrapper; the supported way to
  reach Forgejo from this machine while `:443` is broken.
- `docs/til/2026-10-18-tea-forgejo-clusterip-access.md` — why the wrapper
  exists and its three non-obvious gotchas.
- deevus/tea-skills — upstream tea skill, read once for command coverage.
- pkulik0/gitea-skill — upstream Gitea skill, read once for API patterns.
- `docs/conventions/forgejo-pr-body.md` — PR body enforcement (consumer).
- `docs/conventions/branch-worktree-naming.md` — branch vocabulary (consumer).
