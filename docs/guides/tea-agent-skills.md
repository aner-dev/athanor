# Tea Agent Standard (XDG, Login, Remote, Redaction)

Normative core for agents driving `tea` 0.16.0 in this repo. Command reference
lives in the skills (`.opencode/skills/tea-core`, `.opencode/skills/tea-pr-workflow`);
this file owns the rules every agent session must follow. Operational runbook
(re-verification, re-pin, troubleshooting) lands here in T6.

## 1. XDG_CONFIG_HOME is mandatory

`tea` reads its config from `$XDG_CONFIG_HOME/tea`. In sandboxes where
`XDG_CONFIG_HOME` is unset or points elsewhere, `tea` may still see logins
depending on the value:

- `export XDG_CONFIG_HOME=/home/aner/.config` — correct path, shows all logins
- `env -u XDG_CONFIG_HOME tea logins list` — also shows all logins (the "unset"
  myth: only a *different* value hides them, not absence)
- `XDG_CONFIG_HOME=/some/other/path tea logins list` — may hide logins whose
  config was created under the default path, because tea looks for config at the
  configured path only

The key invariant: tea always reads from `$XDG_CONFIG_HOME/tea/config.yml`. If
the env var points to a different (valid) directory that also has a
`config.yml`, the logins stored there will be visible. Only a *distinct* path
from where the login was created will those logins be hidden.

Every invocation should use the prefix (or an exported variable) to ensure
predictable behavior, but unsetting it does **not** guarantee zero logins — it
depends on the sandbox setup.

## 2. Login selection

`tea logins list` on this machine (measured 2026-10-23):

| Login | URL | User | Default |
|---|---|---|---|
| `codeberg` | `https://codeberg.org` | `aner` | `false` |
| `local` | `http://localhost:3000` | `forgejo_admin` | `false` |

The `athanor` login (if present) still points at the deleted `:9443` bypass
lane — repoint it to `https://forgejo.athanor.local` (human step:
`tea logins edit` takes no field flags) and keep its `ssh_host`.
**No login is default.** A login pointing at `https://forgejo.athanor.local`
works since the F4 revert (`:443` live `200`); §5 covers the supported
access path.

**Important**: The claim "no crear nunca un login contra `:9443`" is **superseded** by the design probe-first (S6): the original reason —that the lane dies con el revert— now passes to S12, where the login `athanor` reapunta a `https://forgejo.athanor.local` conservando `ssh_host`. The `:9443` lane is a temporary bypass; the persistent path is through `ssh_host` without a port.

Because nothing is default, a bare command does not reach Forgejo — it silently falls back to the mirror:

```
NOTE: no login matched this repository, falling back to login 'codeberg' in non-interactive mode.
```

Always pass `--login` explicitly, or let `scripts/tea-forgejo.sh` inject `--login local --repo <slug>` for you where the target subcommand declares them. When using the `athanor` login directly (`--login athanor`), `tea` bare commands will match the repo's SSH remote because `ssh_host` is `forgejo.athanor.local` (without :9443).

The `logins status` command may report `✗ Login failed: token does not have at least one of required scope(s): [read:user]` for the `local` login. This is a **falso negativo por diseño**: Forgejo prohíbe `read:user` en tokens restringidos a repositorios, pero el token funciona para endpoints de repo normales. No es un diagnóstico de auth.

Login names only — never print token values.

## 3. `forgejo` remote is canonical

`git remote -v` shows `forgejo` (canonical) plus `github`, `github-backup`,
and `origin` (Codeberg) as mirrors. Push branches to `forgejo`; resolve
ambiguous `tea` context with `--remote forgejo`; never open feature PRs against
mirrors. Branch moves follow `docs/conventions/update-strategy.md`: rebase on
private branches, merge-only on shared/`main`, with `git rev-parse @{u}` as
pre-check evidence before any rebase/merge/force-push.

## 4. Token redaction

Print login names only (today: `codeberg`, `local`). Never print token values,
never `grep` inside `$XDG_CONFIG_HOME/tea`, never paste tokens into PR bodies,
logs, or skill output (precedent: `docs/rotation-debt-2026-10-10.md` — a past
`grep` leaked `tea` tokens).

## 5. Access while the `:443` front door is down

`https://forgejo.athanor.local` (`:443`) returns **403 from the Gateway's
Envoy** because cilium-envoy denies the upstream hop (upstream
`cilium/cilium#49297`). Nothing routes to the cluster through it, which is
exactly why no `tea` login points there. Two ways in, with very different
lifetimes:

| Path | How | Survives the revert? |
|---|---|---|
| **`scripts/tea-forgejo.sh`** (preferred) | Ensures a port-forward to the in-cluster ClusterIP (`svc/forgejo-forgejo-http 3000:3000`), health-gates on `http://localhost:3000/api/healthz`, injects `--login local`/`--repo <slug>` only where the resolved leaf subcommand declares them, then `exec`s `tea`. | **Yes** — the ClusterIP and the `local` login are not part of the temporary workaround. |
| A login against the `:9443` bypass lane (REVERTED 2026-10-27, F4/`6f826488` — lane deleted) | ~~`tea logins add --name <n> --url https://forgejo.athanor.local:9443 --token <...>`~~ — do not use; point logins at `https://forgejo.athanor.local` (`:443`, live `200`) instead | **N/A** — the `:9443` lane no longer exists; any script still using such a login is broken since the revert. |

Use the wrapper. `~/.local/bin/tea-forgejo` is a PATH shim for the same script,
and it takes the same arguments as `tea`:

```sh
scripts/tea-forgejo.sh pulls list --limit 1 -o simple
scripts/tea-forgejo.sh pulls create --title "fix: ..."   --description-file body.md --base main --head fix/foo
```

Your own `--login`/`--repo` win over the injected ones, so the wrapper is safe
to use for a one-off against another instance.

Three footguns worth knowing up front. The port-forward is tracked with a
**pidfile**, never `pkill -f 'kubectl port-forward'` (that pattern also matches
the invoking shell's own command line and kills it). And `tea` declares
`--login`/`--repo` **per leaf subcommand**, with Go's flag parser stopping at the
first positional: those flags therefore only work *after* the leaf that declares
them, which is why the wrapper injects each flag only where that leaf declares
it and injects nothing at all for `runners`, `keys`, `whoami`, or `logins`.
Those fall back to tea's *default* login — and since nothing is default here they
target the `codeberg` mirror and fail, so the wrapper warns on stderr instead of
leaving you to guess. Full write-up:
`docs/til/2026-10-18-tea-forgejo-clusterip-access.md`.

## Operational runbook (T6)

Re-run this sequence after any `tea` bump, login change, or when an agent
reports `tea` misbehaving. All commands assume
`export XDG_CONFIG_HOME=/home/aner/.config` (§1).

### Re-verify the install

```sh
tea --version                          # expect 0.16.0 (pinned, §Re-pin)
mise which tea                         # must resolve inside this repo
mise install --locked                  # green: lockfile + checksums enforced
tea logins list                        # codeberg + local, no athanor, no default
tea logins status                      # each login: valid or failed, names only
```

### Re-verify command coverage

Every `tea` command cited in the skills must keep resolving. Spot-check the
plural `-h` form (nested `--help` does not resolve — known `tea` quirk):

```sh
tea issues create -h && tea pulls create -h && tea pulls edit -h   && tea pulls merge -h && tea labels create -h   && tea milestones create -h && tea releases create -h   && tea actions runs logs -h && tea api -h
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
| 403 from `https://forgejo.athanor.local` (`:443`) | The Gateway/Envoy bug (`cilium/cilium#49297`) — not an auth problem. Use `scripts/tea-forgejo.sh` (§5); do **not** mint a login for that URL |
| `logins status` fails: "token does not have at least one of required scope(s): [read:user]" | The `local` token lacks `read:user`. It is **not** dead — `scripts/tea-forgejo.sh pulls list` still returns rows. Only endpoints requiring `read:user` are unavailable |
| Mutating call fails mid-flight: "token does not have at least one of required scope(s): [write:issue]" (PRs #133/#134) | Missing scope discovered too late. Gate first: `mise run tea:check-scopes -- --login <name> --require <scope> [...]` (minute 1, with remedy). Normative lifecycle: `docs/conventions/forgejo-token-lifecycle.md` |
| Bare command prints `falling back to login 'codeberg'` | Expected — no login is default (§2). Pass `--login`, or use the wrapper (§5) |
| `--login athanor` fails, or `athanor` is missing from `logins list` | Expected — that login does not exist (§2). Reach Forgejo with `--login local` via the wrapper |
| `Error: No help topic` | Singular or `--help` form — use `tea <plural> <subcommand> -h` |
| `tea-forgejo: port-forward ... never came up` | The wrapper could not bind the port or reach the pod. Read its log (`/tmp/tea-forgejo-forward-3000.log`) and the pidfile before retrying |
| `mise` fails on `read_file` age-key template | Sandbox `XDG_CONFIG_HOME` not set — re-export per §1 (pre-existing quirk) |
| `mise registry tea` finds nothing | No short-name exists — the pin must use the full `aqua:gitea.com/gitea/tea` backend path |
| Live `list` 403s but flags check out | Token lacks repo scope; flags stay valid, rows stay unverified until access is granted |



## Runbook de revert (T6)

### Cuando el lane `:9443` se revierte

Cuando el lane TLS-passthrough `:9443` se revierte (S12), el login `athanor` se reapunta automáticamente a `https://forgejo.athanor.local` conservando su `ssh_host` (sin puerto). El wrapper `scripts/tea-forgejo.sh` sigue funcionando sin necesidad de login (tier 2 fallback).

**Comandos en el runbook** (en `docs/guides/tea-agent-skills.md`):

1. Verificar que el login `athanor` existe y tiene `ssh_host: forgejo.athanor.local`:
   ```sh
   tea logins list
   # Debe mostrar: athanor con SSH HOST = forgejo.athanor.local
   ```

2. Probar que `tea` bare commands funcionan con el login `athanor`:
   ```sh
   tea pulls list --limit 1
   # Debe devolver filas reales, no la nota de fallback a codeberg
   ```

3. Si es necesario, editar la URL del login (solo `--name` y `--url`, no `--ssh-host` por CLI):
   ```sh
   tea logins edit  # interactivo, solo cambia la clave `url`
   # O edición puntual por el humano en el archivo config.yml
   ```

### Limitación de `tea logins edit`

`tea logins edit` **no tiene flags** para modificar campos individuales (solo `--output` está disponible). El reapunteo de `ssh_host` debe hacerse:
- De forma interactiva mediante `tea logins edit` y navegando los campos, o
- Editando la clave `ssh_host` directamente en `$XDG_CONFIG_HOME/tea/config.yml` con un editor de texto

**Nota**: El comando `tea logins edit` no acepta flags como `--ssh-host` o `--url`; es interactivo por diseño.

### Registro en el diff

El reapunteo se registra en el `## Log` de `odd/tasks/tea-login-harness-9443.md` con la entrada:
- "Login athanor reapunteado de :9443 a puerto-less ssh_host tras revert del lane cilium".
- Verificación: `tea logins list` + `tea pulls list --limit 1` exit 0.

## References

- `.opencode/skills/tea-core/SKILL.md` — login/XDG/remote/api command reference.
- `.opencode/skills/tea-pr-workflow/SKILL.md` — template PR lifecycle.
- `scripts/tea-forgejo.sh` — ClusterIP access wrapper (§5); `~/.local/bin/tea-forgejo` is a PATH shim for it.
- `docs/til/2026-10-18-tea-forgejo-clusterip-access.md` — why the wrapper exists and its three gotchas.
- `docs/conventions/forgejo-pr-body.md` — `--description-file` enforcement.
- `docs/conventions/branch-worktree-naming.md` — `<type>/<slug>` vocabulary, closure via `tea` PR.
- `docs/conventions/update-strategy.md` — rebase-private / merge-shared rule.
