# Git CLI tooling: `gh` vs `forge` (git-pkgs/forge)

Fecha: 2026-11-09. Pregunta: ¿hay alternativa CLI a `gh` con más funcionalidad que convenga al harness? ¿Incluir `forge` u otro CLI? ¿Abrir feature request en `gh`?

## Veredicto

Centrar todo en `gh` + `gh api` como escape hatch. NO sumar `forge`.

## Gaps reales de `gh` en este repo (no son de superficie)

- Notifications sin subcomando nativo → ya cubierto con `gh api notifications` + `scripts/gh-harness.sh notify-poll` (`docs/conventions/github-cli-standard.md:274`, `odd/tasks/gh-cli-harness.md:89`).
- Fine-grained PAT → 403 en `/notifications` → obliga C3 classic `notifications`-only. Es límite de la API, no del CLI. Ningún CLI lo arregla (`.agents/skills/gh-notifications/SKILL.md:26-29`).
- GitHub App (C2) no abre issues externos ni lee notifications → sostiene C1/C1a/C3 (`github-token-broker.md` §D).
- Dedupe `thread id + updated_at`, state-file, `expires-at` → código nuestro, ningún CLI lo da.
- Bordes `gh api`: `--jq` vs `--template` excluyentes, `--paginate --slurp` + `--jq` no soportado (cli/cli#10261, cli/cli#10459). Molesto, no bloqueante.
- Keyring por proceso (KeePassXC por conexión D-Bus) → ya resuelto materializando desde OpenBao → `GH_TOKEN`.

## `git-pkgs/forge` (fuentes primarias, 2026-11-09)

- https://github.com/git-pkgs/forge — librería Go + CLI multi-forge (GitHub, GitLab, Gitea/Forgejo, Bitbucket, Gerrit...), MIT. Token: flags → env (`FORGE_TOKEN`, `GITHUB_TOKEN`/`GH_TOKEN`) → `~/.config/forge/config` INI en texto plano, o `token-cmd` vía `sh -c`.
- https://api.github.com/repos/git-pkgs/forge — creado 2026-02-06, último push 2026-11-08, 226 stars / 18 forks / 10 open issues. Joven (~9 meses).
- CLI: `api, auth, branch, browse, ci, collaborator, comment, deploy_key, file, issue, label, milestone, notification, pr, rate_limit, reaction, release, repo, review, search, secret, status, webhook`.
- Única ventaja real: `notification list --unread -o json` tipado. Misma API → mismo 403 fine-grained (`upstream:github/notifications.go:107-215`).
- Límites duros: `search` solo repos (`upstream:internal/cli/search.go`), sin Discussions/GraphQL (`forge api` REST plano), sin `--json/--jq/--template/--paginate` (solo `-o table|json|plain`), `issue create` sin `--body-file` (nuestro estándar usa `--body-file`).
- Trampa credencial: precedencia `GITHUB_TOKEN > GH_TOKEN` (`upstream:internal/resolve/resolve.go:531-539`), inversa a `gh`. Mezclar ambos = credencial fantasma. Sin keyring: o `token-cmd` o INI en claro.
- `hub`: README delega en `gh` (https://github.com/github/hub). `glab`: GitLab-only, no aplica.

## Matriz por dominio del repo

| Dominio | `gh` | `forge` | Gana |
|---|---|---|---|
| Issues externos (C1a) | create/list/comment/edit/close + `--body-file` + gating | mismo set sin `--body-file` | gh |
| Notifications → ntfy | `gh api notifications` (+ `-i` headers) | `notification list -o json` | empate (dedupe/state/headers nuestros igual) |
| Repo metadata | `gh repo view/edit --json` | `repo view -o json` | empate |
| Releases | `gh release` + assets + `--json` | `release` básico | gh |
| Search | issues/repos/code/prs + `--json/--jq` | solo repos | gh |
| Actions/CI | `gh run/workflow/cache` (no se usa, CI en Forgejo) | `ci list/log` | irrelevante |
| Discussions | `gh api graphql` | no existe | gh |
| Agent task | `gh agent-task` (preview) + `gh api` | no existe | gh |
| Credencial | OpenBao → `GH_TOKEN`, perfiles, `-i` | env / `token-cmd` / INI plano, precedencia invertida | gh |

## Feature request en `gh`

No abrir nada nuevo. Ya existe cli/cli#659 "Ability to read notifications" (2020-03-15, 127 👍, 30 comments), labels `enhancement` + `core` (no acepta PRs externos) + `extension-idea`. Postura: "es una extensión". Un issue nuevo se cierra como duplicado. Presión = 👍/comentario humano en #659, no issue de agente. Y aunque saliera, no tapa el gap real (403 API + dedupe consumidor).

## Qué NO hacer

- No instalar `forge` ni migrar `scripts/gh-harness.sh` / `gh:notify:*`.
- No `forge auth login` (token en claro) ni `token-cmd` por invocación.
- No exportar `GITHUB_TOKEN` (precedencia fantasma entre ambos CLIs).
- No extensiones de terceros para notifications (`daniel-leinweber/gh-notifications`, `chmouel/gh-news`): supply-chain no pineada.
- No abrir issue/PR en `cli/cli` por esto. Nunca `gh auth token`, nunca valores en logs.

## Incertidumbre

- Mapeo `notification list -o json` leído en código, no en salida real (read-only, sin ejecución de CLI).
- `hub` archivado asumido por README, sin verificar fecha. `glab` asumido GitLab-only.
- Sin medición de latencia/rate-limit de `forge`; irrelevante dado el veredicto.
