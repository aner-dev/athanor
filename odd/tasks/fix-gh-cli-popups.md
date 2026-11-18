# fix-gh-cli-popups: un solo pop-up OpenBao 6h, cero pop-ups `gh` por comando

Header: worktree `/home/aner/workspaces/homelab.fix-gh-cli`, rama `fix/gh-cli` desde `forgejo/main`.
Objetivo: los agentes dejan de pedir KeePassXC allow por cada `gh`; el único pop-up es `openbao root token`, una vez, con hijo 6h cacheado.

## Specs

- S1: "Ya hice como 3 o 4 works tweets para intentar mejorar refinar refinar y tratar de extender el secret management y open bowl cap CLI Workflow Hacer el allow en el pop up de equipas cada vez que un gh CLI command triggers es increíble cumbersome daña mucho el workflow el tiempo productividad etcétera"
- S2: "pensé que ya se había fixiado pero parece que no ya que los tokens de gt y 4jo no me los piden y demás secrets estoy teniendo menos pop ups pero sigo teniendo pop ups de allow para ghcl de github"
- S3: "tu trabajo es explorar deeply porque esa implementación aún no está done"
- S4: "crear el plano de d y ejecutarlo así los agentes me dejan de pedir para siempre el ghcli pop up cuando hacen comandos con gh y solo un open bow token pop up que dura 6 horas"
- S5 (mecánica heredada agent-credential-popups.md): "el UNICO pop-up de keepassxc tiene que ser 1 solo: el 'openbao root token', y suceder 1 sola vez en el dia, 1 solo openbao root token allow pop-up debe durar 6 horas para todos los lookup de los agentes."
- S6 (mecánica heredada): "'gh' tokens NO deben demandar un keepassxc pop-up, que los agentes tienen que hacer lookup en openbao del payload automaticamente y listo."

## Tasks

- [x] T1 (S4,S5,S6) — gh-core broker example cache-first + `gh auth status` human-only — route: inline — commit: b29015c51 (PR #655) (verificado: cero `secret-tool` en skill, `gh:whoami` como health check agente)
- [x] T2 (S4,S5,S6) — broker-audit + update-tracker bare `gh` → harness — route: inline — commit: b29015c51 (PR #655) (verificado: cero `secret-tool` inline, harness C1a en tracker; verify mwmlu31b halló frase restante `must inline the substitution` en broker-audit:76-77 → corregida, re-verificado cero)
- [x] T3 (S1,S2,S4) — gh-issues `--profile human` marca human-only + vault-batch cache-first + AGENTS.md bloque canónico `gh:agent` — route: inline — commit: b29015c51 (PR #655) (verificado: S12 en AGENTS.md:174-178, vault-batch cache-first)
- [x] T4 (S3,S4) — verificación independiente + suites offline — route: delegated (verify mwmlu31b) — commit: n/a (bao-session 92/0 GREEN; syntax OK; gt-wrapper 30/7 en env limpio idéntico a baseline = rojo preexistente advisory, no del lane; bloqueo T2 corregido y re-verificado)

TDD: mode=repo-convention (suites `tests/scripts/test-*.sh` vía `mise exec -- bash`; sin runner nuevo). Donde no hay test expresable, checks funcionales + grep de regresión (cero `secret-tool` fuera de `bao:auth`, cero bare `gh` en skills agente).
Delivery: slices chicos en rama feature (`fix/gh-cli`); tests+docs con el comportamiento; push/PR decisión humana.
Risk: item 2 (seguridad: auth/credenciales/tokens; tocamos cómo los agentes obtienen GH_TOKEN) → verificador independiente obligatorio (T4).

## Log

- L1 (request original verbatim): "Ya hice como 3 o 4 works tweets para intentar mejorar refinar refinar y tratar de extender el secret management y open bowl cap CLI Workflow Hacer el allow en el pop up de equipas cada vez que un gh CLI command triggers es increíble cumbersome daña mucho el workflow el tiempo productividad etcétera y pensé que ya se había fixiado pero parece que no ya que los tokens de gt y 4jo no me los piden y demás secrets estoy teniendo menos pop ups pero sigo teniendo pop ups de allow para ghcl de github así que tu trabajo es explorar deeply porque esa implementación aún no está done y crear el plano de d y ejecutarlo así los agentes me dejan de pedir para siempre el ghcli pop up cuando hacen comandos con gh y solo un open bow token pop up que dura 6 horas"
- L2 (T0 explorer mwmlixnb-1-92qt): harness `gh` y `gt` simétricos y cache-aware (`gh-harness.sh:128-145` ≡ `gt-harness.sh:130-147`, gate fail-closed `:412-415`); los pop-ups `gh` vienen de invocaciones que esquivan el harness: `gh-core:299` + `github-broker-audit:50,67` (`secret-tool` inline = un Allow por comando), `gentle-shell-update-tracker:44,46` (bare `gh`), `gh-issues:96,135` (`--profile human` = keyring), `gh auth status` como verificación recomendada, `default_credential_class *) human` para subcomandos no listados, sin suite gh-harness, sin bloque canónico `gh:agent` en AGENTS.md (gt sí, `:159`).
