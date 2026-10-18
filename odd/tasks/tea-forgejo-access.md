# Tea Forgejo Access — Wrapper versionado + doctrina corregida — ODD Task Tracker

## Objective
Que un agente, leyendo SOLO el repo, pueda operar `tea` contra Forgejo hoy — con el front
door `:443` devolviendo 403 por `cilium/cilium#49297` — sin adivinar nada: que sepa que NO
existe el login `athanor`, que `:443` está roto, y que el camino sancionado es
`scripts/tea-forgejo.sh`.

## Problem
La capacidad existe pero es invisible y está mal documentada.
- `tea logins list` devuelve solo `codeberg` y `local`. **NO existe `athanor`**. `local`
  apunta a `https://localhost:3000` (HTTPS, no `http://`).
- Las docs afirman lo contrario: `docs/guides/tea-agent-skills.md` §2 declara `athanor`
  como default sobre `https://forgejo.athanor.local` y `local` como `http`.
- `.opencode/skills/tea-core/SKILL.md` repite la premisa (logins, redacción, gate de
  default, y el paso que revive `local` con `http`).
- El wrapper ya probado vive **solo** en `~/.local/bin/tea-forgejo` → ningún clone lo ve,
  ningún agente lo descubre leyendo el repo.

## Why
Sin esto cada agente que necesita Forgejo desde esta máquina elige mal: intenta
`--login athanor` (no existe), o pelea con `:443` y se come un 403 del Gateway de Envoy
(`cilium#49297`). El conocimiento está en la cabeza del humano y en un binario fuera del
control de versiones; el costo de no escribirlo es re-descubrir el mismo 403 en cada
sesión. Versionar el wrapper convierte un ritual oral en un artefacto auditable.

## Evidence baseline (medido 2026-10-18; usar, no re-descubrir)
- `:443` → **403** (Envoy, `cilium/cilium#49297`). `:9443` → 200. `localhost:3000`
  (port-forward) → 200.
- `https://localhost:3000/api/healthz` → 200 `{"status":"pass"}` **sin auth** (health-gate
  ideal para el wrapper).
- CA interno ya confiado por el host (`curl` sin `-k` da 200).
- `tea` = 0.16.0 vía mise; logins: `codeberg`, `local`. Sin `athanor`.
- `src/` RECHAZADO como hogar: `src/AGENTS.md` exige Dockerfile/imagen/README ("it is a
  loose script, not a homelab app — it does not ship"); la raíz de `src/` solo admite
  `src/AGENTS.md`. El hogar es `scripts/` (vecino exacto: `check-upstream-49297.sh`).
- `.atl/` está vacío y gitignoreado (`.gitignore:108`) ⇒ NO es SSOT.
- ~~`AGENTS.md` NO se toca: sus reglas son durables, esto es un workaround temporal.~~
  **REVISADO (ronda T7):** `AGENTS.md` SÍ se toca — una línea en `AGENTS.md:15` (la trampa de
  word-splitting de zsh), autorizada por el usuario. Es una regla durable de método, no un
  workaround temporal, así que su hogar correcto es `AGENTS.md`. El resto del archivo sigue
  intacto.

## Base (locked, post T0)
- Rama: `chore/tea-forgejo-access`, sin upstream (`git rev-parse @{u}` →
  `fatal: no upstream configured`) ⇒ **PRIVADA** (`docs/conventions/update-strategy.md`
  rule 4: private/`no-upstream` → rebase permitido).
- HEAD = `c2dd15f` = `forgejo/main`, **0 adelante / 0 atrás**.
- T0 ejecutado con autorización explícita del usuario:
  1. `git fetch forgejo main` (autorización remota separada, concedida) → **sin
     fast-forward**: el ref local ya estaba en `c2dd15f` (merge del PR #49, 2026-10-18
     14:27 UTC). El ref remoto NUNCA fue el problema.
  2. `git reset --hard forgejo/main` (autorización destructiva, concedida).
- Diagnóstico del reset: la rama estaba parada en `main` local (`93c9ecc`), que está 65
  atrás de `forgejo/main` y **le falta `9f03945`** ("reconcile the #49297 baseline with the
  F3 lane"), que reescribe `docs/guides/gateway-49297-world-workaround.md`. Sin corregir la
  base, el PR arrastraba 8 commits ajenos y mostraba el bloque F3 de upstream como
  DELECIÓN (guía `-15 líneas`, `docs/til/README.md -10 líneas`).
- Pérdida cero verificada antes de resetear: los 7 commits local-only de la rama
  (`c8a387c` y compañía) siguen alcanzables desde `main`; el working tree estaba limpio.
- Regla: no merge/sync de ramas mid-task. No `wt switch|merge|remove` ni `git worktree`.

## Scope
- **T0** — Base gate: verificar divergencia, pedir autorización, dejar la rama en
  `forgejo/main`. (STOP gate: sin esto no arranca T1.)
- **T1** — Tracker `odd/tasks/tea-forgejo-access.md` + mirror Engram. Commit del tracker
  solo.
- **T2** — `scripts/tea-forgejo.sh` (SSOT versionado) copiado del artefacto ya probado
  `~/.local/bin/tea-forgejo`, header actualizado, `~/.local/bin/tea-forgejo` degradado a
  shim de 3 líneas que `exec`ea el del repo.
- **T3** — `.opencode/skills/tea-core/SKILL.md`: tabla de logins real + decision gate hacia
  el wrapper. Cero afirmaciones de que `athanor` sea un login.
- **T4** — `docs/guides/tea-agent-skills.md`: §2, bare commands, bloque de re-verify,
  troubleshooting, y sección nueva "Access while the :443 front door is down".
- **T5** — `docs/guides/gateway-49297-world-workaround.md` (sección "What this means for
  agents") + una línea en `.opencode/skills/tea-pr-workflow/SKILL.md`. **NO borrar ni
  duplicar** el status update F3.
- **T6** — TIL `docs/til/2026-10-18-tea-forgejo-clusterip-access.md` + fila en
  `docs/til/README.md` con los 3 gotchas no obvios.

## Non-Goals (explícitamente FUERA)
- Nada de push, PR, merge, `wt switch|merge|remove` ni `git worktree`.
- No se toca `mise.toml`, manifests, ADRs ni CI. `pr-gate.yaml` NO es path-scoped, así que
  los GATEs de CI corren igual: L1–L3 se ejecutan localmente por eso.
- ~~No se toca `AGENTS.md` (reglas durables, no workarounds temporales).~~ **REVISADO (ronda
  T7):** se tocó `AGENTS.md:15` con autorización del usuario (regla de word-splitting de zsh,
  durable). Ver "Evidence baseline".
- No se toca `main` local ni ningún otro worktree (fuera de scope; ver "hallazgo" abajo).
- No se arregla `cilium#49297` ni se propone ADR (si algo lo mereciera, se pregunta antes).

## Authorized scope (nada más sin preguntar)
- `odd/tasks/tea-forgejo-access.md`
- `scripts/tea-forgejo.sh` (+ `~/.local/bin/tea-forgejo` como shim)
- `.opencode/skills/tea-core/SKILL.md`
- `.opencode/skills/tea-pr-workflow/SKILL.md`
- `docs/guides/tea-agent-skills.md`
- `docs/guides/gateway-49297-world-workaround.md`
- `docs/til/2026-10-18-*.md` + `docs/til/README.md`
- `AGENTS.md` — **ampliado en la ronda T7** con autorización explícita del usuario: una línea
  (`AGENTS.md:15`, trampa de word-splitting de zsh).
- `opencode.json` — **ampliado en la ronda E1** con autorización explícita del usuario: 23
  pines de modelo muertos reemplazados.

Todo lo demás es READ-ONLY.

## Delegation (ruta elegida + trigger por task)

Mandato del repo (`AGENTS.md`): la delegación ODD es size-routed, no default. Esta tarea
toca 5+ áreas ⇒ umbral de delegación disparado; se registra la ruta real por task.

| Task | Ruta | Trigger / justificación |
|------|------|--------------------------|
| T0 | inline (shell read-only) | Verificación de estado; lectura para decidir, ≤3 comandos. Sin writes. |
| T1 | inline | Artefacto de tracking (excepción explícita del precedente en `odd/tasks/tea-agentic-skills.md:59`). Un archivo mecánico, contenido ya especificado. |
| T2 | **delegada → FALLBACK inline** | Writer trigger (script no trivial) + preparation trigger (leer el artefacto probado antes de portarlo). La delegación se **intentó y falló por entorno**: ver "Hallazgo E1". Fallback inline con el mismo precedente que `odd/tasks/tea-agentic-skills.md:112`. |
| T3+T4 | **FALLBACK inline** (delegación bloqueada) | Misma causa (E1). Se mantiene el alcance por archivo y un commit por task. |
| T5+T6 | **FALLBACK inline** (delegación bloqueada) | Misma causa (E1). |

Regla transversal: **un writer por vez** en el worktree; workers per-action (checks nativos)
son fresh y no cambian la ruta. El coordinador sintetiza y valida releyendo cada artefacto.
Con la delegación caída, el coordinador ejecuta inline y **revalida cada artefacto contra
evidencia medida** — sin writers paralelos y sin recortar ningún check.

## Constraints (de `AGENTS.md` + task, mandatorios)
- Inspeccionar antes de mutar. Quedarse dentro del worktree asignado.
- Git integration gate: `no-upstream/private → rebase` permitido; `pushed/shared/main →
  merge` only. Sin evidencia de `git rev-parse @{u}` no hay operación.
- Remotos: `forgejo` canónico. `github`, `github-backup`, `origin` son mirrors — nunca push
  de feature ni PRs contra ellos.
- Preguntar antes de operaciones destructivas.
- Jamás imprimir valores de secretos; jamás leer `.sops.yaml`, `.teller.yaml`, ni rutas
  `*secret*`/`*credential*`/`*key*`. Tokens `tea` solo por nombre de login, nunca por valor
  (precedente `docs/rotation-debt-2026-10-10.md:9`).
- Commits convencionales, **sin atribución de IA**.
- Idiomas: `docs/` y `.opencode/skills/` en **inglés**; `odd/tasks/*.md` en **español**.
- Un save en Engram NO es entregable: el SSOT es el repo.

## TDD mode (resolved)
- Resuelto: **DISABLED**. Fuente: sin runner aplicable (skills Markdown + shell + docs).
- Runner: ninguno. Verificación vía `bash -n` + `shellcheck` + ejecución viva del wrapper
  (lectura) + GATEs L1–L3 del repo.

## Applicable checks (por task + repo)
- `bash -n scripts/tea-forgejo.sh` y `shellcheck scripts/tea-forgejo.sh`.
- `scripts/tea-forgejo.sh pulls list --limit 1 -o simple` → fila real.
- L1–L3 (GATEs de CI): `scripts/validate-yaml.sh`, `scripts/validate-kustomize.sh`,
  `scripts/validate-kubeconform.sh`. `pr-gate.yaml` NO es path-scoped. `docs/adr` no se
  toca ⇒ ADR lint N/A; el job de lint es SIGNAL.
- Greps de aceptación:
  - `rg -n 'http://localhost:3000' docs .opencode .agents AGENTS.md` → 0 hits.
  - `rg -n 'athanor' .opencode/skills/tea-core/SKILL.md docs/guides/tea-agent-skills.md` →
    ninguna línea lo describe como login existente/default.
  - `rg -n 'tea-forgejo' docs .opencode` → citado en guía + skill.
- Heurística ~400 líneas autoradas por task ODD es solo planning; nunca cap, stop, split
  trigger ni RDD trigger. Sin gaming de líneas.

## Delivery strategy
- Estrategia: `ask-on-risk` (default). Forecast: tracker + script portado + 2 skills +
  2 guías + TIL — estimado por debajo de 400 líneas autoradas; forma single-PR esperada.
- **Decisión del usuario (2026-10-18):** un solo PR, sin chaining. Los GATEs L2/L3 rojos por
  causas preexistentes (E2) se abren **documentados**, no se arreglan acá: CI y el runner se
  arreglan en otro worktree. El usuario mergea igual. Estrategia efectiva: single-PR con
  `size:exception` de facto (651+ insertions), aceptada explícitamente por el usuario.
- La doctrina de gates del repo es **scoped-gate** (`PULL_REQUEST_TEMPLATE.md`): "absolute
  green not required on known-red base, zero NEW failures vs baseline required". E2 queda
  cubierto por esa doctrina con evidencia medida (cero fallas NUEVAS).
- **E1 se pliega en este mismo PR** pese a ser un concern distinto: `AGENTS.md` prohíbe
  cambiar de rama en el worktree provisto y correr comandos de worktree, así que no había
  forma de abrir una rama separada sin violar una regla dura. Va en su propio commit,
  etiquetado y explicado en el cuerpo del PR.
- Push, PR y merge son decisiones del usuario bajo política ordinaria del repo.
- **Ejecutado (2026-10-18):** branch pusheado a `forgejo` (canonical, SSH `:2222`) con
  upstream seteado, y PR **#52** abierto con la plantilla completa vía
  `tea pr create --description-file` — usando el propio wrapper, que de paso queda probado
  en vivo end-to-end.
  `https://forgejo.athanor.local:9443/forgejo_admin/athanor/pulls/52`
  - Título: `chore(tea): version Forgejo ClusterIP access; fix broken subagent model pins`
  - 12 commits al abrir el PR; hoy son **17** (entraron los commits de docs de cierre), sin
    `Co-Authored-By` ni atribución de IA en ninguno. El 12.º es `077ac02`
    (el fix de T7). Título y cuerpo del PR fueron refrescados en la revisión de cierre.
  - Checklist de fresh-review: 2 de 3 casillas quedaron **sin marcar a propósito** (el diff
    NO se leyó en sesión nueva, porque el usuario pidió abrir desde esta sesión; y hay un
    concern ajeno plegado). Solo se marcó "no secret values printed".
  - CI del PR: al abrir, la corrida vigente era la `79`. En la revisión de cierre la vigente
    es la **89** (commit `1d26151`) y **todos** los jobs están en rojo — incluidos los SIGNAL
    (`Lint signal`, `Schema coverage`) que localmente pasan. El rojo es uniforme y de
    infraestructura, no de contenido de GATE. Ver E2 y "Cierre de revisión".
  - **El merge queda en manos del usuario.** El agente no mergea.
- **Consecuencia operativa post-merge:** hasta que esto mergee, el shim de
  `~/.local/bin/tea-forgejo` sigue cayendo al `.bak` para cualquier worktree parado en una
  base anterior, porque `scripts/tea-forgejo.sh` todavía no existe en esas bases (verificado:
  `~/workspaces/homelab/scripts/tea-forgejo.sh` → *No such file or directory*). Ojo con T7:
  el `.bak` es el wrapper **viejo**, así que `tea runners list` sigue roto a través del shim
  hasta el merge, aunque el archivo del repo ya esté arreglado.

## Execution model
- RDD: según switch del usuario (`gentle-ai review mode status` es read-only). Tras cada
  work-unit commit: `gentle-ai review assess --cwd <repo> --agent <runtime> --base-ref
  c2dd15f --committed-only --json`; se registra tier/outcome por task.
- Un writer por vez; sin writers paralelos.

## Checklist
- [x] T0 — Base gate cerrado: rama en `forgejo/main` (`c2dd15f`), 0 atrás. Aceptación
  medida: `is-ancestor = SI`, `HEAD..forgejo/main = 0`. Fetch sin fast-forward (ref local
  ya fresco). Autorizaciones destructiva + remota concedidas explícitamente.
- [x] T1 — Tracker + mirror Engram (`odd/tea-forgejo-access/tasks`, scope project; conflicto
  con obs #781 resuelto como `compatible`). Commit `2239a05`, single-file.
- [x] T2 — `scripts/tea-forgejo.sh` versionado + shim de 3 líneas en `~/.local/bin` (con
  fallback `.bak`). Checks: `bash -n` PASS, shellcheck 1 warning SC2034 **preexistente**
  (idéntico en el original), `pulls list --limit 1 -o simple` → fila real (PR #14). Commit
  `0a406c6`.
- [x] T3 — `tea-core` sin login `athanor`; tabla real + decision gates al wrapper.
  Commit `5326085`.
- [x] T4 — `tea-agent-skills.md` §2 real + §5 nueva (acceso con `:443` caído, tradeoff
  ClusterIP vs `:9443`) + troubleshooting corregido. Commit `8f304c6`.
- [x] T5 — Ángulo agente en la guía del gateway (aditivo, F3 intacto) + línea en
  `tea-pr-workflow`. Commit `c6ec0a5`.
- [x] T6 — TIL con los 3 gotchas + fila en el índice. Commit `1b56c64`.
- [x] T7 — `scripts/tea-forgejo.sh`: inyección **condicional por hoja** (defecto 1) + error
  path claro sin remote `forgejo` (defecto 2) + SC2034 eliminado; más la regla de credenciales
  en `tea-core` y las 3 descripciones del wrapper corregidas (skill §10, guía §5, TIL).
  Commit `077ac02` — 4 archivos, 227 inserciones / 40 deleciones.

## Verification before reporting
- Greps de aceptación en verde (0 hits de `http://localhost:3000`).
- `bash -n` + `shellcheck` + ejecución viva del wrapper.
- L1–L3 verdes.
- `git status --porcelain` solo archivos autorizados.
- Un work-unit commit convencional por task, sin atribución de IA.

## Verification results (2026-10-18, rango `c2dd15f..1b56c64`, 7 commits)
- Aceptación: `rg 'http://localhost:3000' docs .opencode .agents AGENTS.md` → **0 hits** ✓
- Aceptación: `rg 'athanor'` en `tea-core` + guía → solo negaciones ("no `athanor`") o el
  hostname `forgejo.athanor.local`; **ninguna línea lo describe como login existente/default** ✓
- Aceptación: `rg 'tea-forgejo' docs .opencode` → citado en la guía, en `tea-core` y en
  `tea-pr-workflow` ✓
- `bash -n scripts/tea-forgejo.sh` PASS · shellcheck 0.11.0 (binario del store de mise) → solo
  SC2034 preexistente · spot check vivo re-ejecutado: fila real (PR #14) ✓
- T5 aditividad: `git diff --numstat c2dd15f` sobre la guía + `tea-pr-workflow` → **25
  inserciones / 0 deleciones**; `SUPERSEDED IN PLACE by F3` aparece **1 vez** (no duplicado) ✓
- Segmentación: `git diff --quiet c2dd15f..HEAD -- apps infrastructure clusters` → inputs
  **byte-idénticos** ⇒ las fallas de L2/L3 no pueden venir de este cambio (ver E2).
- Assess nativo del rango (`--base-ref c2dd15f --committed-only`, `--agent opencode`):
  `risk: high` (`executable_mode`, `process_boundary`, `shell_source`), 8 paths / 624 líneas,
  `review_due: true` (`high_risk`) ⇒ **registrado, no ejecutado**: RDD `off` (clone_local) y el
  switch es del usuario.

### Re-corrida post-edit (2026-10-18, tras el fix de E1 en `opencode.json`)
Ejecutada porque el commit `0b33c98` cambió un archivo **después** de la corrida original, y
un resultado de gate viejo no es evidencia del árbol actual.
- `mise exec -- scripts/validate-yaml.sh` → exit **0** (SIGNAL, report-only) ✓
- `mise exec -- scripts/validate-kustomize.sh` → exit **1**, `PASS: 133 | FAIL: 8` — idéntico
  a la corrida pre-edit ✓
- `mise exec -- scripts/validate-kubeconform.sh` → exit **1**, mismos 3 FAIL de overlay ✓
- `git diff --quiet c2dd15f..HEAD -- apps infrastructure clusters` → exit **0**
  (inputs byte-idénticos a la base) ⇒ **cero fallas NUEVAS vs baseline** ✓
- `python3 -c "json.load(open('opencode.json'))"` → JSON OK; 0 `muse-spark`; 23
  `glm-5.3-flash` ✓

### Completitud del probe (2026-10-18, T7)
Ejecutada porque los dos riesgos residuales del walk estaban **argumentados y no medidos**, y
ambos reproducen el incidente original **en silencio**: (a) un path de 4 tokens haría inyectar en
la posición 3, (b) un falso negativo del parser detendría el walk antes del leaf.
- Walk de **752 nodos**: parser del wrapper vs. un parser independiente → **0 discrepancias** ✓
- Auditoría de **805 nodos** contando `COMMANDS:` **descartadas** → **0 descartadas** ✓
- Root: **53/53** nombres+aliases (23 líneas de entrada) ✓
- Command paths de profundidad **4**: **0** ⇒ el techo de 3 **no trunca ningún path real** ✓
- Lección de método: dos parsers que coinciden **no** prueban completitud (pueden compartir el
  punto ciego). La prueba decisiva es contar **descartadas** con la región delimitada por la
  **primera línea en columna 0**, no por la primera línea vacía — que es donde el wrapper corta.
- **No medido**: `tea` 0.16.0 es la única versión sobre la que corre esto. El techo de 3 queda
  documentado en el header de `scripts/tea-forgejo.sh` como supuesto **dependiente de versión**.

## Rollback
- Script: `git checkout -- scripts/tea-forgejo.sh`; shim: restaurar desde
  `~/.local/bin/tea-forgejo.bak` (o re-crear el script original).
- Skills: `git checkout -- .opencode/skills/tea-core/SKILL.md
  .opencode/skills/tea-pr-workflow/SKILL.md`.
- Docs: `git checkout -- docs/guides/tea-agent-skills.md
  docs/guides/gateway-49297-world-workaround.md docs/til/README.md`; TIL: `rm` del archivo
  nuevo.
- Tracker: `git checkout -- odd/tasks/tea-forgejo-access.md`.

## Progress
- 2026-10-18 (T0, ruta: inline shell read-only): divergencia confirmada
  (`is-ancestor=NO`, `HEAD..forgejo/main=65`, `forgejo/main..HEAD=7`, `main` divergente
  8/65, `main` sin `9f03945`); diff `main → forgejo/main` de los 2 archivos afectados =
  24 inserciones (lo que el PR habría mostrado como DELECIÓN). Pérdida cero verificada (los
  7 local-only siguen en `main`, working tree limpio). Autorizado por el usuario: `git fetch
  forgejo main` (sin fast-forward ⇒ ref local ya fresco) + `git reset --hard forgejo/main`.
  Aceptación medida: `is-ancestor=SI`, `HEAD..forgejo/main=0`, `forgejo/main..HEAD=0`,
  HEAD `c2dd15f`. Bloque F3 presente en `docs/guides/gateway-49297-world-workaround.md:51`.
- 2026-10-18 (T1, ruta: inline): tracker redactado. Commit `2239a05` (single-file).
  Mirror Engram `odd/tea-forgejo-access/tasks` guardado (obs #787); conflicto con #781
  ("worktree based on a diverged local main") resuelto como `compatible` — evidencia
  complementaria, sin contradicción.
- 2026-10-18 (T2, ruta: delegada → FALLBACK inline por E1): `scripts/tea-forgejo.sh`
  (111 líneas) portado del artefacto probado `~/.local/bin/tea-forgejo`. **Diff vs el
  original: SOLO 4 líneas de comentario de cabecera** (SSOT + shim), cuerpo byte-idéntico.
  Los 4 invariantes preservados: port-forward `svc/forgejo-forgejo-http 3000:3000` con
  `setsid` + pidfile (línea 53-55), health-gate a `/api/healthz` con reintentos
  (34-37, 57-60), inyección de `--login local --repo <slug>` después del subcomando
  (86-104), `exec tea` (107). `~/.local/bin/tea-forgejo` degradado a shim de 3 líneas que
  `exec`ea el del repo, **con fallback a `tea-forgejo.bak`** porque el checkout primario
  está en `main` vieja y no tiene el script hasta el merge (sin fallback se le rompía el
  wrapper al usuario). Checks: `bash -n` PASS; shellcheck 0.11.0 (binario del store de
  mise, el shim está colgado y NO está declarado en `mise.toml`) → 1 warning SC2034
  "`i` appears unused", **preexistente e idéntico en el original** ⇒ no se "mejora" el
  artefacto probado; `scripts/tea-forgejo.sh pulls list --limit 1 -o simple` → fila real
  (`14 fix/openbao-transit open forgejo_admin 2026-10-12 09:32`); shim end-to-end → misma
  fila (usa el `.bak` hoy); path del repo forzado → misma fila (simula post-merge).
  `git status --porcelain` = solo `scripts/tea-forgejo.sh`. Commit `0a406c6`.
  Assess nativo post-commit (`--base-ref c2dd15f --committed-only`): tier **`high`**
  (`executable_mode`, `process_boundary`, `shell_source`), `review_due: true`
  (`high_risk`) ⇒ **registrado pero NO ejecutado**: RDD está `off` (decided by
  clone_local) y el switch es del usuario. Tampoco podría correr: los agentes
  `review-*` apuntan al modelo ausente (E1).
- 2026-10-18 (T3, ruta: FALLBACK inline por E1): `.opencode/skills/tea-core/SKILL.md`
  reescrito (130 líneas). **Hallazgo que cambió la doctrina**: medido en vivo,
  `tea logins list` muestra solo `codeberg` y `local` **ambos `DEFAULT false`** ⇒ un comando
  bare NO falla ruidosamente, cae al mirror:
  `NOTE: no login matched this repository, falling back to login 'codeberg'`. Además el token
  de `local` **no está muerto**: `logins status` falla con
  `token does not have at least one of required scope(s): [read:user]` pero `pulls list`
  devuelve filas reales. Se corrigieron: descripción del frontmatter, regla de `--login`,
  tabla de gates (3 filas), redacción de tokens, paso 1 y paso 10 (wrapper + pidfile). Commit
  `5326085`.
- 2026-10-18 (T4, ruta: FALLBACK inline por E1): `docs/guides/tea-agent-skills.md` (69+/18-):
  §2 con la tabla medida (`DEFAULT false` incluido) + la cita del `NOTE` de fallback, §5 nueva
  "Access while the `:443` front door is down" con el tradeoff explícito (wrapper ClusterIP:
  sobrevive el revert / login `:9443`: muere con la lane), bloque de re-verify corregido y
  troubleshooting con 4 filas nuevas (403 del Gateway, fallback a codeberg, `athanor` inexistente,
  scope `read:user`). Commit `8f304c6`.
- 2026-10-18 (T5, ruta: FALLBACK inline por E1): sección aditiva "What this means for agents
  (tea + registry)" en `docs/guides/gateway-49297-world-workaround.md` + 5 líneas en
  `tea-pr-workflow`. Verificado aditivo puro: **25 inserciones / 0 deleciones**, F3
  `SUPERSEDED IN PLACE by F3` presente **1 sola vez** (ni borrado ni duplicado). Para el
  registry **no se duplicó**: `.agents/skills/` está trackeado (98 archivos) y
  `forgejo-registry` ya tiene la access matrix del gateway caído ⇒ se apunta ahí. Commit
  `c6ec0a5`.
- 2026-10-18 (T6, ruta: FALLBACK inline por E1):
  `docs/til/2026-10-18-tea-forgejo-clusterip-access.md` (los 3 gotchas pedidos, más las dos
  mediciones del contexto: sin default login y el scope `read:user`) + fila en
  `docs/til/README.md` al final (orden por fecha). Commit `1b56c64`.
- 2026-10-18 (verificación final): GATEs L1–L3 corridos con `mise exec --` (fiel a CI).
  `validate-yaml.sh` exit 0 (SIGNAL). `validate-kustomize.sh` exit 1 y
  `validate-kubeconform.sh` exit 1 con fallas **preexistentes** (E2). Spot check vivo del
  wrapper re-ejecutado: PASS. Detalle en "Verification results".
- 2026-10-18 (cierre de E1, ruta: **inline**, un solo archivo mecánico y ya entendido — sin
  trigger de delegación): `opencode.json` — 23 pines de modelo reemplazados. Commit `0b33c98`.
  Verificación: JSON válido, 35 agentes, 0 `muse-spark`, 23 `glm-5.3-flash`.
- 2026-10-18 (cierre de E2 + D1 + delivery, ruta: **inline**, decisiones + evidencia, sin
  escritura de código): E2 se abre documentado bajo doctrina scoped-gate; D1 resuelto como
  "NO" con tres razones medidas; este tracker actualizado. Un solo PR, sin chaining.
- 2026-10-18 (re-verificación post-edit): L1–L3 re-corridos después de `0b33c98` para que la
  evidencia corresponda al árbol actual; resultados idénticos a la base.
- 2026-10-18 (T7, ruta: **inline** — 2 bugs en un archivo ya entendido más doc; sin trigger de
  delegación, y con E1 la delegación estaba muerta igual): el usuario reportó dos defectos del
  wrapper y el borde de datos sensibles.
  - Defecto 1 reproducido en vivo: `~/.local/bin/tea-forgejo runners list` →
    `flag provided but not defined: -login`. **Nota de seguridad:** ese intento salió por el
    bug *antes* de listar nada; si hubiera funcionado habría impreso identificadores de runner
    en el transcript. Desde ahí, `runners` se probó sólo con `-h` o con stdout descartado y
    leyendo únicamente booleanos.
  - Tabla de capacidades por path (medida, no asumida): `pulls`/`actions`/`api` login+repo;
    `repos`/`clone` login **sin** repo; `actions secrets` (padre) ninguno, pero **su hoja**
    `actions secrets list` los dos; `runners`/`keys`/`logins list` ninguno y **sin help topic**.
  - Discriminador descartado: el exit code. `tea runners -h` → rc=1 y `tea admin users -h` →
    rc=0, y ambos imprimen `No help topic` cuando fallan, así que rc **no** distingue un
    positional de un comando válido. El discriminador real es pertenencia al bloque
    `COMMANDS:` del help del padre.
  - Verificación: harness hermético en `/tmp/opencode` con un `tea` falso que **delega `-h` al
    `tea` real** y un `curl` falso que devuelve 0 (cero I/O de cluster) → **33 pass / 0 fail**,
    cubriendo depth 1/2/3, positionals, flags explícitos no duplicados, el path de exit 2 y los
    avisos a stderr. `bash -n` PASS; shellcheck 0.11.0 `-S style` **sin hallazgos** (SC2034
    eliminado con `for _ in`).
  - E2E vivo: `scripts/tea-forgejo.sh pulls list --limit 1 -o simple` → fila real (PR #52);
    `runners list` → sin flag error y con el aviso del default login (rc≠0: tea falla en el
    fallback a codeberg, que es exactamente lo que quedó documentado).
  - Push `8909754..077ac02` a `forgejo`.
  - Assess nativo del rango acumulado (`--base-ref c2dd15f --committed-only`, `--agent
    opencode`): `risk: high` (`executable_mode`, `process_boundary`, `shell_source`), 9 paths /
    1071 líneas, `review_due: true` (`high_risk`) ⇒ **registrado, no ejecutado**: RDD está
    `off` (clone_local) y el switch es del usuario, no del agente.
- 2026-10-18 (T7, corrección de método): la auditoría de valores sensibles estaba **rota por
  zsh**. En zsh `$FILES` sin quotes no hace word splitting, así que `rg ... $FILES` recibió un
  solo argumento inexistente y el stderr iba suprimido con `2>/dev/null` → salida vacía leída
  como "limpio". Re-hecha vía `xargs -a`: 0 tokens hex 40-64, 0 UUID, 0 blobs base64; los 2
  únicos hits del patrón de nombres de token son nombres de flag (`--token`,
  `--user/--password`), sin valores. El buscador quedó validado al encontrar los placeholders
  (`<token>`, `<uuid>`, `<owner>/<name>`, …), que es la prueba de que no es otro falso negativo.
- 2026-10-18 (T7, cierre pre-review; ruta: **inline** — documentación y medición, cero cambio de
  comportamiento): `AGENTS.md:15` con la oración de word-splitting de zsh — la trampa que produjo
  dos mediciones de flags falsas y una auditoría de secretos falsamente limpia — commit
  `37dead8`; supuesto del techo de profundidad documentado en el header del wrapper y
  completitud del probe medida — commit `94be11f`, evidencia en *Completitud del probe (T7)*.
  Verificación tras los commits: diff del wrapper **solo comentarios** (+9), `bash -n` PASS,
  shellcheck 0.11.0 `-S style` sin hallazgos, harness 33/0 re-corrido sobre los bytes actuales, e
  invariante de gates (`git diff --quiet c2dd15f..HEAD -- apps infrastructure clusters`) exit 0.
  - **Harnés y enumeradores NO commiteados, decisión explícita**: `tests/` no tiene runner propio
    y sus contenidos actuales necesitan cluster; el harness requiere el `tea` real instalado más
    shims falsos de `tea`/`curl`, así que commitearlo abre una decisión de infraestructura de
    tests (ubicación, wiring de CI, semántica de skip) que con CI en rojo no se puede validar.
    Queda como decisión del revisor/usuario, no como un agregado silencioso.

- 2026-10-18 (Cierre de revisión, sesión fresca, ruta: **inline** — merge de base + reconciliación
  de docs, sin código nuevo): review de cierre por la convención del repo. Hallazgos y acciones:
  - **BLOCKER resuelto — base movida:** `forgejo/main` había avanzado de `c2dd15f` a `f1329496`
    (PRs #50-#56) y el PR quedó `mergeable: false` con conflicto real en `docs/til/README.md`
    (ambos lados apendearon filas al índice). Resuelto con un **merge** (no rebase: rama
    pusheada/shared, rule 4): `git merge --no-ff forgejo/main` → conflicto del índice resuelto
    como la unión de todas las filas en orden por fecha; `AGENTS.md` auto-mergeó (tomó la línea
    de Secrets de #53 y conservó la de zsh). Merge commit `f63d298`.
  - **L1-L3 re-medidos sobre el árbol mergeado** (los inputs ya NO son byte-idénticos a
    `c2dd15f`: el merge trae cambios de `main` en `apps/forgejo/**` e
    `infrastructure/controllers/**`). El invariante correcto ahora es la **nueva base**:
    `git diff --quiet forgejo/main..HEAD -- apps infrastructure clusters` → exit **0** (la rama
    no agrega nada a esos paths vs. `main`). Re-corrida: L1 exit 0 · L2 `PASS: 133 | FAIL: 8` ·
    L3 `FAIL overlays: 3` — idénticos a la medición previa.
  - **BLOCKER de proceso corregido:** `AGENTS.md` estaba en el diff pero fuera del scope
    autorizado y omitido de la tabla del PR → Non-Goal + "Evidence baseline" revisados, y
    `AGENTS.md` + `opencode.json` agregados a "Authorized scope".
  - **E2 re-caracterizado:** ver "Corrección (revisión de cierre)" dentro de E2. El rojo del CI
    es infraestructura uniforme (todos los jobs, incluidos SIGNAL), no contenido de GATE.
  - Confirmado independientemente en la sesión fresca: `bash -n` PASS; shellcheck 0.11.0
    `-S style` **y** default rc=0; walk propio de `tea` (809 nodos, max depth 3, 0 paths de
    profundidad ≥4); 0 atribución de IA; escaneo de secretos rehecho con buscador validado
    (0 hex 40-64, 0 UUID, 0 valores).
  - **No corregible:** el typo del cuerpo de `1d26151` ("the reviewer is call") no se arregla sin
    reescribir historia pusheada (prohibido por rule 4). Se deja.
  - El harness sigue sin commitear (decisión registrada; no bloqueante).

## Hallazgos laterales (fuera de scope, no autorizados)
### E1 — RESUELTO: la delegación entera del repo estaba muerta
- El `opencode.json` **trackeado** del repo apunta `explore`, `general` y **todos** los
  agentes SDD/`review-*` a `opencode/muse-spark-1.3-contributor-free`.
- Ese modelo **no existe**: `opencode/models` filtrado por `muse-spark` devuelve 0 matches
  de 0 proveedores. El único `glm-5.3-flash` sí existe.
- Consecuencia medida: la primera delegación (T2, agente `general`) murió antes de arrancar
  con `Model unavailable: opencode/muse-spark-1.3-contributor-free`.
- Impacto: ningún subagente puede arrancar ⇒ cero scouts, cero writers, y **cero review
  nativo** (los `review-risk/resilience/readability/reliability/refuter/validator` usan el
  mismo modelo). RDD está off por clone-local, así que hoy no se nota; si se activa, no
  puede correr.
- **Resuelto** (autorizado por el usuario, commit `0b33c98`): los 23 pines pasaron a
  `opencode/glm-5.3-flash`.
  - Conteo exacto: **22** ocurrencias con comillas (`"model"` de agentes) + **1** dentro del
    prompt del orquestador, en la tabla de model-assignments (`| orchestrator | ... |`), que
    por no estar entre comillas no la agarra un replace por string citado. Verificado:
    `rg -o 'muse-spark' opencode.json | wc -l` → **0**; `rg -o 'opencode/glm-5.3-flash' ...`
    → **23**; `python3 -c "json.load(...)"` → JSON OK, 35 agentes.
  - Elección de modelo: el usuario ofreció "GLM-5.3 flash o deepseek v4.1 flash". El catálogo
    expone `opencode/glm-5.3-flash` **verbatim**, pero de `deepseek-v4.1-flash` solo existe
    `opencode/deepseek-v4.1-flash-free` (la variante sin `-free` no aparece ni con `all:true`).
    Se eligió el que existe verbatim y el que la config de usuario ya usa para subagentes.
  - `small_model` quedó también en `glm-5.3-flash` (reemplazo uniforme, como pidió el usuario).
- **Hallazgo adyacente, NO tocado** (fuera de scope): la config de **usuario**
  (`~/.config/opencode/opencode.json`) tiene el mismo tipo de bug en 3 lugares — líneas 63,
  91 y 300 apuntan a `opencode/deepseek-v4.1-flash`, que el catálogo no expone. Su
  `small_model` es `opencode/beam-free` (sí existe). Requiere decisión aparte del usuario.
- **Riesgo de reincidencia:** los agentes afectados están marcados `__managed_by:
  gentle-ai/sdd`. Un `gentle-ai sync` futuro podría re-pinear el modelo ausente y volver a
  romper la delegación. No se pudo verificar el generador desde acá.

### E2 — Los GATEs L2/L3 del PR van a salir en rojo por fallas PREEXISTENTES
- `scripts/validate-kustomize.sh` → exit 1, `PASS: 133 | FAIL: 8`. Causa raíz de la familia
  `infrastructure/**`: `infrastructure/kustomization.yaml:5` referencia `resources: [sources/]`
  y **`infrastructure/sources/` no existe** ni en el worktree ni en `forgejo/main` (no está
  trackeado ni gitignoreado — existió y se movió).
- `scripts/validate-kubeconform.sh` → exit 1, `FAIL overlays: 3`: `apps/linkding` (schema de
  CNPG rechaza `spec.backup.barmanObjectStore.retentionPolicy`) y
  `infrastructure/controllers/core/security/agent-observer/base` (ClusterRole con `spec`).
- **No es de este cambio**: `git diff --quiet c2dd15f..HEAD -- apps infrastructure clusters`
  → exit 0 (inputs byte-idénticos a la base) y los paths en falla no aparecen en el diff.
  Reproduce igual bajo `mise exec --` (fiel a CI, no es artefacto de `PATH`).
- Consecuencia: `pr-gate.yaml` no es path-scoped, y L2/L3 son GATEs ("fail blocks merge") ⇒
  el PR muestra esos jobs rojos por causas ajenas. `docs/adr` no se toca ⇒ ADR lint N/A.
  **Corrección (revisión de cierre):** NO son "dos jobs". En la corrida vigente (**89**,
  commit `1d26151`) los **seis** jobs están rojos, incluidos los SIGNAL (`Lint signal`,
  `Schema coverage`). El job de lint local pasa (`validate-yaml.sh` exit 0), así que el rojo
  del CI **no** es contenido de GATE sino infraestructura: cada job termina en 0-4 s y no
  ejecuta los scripts (rojo uniforme, corrida tras corrida desde la 6). La equivalencia
  "cero fallas NUEVAS vs baseline" es, por lo tanto, una medición **local** (L1-L3
  reproducen: L1 exit 0 · L2 PASS 133/FAIL 8 · L3 FAIL overlays 3 · inputs byte-idénticos
  por `git diff --quiet`), no algo que el CI respalde.
- **Decisión del usuario (2026-10-18):** el PR se abre **igual**, con los dos GATEs rojos
  documentados. CI y el runner se arreglan en otro worktree; el usuario mergea igual. Bajo la
  doctrina scoped-gate del template alcanza con **cero fallas NUEVAS vs baseline**, que está
  medido: re-corrida de L1–L3 post-edit (después de tocar `opencode.json`) devuelve exactamente
  los mismos resultados que la base (L1 exit 0 · L2 PASS 133/FAIL 8 · L3 mismo FAIL) y
  `apps/infrastructure/clusters` sigue byte-idéntico a `c2dd15f`.
  - Límite honesto: **no** se corrió L2/L3 contra la base para capturar el conteo de baseline
    por separado (no se puede cambiar de rama en este worktree). La equivalencia se sostiene
    sobre `git diff --quiet` de los inputs, que es determinista: los scripts validan
    `apps/`, `infrastructure/` y `clusters/`, y esos árboles no cambiaron un byte.

### D1 — ¿Conviene un login `default` estandarizado? (pregunta del usuario: **NO**)
- Pregunta: "¿deberíamos mejorar el script para usar el nuevo login estandarizado como el
  `default`?". Respuesta: **no**, y hay tres razones medidas.
- **1. No elimina el requisito real.** `local` = `https://localhost:3000`, que solo existe
  mientras vive el port-forward. Medido en el momento de decidir:
  `curl https://localhost:3000/api/healthz` → `000` (caído). Con `local` como default, un
  `tea` pelado pasaría de "cae al mirror de codeberg en silencio" a "connection refused" —
  más honesto, pero **igual de roto**. Lo que hace funcionar el wrapper es el port-forward
  con health-gate, y eso ningún default puede hacerlo.
- **2. `tea` no puede matchear el remote con ese login.** `git remote -v` →
  `forgejo ssh://git@forgejo.athanor.local:2222/forgejo_admin/athanor.git`. Es **SSH**, puerto
  2222; el login es HTTP. El matching de logins de `tea` es por URL HTTP ⇒ jamás va a
  auto-seleccionar `local`; el `--login local` explícito del wrapper es la única vía
  determinista.
- **3. El default es estado de máquina, no del repo.** `tea logins default <Login>` escribe
  en la config de `tea` (que contiene tokens, no se lee) y afecta a **todos** los repos de la
  máquina, incluidos los que viven en codeberg. Un default global para arreglar un repo es
  peor que un flag versionado en el wrapper — que es justo lo que T2 ya entregó.
- Alternativa descartada además: un login apuntando al ClusterIP directo
  (`10.43.122.247:3000`) no sirve como login: el cert wildcard cubre `*.athanor.local`, así
  que necesita SNI + mapeo en `/etc/hosts` (ceremonia con sudo) y la IP puede cambiar
  (ADR-083). Y `:9443` muere con el revert del workaround.
- Conclusión registrada: **el wrapper es la respuesta, no un default**. Se deja `tea` sin
  default a propósito.

### Otros
- **El shell de este entorno es zsh, y zsh NO hace word splitting de una variable sin quotes.**
  `rg ... $FILES` con `FILES="a.md b.md"` pasa **un** argumento (`"a.md b.md"`) y falla; con el
  stderr suprimido, la salida vacía se lee como "sin hallazgos". Costó dos mediciones falsas de
  flags de `tea` y una auditoría de secretos falsamente limpia. Para dividir: `$=VAR` en zsh,
  `xargs`, o parámetros posicionales (`"$@"`). Quedó registrado también en el TIL.
- **Todos los worktrees están atrás de `forgejo/main`**, parados en la `main` local vieja:
  `main` 65, `feat/desec-io` 275, `feat/ntfy` 97, `feat/voice-notes` 244,
  `fix/forgejo-runner-adoption` 30, `fix/openbao-transit` 252. Cada uno de esos PRs mostrará
  las mismas "deleciones fantasma" de trabajo upstream. Preexistente; no lo causó T0.

## Acceptance criteria
- Un agente que solo lee el repo sabe que `athanor` no es un login, que `:443` da 403 por
  `cilium#49297`, y que el camino es `scripts/tea-forgejo.sh`.
- `rg 'http://localhost:3000' docs .opencode .agents AGENTS.md` → 0 hits.
- Cero afirmaciones de que `athanor` sea login existente/default en los archivos tocados.
- Wrapper versionado y probado en vivo; shim de `~/.local/bin` funcionando.
- La regla de credenciales es explícita en `tea-core` (config de `tea` y `Secret` de k8s por
  dereferencia) y todos los ejemplos usan placeholders: auditoría vía `xargs` → 0 tokens
  hex/UUID/base64, 0 valores; sólo 2 menciones de *nombres* de flag.
- Ningún gate existente cambia (L1–L3 idénticos pre y post edit; cero fallas NUEVAS vs
  baseline).
- Fuera del scope autorizado original solo entró `opencode.json`, **autorizado explícitamente
  por el usuario** en esta ronda para desbloquear E1. Todo lo demás sigue sin tocar.
- Push y PR autorizados explícitamente por el usuario en esta ronda; el **merge lo hace el
  usuario**, no el agente. `tea` queda sin login default, por decisión registrada en D1.
