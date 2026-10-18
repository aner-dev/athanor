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
| T2 | **delegada** (1 writer) | Writer trigger: script no trivial (~107 líneas) + preparation trigger: hay que leer y entender el artefacto probado antes de portarlo. Un writer, foreground. |
| T3+T4 | **delegada** (1 writer) | Preparation trigger (leer ambos archivos normativos completos) + writer trigger (2 archivos no triviales que deben quedar consistentes entre sí). Un writer, secuencial. |
| T5+T6 | **delegada** (1 writer) | Writer trigger (4 archivos, aunque los edits sean chicos) + los 3 gotchas del TIL necesitan comprensión del wrapper ya portado. Un writer, secuencial. |

Regla transversal: **un writer por vez** en el worktree; workers per-action (checks nativos)
son fresh y no cambian la ruta. El coordinador sintetiza y valida releyendo cada artefacto.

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
- [ ] T1 — Tracker + mirror Engram (`odd/tea-forgejo-access/tasks`, scope project). Commit
  del tracker solo.
- [ ] T2 — `scripts/tea-forgejo.sh` versionado + shim en `~/.local/bin`. Checks: `bash -n`,
  `shellcheck`, `pulls list --limit 1 -o simple`.
- [ ] T3 — `tea-core` sin login `athanor`; tabla real + decision gate al wrapper.
- [ ] T4 — `tea-agent-skills.md` §2 real + sección de acceso con `:443` caído + tradeoff
  ClusterIP vs `:9443`.
- [ ] T5 — Ángulo agente en la guía del gateway (sin duplicar F3) + línea en
  `tea-pr-workflow`.
- [ ] T6 — TIL con los 3 gotchas + fila en el índice.

## Verification before reporting
- Greps de aceptación en verde (0 hits de `http://localhost:3000`).
- `bash -n` + `shellcheck` + ejecución viva del wrapper.
- L1–L3 verdes.
- `git status --porcelain` solo archivos autorizados.
- Un work-unit commit convencional por task, sin atribución de IA.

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
- 2026-10-18 (T1, ruta: inline): tracker redactado. Mirror Engram pendiente de confirmar.

## Hallazgos laterales (fuera de scope, no autorizados)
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
