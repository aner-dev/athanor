# tea-login-harness-9443 — que `tea` vuelva a autenticar contra Forgejo sin kubectl, y que el harness lo haga imposible de olvidar

Medido 2026-10-23: `tea` 0.16.0 no tiene ningún login cuyo `ssh_host` matchee el remoto `ssh://git@forgejo.athanor.local:2222/...`, así que **todo comando bare cae al mirror `codeberg`**; `https://forgejo.athanor.local` responde 403 (cilium/cilium#49297) y `https://forgejo.athanor.local:9443` responde 200 con cert válido contra la CA interna. El wrapper `scripts/tea-forgejo.sh` sí funciona, pero depende de kubectl + port-forward, y los 2 skills `tea` viven en `.opencode/skills/`, que **Pi no lee** (Pi lee `.agents/skills/`).

Branch `fix/tea-login-harness-9443` from `forgejo/main` `8e1e63a2`. Delivery: `ask-on-risk` (forecast ~480 líneas → preguntar UNA vez por chain strategy; recomendación: `feature-branch-chain` en 2 slices: A=T1–T3, B=T4–T6). Test runner: `bash tests/scripts/test-tea-forgejo-wrapper.sh` (TDD **on** para T2–T4; `none` para T5–T7: son Markdown, sin runner — mismo criterio que `feat/tea-agentic-skills`).

## Problem

El agente que reportó el fallo no estaba equivocado y tampoco era el `:443`: hay **tres** fallos distintos que se leen igual ("tea login falla") y ninguno está cubierto por el harness actual:

1. `tea pulls list` bare desde el repo imprime `NOTE: no login matched this repository, falling back to login 'codeberg' in non-interactive mode.` y después falla. No es un login roto: es que **ningún login declara `ssh_host: forgejo.athanor.local`**, y `tea` matchea remotos SSH por ese campo, no por la URL HTTP.
2. `tea logins status` imprime `✗ Login failed: token does not have at least one of required scope(s): [read:user]` sobre un token que **sí funciona** para endpoints de repo. Es un falso negativo por diseño (Forgejo prohíbe `read:user` en tokens restringidos a repositorios).
3. `tea logins add` **valida el token contra la API antes de guardar**: con token inválido no escribe nada y devuelve `Error: access token does not exist [sha: ...]`. Un agente sin el token correcto no puede "arreglar el login" por su cuenta, y no hay forma de que lo sepa leyendo el repo.

El harness actual resuelve el acceso (wrapper + port-forward) pero no resuelve la **descubribilidad**: `AGENTS.md` dice "merge from a `tea` PR" y nunca dice que `tea` bare va a codeberg, y los 2 skills que sí lo dicen son invisibles para Pi.

## Specs

- **S1** El síntoma reportado, verbatim: "un agente me dijo que no puede crear PR y mergear con tea en mi forgejo homelab repo porque 'tea login' falla." Check: desde el repo, sin flags y sin wrapper, `tea pulls list --limit 1` exit 0 con filas reales y **sin** la línea `NOTE: no login matched this repository, falling back to login 'codeberg'`; y el comando documentado de PR (`tea pulls create --title ... --description-file ...`) llega a la API (auth aceptada) contra una rama real.
- **S2** La topología, verbatim: "https://forgejo.athanor.local no es reachable por un issue upstream de cilium que no esta en mi poder, pero https://forgejo.athanor.local:9443/ SI." Check: `curl -s -o /dev/null -w '%{http_code}' https://forgejo.athanor.local/api/healthz` → `403`; `curl -s -o /dev/null -w '%{http_code}' https://forgejo.athanor.local:9443/api/healthz` → `200` (con verificación de CA por default, no `-k`).
- **S3** La historia, verbatim: "antes tenia un 'tea login athanor' que funcionaba con https://forgejo.athanor.local, pero el issue cilium upstream causo su destruccion." Check: `tea logins list` vuelve a mostrar un login llamado exactamente `athanor`, con URL `https://forgejo.athanor.local:9443`.
- **S4** El login debe **auto-matchear** el remoto SSH para que `tea` bare funcione: su `SSH HOST` tiene que ser `forgejo.athanor.local` (o `forgejo.athanor.local:2222`), nunca `forgejo.athanor.local:9443`. Check: columna `SSH HOST` de `tea logins list`; y `tea pulls list --limit 1` bare exit 0 (S1). Evidencia medida de que esto es el eje: con `ssh_host: forgejo.athanor.local:9443` → `NOTE: no login matched this repository`; con `forgejo.athanor.local` o `forgejo.athanor.local:2222` → el comando llega al servidor.
- **S5** Ningún agente lee, imprime ni copia el token. El provisioning del login es **un paso humano único** (token desde KeePassXC, que es el SSOT); el agente solo verifica por efecto. Check: auditoría del diff y del `## Log` con `xargs` → 0 strings hex/UUID/base64 de 40+ chars, 0 lecturas de `$XDG_CONFIG_HOME/tea/config.yml`; el registro de T1 dice "human-executed" y cita solo nombres de login.
- **S6** `scripts/tea-forgejo.sh` resuelve backend por **prueba, no por supuesto**: si existe un login con URL `https://forgejo.athanor.local:9443` y su `/api/healthz` responde 200 en ≤2s, usa ese login; si no, cae al camino actual (port-forward a `svc/forgejo-forgejo-http` + `--login local`). Override explícito `TEA_FORGEJO_BACKEND=9443|clusterip`. En ningún caso un comando con repo cae al mirror `codeberg`. Check: matriz del runner de T4 — con backend 9443 simulado usa `--login athanor`, con 9443 caído cae a `--login local`, con ambos caídos sale ≥2 con mensaje accionable.
- **S7** `scripts/tea-forgejo.sh doctor` reporta estado sin secretos: nombre/URL/`ssh_host` de cada login, código de `/api/healthz` para `:443`, `:9443` y `localhost:3000`, estado del port-forward, y una línea que marca el falso negativo de `logins status` como esperado. Check: exit 0; la salida no contiene nada que matchee `[0-9a-f]{40}` ni `[0-9a-f]{8}-[0-9a-f]{4}-`.
- **S8** Runner offline para el wrapper en `tests/scripts/test-tea-forgejo-wrapper.sh` (convención existente: `tests/scripts/test-*.sh`, invocado con `mise exec -- bash ...`). Offline obligatorio: sin cluster, sin red, sin `tea` real (stub en `PATH`). Cubre: posición de inyección de flags por profundidad de path, leafs sin `--login` (`runners`, `whoami`, `keys`, `logins`, padre `actions secrets`), resolución de backend (S6) y `doctor` (S7). Check: RED observado antes de T2 (al menos un caso falla contra el wrapper actual), GREEN después; `bash tests/scripts/test-tea-forgejo-wrapper.sh` exit 0 y repetible.
- **S9** Los 2 skills `tea` quedan legibles para **ambos** runtimes con una sola fuente de verdad: contenido canónico en `.agents/skills/tea-core/SKILL.md` y `.agents/skills/tea-pr-workflow/SKILL.md`; `.opencode/skills/tea-*/SKILL.md` pasa a symlink al canónico (fallback permitido: puntero de 6 líneas que diga "canonical copy: ../../.agents/skills/<name>/SKILL.md", si alguno de los dos runtimes no sigue symlinks — se mide, no se asume). Check: `fd SKILL.md .agents/skills/tea-core .agents/skills/tea-pr-workflow` presente con frontmatter `name`/`description` válido; sesión Pi nueva lista `tea-core` y `tea-pr-workflow` entre las skills disponibles (registro en `## Log`).
- **S10** Se corrigen las afirmaciones medidas como falsas o superseded en `docs/guides/tea-agent-skills.md` y en `tea-core`: (a) "XDG_CONFIG_HOME unset ⇒ cero logins" es **falso** — `env -u XDG_CONFIG_HOME tea logins list` lista ambos logins; solo un valor **distinto** los oculta; (b) "no crear nunca un login contra `:9443`" queda superseded por el diseño probe-first de S6 (el motivo original —que el lane muere con el revert— pasa a S12, no desaparece); (c) `tea logins status` es falso negativo para tokens repo-scoped, no un diagnóstico de auth. Check: `rg` de las tres frases viejas → 0 hits; cada afirmación nueva cita comando + salida medida.
- **S11** `AGENTS.md` gana ≤3 líneas en las reglas operativas: en este repo `tea` bare cae a `codeberg`; el camino es `scripts/tea-forgejo.sh` (o `tea-forgejo`); `tea logins status` no es un health check — usá `scripts/tea-forgejo.sh doctor`. Check: `rg -n 'tea-forgejo' AGENTS.md` ≥ 1 y las 3 afirmaciones presentes.
- **S12** Ciclo de vida del revert documentado: cuando el lane `:9443` se revierta, el login `athanor` se reapunta a `https://forgejo.athanor.local` conservando `ssh_host`, y el wrapper sigue funcionando sin login (tier 2). Runbook de 2 comandos en `docs/guides/tea-agent-skills.md`; se registra que `tea logins edit` **no tiene flags** (solo `--output`, medido), así que el reapuntado es interactivo o edición puntual de la clave `url` por el humano. Check: la sección existe y nombra ambos comandos y la limitación.
- **S13** Cero cambios en manifiestos, CNPs, workflows o gates existentes. Check: `git diff --stat forgejo/main..HEAD -- apps infrastructure clusters .forgejo mise.toml` vacío; L1–L3 idénticos a la base (doctrina de gate scoped, `docs/guides/testing-and-validation.md`).
- **S14** El hallazgo `ssh_host` queda en un TIL (`docs/til/`) + entrada en el índice: un login en `:9443` obtiene `ssh_host` con puerto y por eso nunca matchea un remoto SSH. Check: archivo + entrada de índice presentes, con la matriz de 3 variantes medida.

## Tasks

- T1 [ ] S3,S4,S5 — Provisionar el login `athanor` (paso humano: token desde KeePassXC) y verificar por efecto: `tea logins list` con `SSH HOST` correcto + `tea pulls list --limit 1` bare exit 0. Si `logins add` deriva `ssh_host` con puerto, usar `tea logins add` interactivo o edición puntual de la clave `ssh_host` por el humano. Route: inline (humano ejecuta, agente verifica; sin writer). Evidence: tabla de logins + exit code en `## Log`.
- T2 [ ] S6,S8 — Resolución de backend probe-first en `scripts/tea-forgejo.sh` + runner offline `tests/scripts/test-tea-forgejo-wrapper.sh` con RED observado primero. Route: delegated (writer; 2 archivos no triviales, una sola unidad de comportamiento: código + su test). Commit: `<pendiente>`.
- T3 [ ] S7 — `doctor` subcommand en el wrapper + sus casos en el runner de T2. Route: delegated (writer secuencial, después de T2). Commit: `<pendiente>`.
- T4 [ ] S9 — Mover los 2 skills a `.agents/skills/` como SSOT y dejar `.opencode/skills/tea-*` como symlink o puntero. Route: delegated (writer; 4 archivos, 2 raíces). Commit: `<pendiente>`.
- T5 [ ] S10,S11 — Corregir `docs/guides/tea-agent-skills.md` + `tea-core` (XDG, `:9443`, `logins status`) y agregar las 3 líneas a `AGENTS.md`. Route: delegated (writer; 3 archivos de docs). Commit: `<pendiente>`.
- T6 [ ] S12,S14 — Runbook de revert en la guía + TIL del `ssh_host` con la matriz medida. Route: inline (2 archivos, contenido ya medido en L2). Commit: `<pendiente>`.
- T7 [ ] S13 — Cierre: L1–L3 contra la base, auditoría de secretos (S5), `scripts/check-base-integrity.sh --base forgejo/main --all`, `scripts/check-odd-plan.sh`, y PR con template. Route: inline (verificación). Commit: `<pendiente>`.

## Log

- L1 (user, verbatim, 2026-10-23):

  > un agente me dijo que no puede crear PR y mergear con tea en mi forgejo homelab repo porque 'tea login' falla.
  > https://forgejo.athanor.local no es reachable por un issue upstream de cilium que no esta en mi poder, pero https://forgejo.athanor.local:9443/ SI.
  > Y YA HICE/ejecute un ODD worktree sobre "tea harness". Integre 2 tea agentic skills y mejoré el harness (notas .md y AGENTS.md, etc) de 'tea' cli.
  > Asi que ahora necesito que hagas un explore para ayudarme a solucionar este issue y mejorar el harness de tea.
  > Si con esta request sola tenes la informacion suficiente para crear el ODD plan, crealo, que lo ejecuto en otro worktree.
  >
  > ```
  > homelab on  main [$?]
  > ❯ tea login                                                                          at 14:20:18
  > Alias tip: te login
  > ┌──────────┬────────────────────────┬────────────────┬───────────────┬─────────┐
  > │   NAME   │          URL           │    SSH HOST    │     USER      │ DEFAULT │
  > ├──────────┼────────────────────────┼────────────────┼───────────────┼─────────┤
  > │ codeberg │ https://codeberg.org   │ codeberg.org   │ aner          │ false   │
  > │ local    │ https://localhost:3000 │ localhost:3000 │ forgejo_admin │ false   │
  > └──────────┴────────────────────────┴────────────────┴───────────────┴─────────┘
  > ```
  >
  > antes tenia un 'tea login athanor' que funcionaba con https://forgejo.athanor.local, pero el issue cilium upstream causo su destruccion. Hace research en engram sobre todo esto para mejorar tu explore

- L2 (evidence, 2026-10-23 — explore read-only, cero writes fuera de este documento). Todo medido en `main` @ `8e1e63a2`, `tea` 0.16.0 (mise aqua `gitea.com/gitea/tea`, pineado en `mise.toml:30`):

  | Comando | Resultado |
  |---|---|
  | `curl -s -o /dev/null -w '%{http_code}' https://forgejo.athanor.local/api/healthz` | `403` (cilium#49297, confirmado) |
  | `curl -s -o /dev/null -w '%{http_code}' https://forgejo.athanor.local:9443/api/healthz` | `200` **con CA por default** (no hizo falta `-k`) |
  | `curl -sk -o /dev/null -w '%{http_code}' https://localhost:3000/api/healthz` | `200` (port-forward vivo: pidfile `/run/user/1000/tea-forgejo-pf-3000.pid` → `kubectl port-forward -n forgejo svc/forgejo-forgejo-http 3000:3000`) |
  | `tea logins list` | solo `codeberg` y `local`, ambos `DEFAULT false`; sin `athanor` |
  | `env -u XDG_CONFIG_HOME tea logins list` | **lista ambos logins** → la regla "XDG unset ⇒ cero logins" de `tea-agent-skills.md` §1 y `tea-core` es falsa (solo rompe con un valor *distinto*) |
  | `tea pulls list --limit 1` (bare, en el repo) | `NOTE: no login matched this repository, falling back to login 'codeberg' in non-interactive mode.` + `Error: remote repository required` |
  | `./scripts/tea-forgejo.sh pulls list --limit 1 -o simple` | **funciona** (devolvió una fila real) → el wrapper no está roto |
  | `tea logins status` | `local` → `✗ Login failed: token does not have at least one of required scope(s): [read:user]` (falso negativo: el token sí sirve para repo endpoints) |
  | `tea logins add --url https://forgejo.athanor.local:9443 --token <dummy>` (XDG aislado en `mktemp -d`) | `Error: access token does not exist [sha: dummy-...]` y **no guarda nada** → `logins add` valida contra la API |
  | `tea logins add --help` | **no existe flag `--ssh-host`**; sí `--name/--url/--token/--user/--insecure/--oauth/--nv` |
  | `tea logins edit --help` | solo `--output` → el edit es interactivo, sin flags de campo |
  | Matriz `ssh_host` (XDG aislado, token dummy, 3 configs) | `ssh_host: forgejo.athanor.local:9443` → `NOTE: no login matched`; `ssh_host: forgejo.athanor.local` → **matchea** (llega al server: `access token does not exist`); `ssh_host: forgejo.athanor.local:2222` → **matchea** |
  | `fd -t d -g '*tea*' --max-depth 4` | los 2 skills viven en `.opencode/skills/tea-core` y `.opencode/skills/tea-pr-workflow`; **no existe** `.agents/skills/tea-*`, y la lista de skills disponibles de la sesión Pi no los incluye (Pi lee `.agents/skills/`) |
  | `rg -n -i 'tea\b' AGENTS.md` | 3 menciones, ninguna sobre acceso: "Merge from a `tea` PR", "open `tea` PRs against `forgejo` only", y una en la sección de CI |

  Conclusión del explore: el `:443` no es la causa del reporte; lo que falla es (a) el matching por `ssh_host` que nunca se declaró, (b) el falso negativo de `logins status`, y (c) que el harness que lo explica es invisible para Pi y no está en `AGENTS.md`.

- L3 (decision, 2026-10-23 — arquitectura, dos tiers, login-first): tier 1 = login `athanor` contra `:9443` con `ssh_host: forgejo.athanor.local` (cero dependencias: sin kubectl, sin port-forward, cert válido, y `tea` bare matchea el repo). Tier 2 = el wrapper actual (port-forward + `local`), que sobrevive el revert y queda como fallback probado por S6. Descartado: (i) `tea logins default` — D1 de `odd/tasks/tea-forgejo-access.md` sigue en pie: es estado de máquina, no del repo, y afecta repos de codeberg; además con `ssh_host` bien puesto el default es innecesario; (ii) login contra el ClusterIP — el cert wildcard cubre `*.athanor.local`, necesita SNI + `/etc/hosts` y la IP puede moverse (ADR-083); (iii) reapuntar `local` con `logins edit` — destruye el tier 2 y el edit no acepta flags; (iv) wrapper-only — es el estado actual y es exactamente lo que el agente no encontró.

- L4 (open, 2026-10-23): no se pudo medir qué `ssh_host` escribe `tea logins add` en 0.16.0, porque valida el token y aborta con uno dummy. El indicio es el login `local` (`URL https://localhost:3000` → `SSH HOST localhost:3000`, o sea **conserva el puerto**), lo que haría fallar el match con `:9443`. T1 debe leer la columna `SSH HOST` después del add y, si trae `:9443`, corregirlo por la vía humana (add interactivo o edición puntual de la clave `ssh_host`), nunca leyendo el token.

- L5 (state, 2026-10-23): este documento se redactó en el checkout principal (`~/workspaces/homelab`, `main`, **untracked**, igual que los otros 3 drafts en `odd/tasks/`) porque el humano lo va a ejecutar en otro worktree. Paso 0 al arrancar allá: `wt switch -c fix/tea-login-harness-9443 --base forgejo/main`, copiar este archivo al worktree y commitearlo como primer commit (`docs(odd): add the tea login + harness plan`), antes de tocar cualquier otra cosa. Delegación (AGENTS.md, size-routed): el plan toca 4+ áreas (`scripts/`, `tests/`, `.agents/skills/`, `docs/`, `AGENTS.md`) → coordinador + scouts paralelos con evidencia `archivo:línea` antes de cualquier edit.

