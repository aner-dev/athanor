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
- `AGENTS.md` NO se toca: sus reglas son durables, esto es un workaround temporal.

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
- No se toca `AGENTS.md` (reglas durables, no workarounds temporales).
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
- Push, PR y merge son decisiones del usuario bajo política ordinaria del repo.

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

## Hallazgos laterales (fuera de scope, no autorizados)
### E1 — La delegación entera del repo está muerta (bloquea la ruta ODD, no el entregable)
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
- Fix de una línea, pero **fuera del scope autorizado** ⇒ no se tocó. Requiere decisión del
  usuario.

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
  el PR mostrara esos dos jobs rojos por causas ajenas. `docs/adr` no se toca ⇒ ADR lint N/A.
  El job de lint (yamllint/kube-linter) es SIGNAL: `validate-yaml.sh` terminó exit 0.
- Fuera de scope ⇒ no se tocó. Requiere decisión del usuario (¿se arregla antes del PR, o se
  abre con los GATEs rojos documentados?).

### Otros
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
- Ningún gate existente cambia; ningún push/PR/merge; nada fuera del scope autorizado.
