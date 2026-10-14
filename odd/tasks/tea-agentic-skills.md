# Tea Agentic Skills — Deep Integration — ODD Task Tracker

## Objective
Integrar `tea` CLI como capacidad agéntica de primera clase: skills thin house que enseñen a los agents a gestionar Forgejo (issues, PRs, labels, milestones, releases, actions) con login/XDG/remoto correctos, sin flags alucinados, y bindeado al workflow PR-template + branch-naming del repo.

## Problem
`tea` es el closure canónico del repo (PRs, `tea pr list` como gate) pero no hay estándar agéntico: selección de login (`athanor` default vs `local` vs `codeberg`) no documentada, footgun XDG del sandbox no cubierto por ningún skill, enforcement `--description-file` vive solo en conventions sueltas, `tea` no está pineado en `mise.toml`, y los skills upstream candidatos no conocen Forgejo-canonical ni las reglas de este repo.

## Why
Sin esto cada agent improvisa flags (`tea pr` vs `tea pulls`), apunta al login equivocado, o pierde el template del PR. Estandarizar una vez sobre el precedente `flux-agent-skills` (vendored + digest) y el ethos `secrets-ops-skills` (thin house, upstream como read-once) evita drift y leaks.

## User decisions (autorizadas por el usuario 2026-10-14)
- **A — Forma:** thin house skills en `.opencode/skills/` (2 skills: `tea-core` + `tea-pr-workflow`), upstream `deevus/tea-skills` y `pkulik0/gitea-skill` como fuente read-once con atribución, NO vendored ejecutable en el loop.
- **B — Cobertura:** issues + PRs + labels + milestones en T3; releases + `tea actions` logs + `tea api` crudo en T5 solo si el evidence-pack prueba flags contra `tea 0.16.0` local. Wiki/SSH-keys/webhooks/time-tracking quedan OUT salvo que el usuario los pida.
- **C — Pin:** `tea` pineado en `mise.toml` con pin exacto; si no es pineable vía mise/aqua STOP y se reporta.
- **D — Remoto:** `forgejo` canónico para push/PRs; `github`/`github-backup`/`origin` (codeberg) son mirrors, nunca destino de feature work.

## Evidence baseline (explore read-only 2026-10-14, árbol en `main`)
- `tea 0.16.0` (golang 1.27.1). Logins: `athanor` (default, forgejo.athanor.local), `local` (localhost:3000), `codeberg` (codeberg.org). Footgun XDG confirmado en memoria: sandbox Opencode ve cero logins sin `XDG_CONFIG_HOME=/home/aner/.config`.
- Upstream: `deevus/tea-skills` (104 commits, 17 skills focused: issues×7, pulls×5, milestones×2, labels×2 + acciones Python para gaps API, MIT); `pkulik0/gitea-skill` (monolítico `skills/gitea/`, 12 dominios incl. releases/actions/wiki/keys/webhooks, testeado tea 0.15.1, declara Opencode); `rondoflow` + directorios = thin wrappers, solo referencia.
- House shape: `.opencode/skills/namespace-contract/SKILL.md:1-11` manda frontmatter `name/description Trigger/license/metadata` + secciones Activation/Hard Rules/Decision Gates/Execution Steps/Output Contract/References. 9 skills actuales, cero de `tea`.
- Enforcement existente: `docs/conventions/forgejo-pr-body.md:3` + `.forgejo/PULL_REQUEST_TEMPLATE.md:37` (MUST `--description-file`); `docs/conventions/branch-worktree-naming.md:35` (closure vía `tea` PR); `odd/tasks/chore-pr-gate.md:52`; `docs/rotation-debt-2026-10-10.md:9` (leak de tokens tea por `grep` — doctrine de redacción obligatoria).
- `mise.toml:12-52` sin `tea` (sí `forgejo-cli 0.6.0`). Remotos: `forgejo ssh://git@forgejo.athanor.local:2222/...` canónico, `@{u}=forgejo/main`. `docs/conventions/update-strategy.md:10` (rebase private / merge shared, pre-check `git rev-parse @{u}`).
- Scout delegado falló (modelo caído) → fallback inline registrado; cero writes en el explore.

## Scope
- T0: verify inputs (tea version, logins, XDG, Forgejo reachability, shape house, `@{u}`).
- T1: evidence-pack read-only (comparativa deevus vs pkulik0, flag audit contra `tea 0.16.0` real, footprint, pineabilidad mise, gaps Forgejo-vs-Gitea).
- T2: pin `tea` (+ `python3` si hace falta para acciones de referencia) en `mise.toml` + lock.
- T3: dos thin house skills (`tea-core`: login/XDG/remoto/api; `tea-pr-workflow`: create/list/review/merge con template) con cada comando citado a evidencia local.
- T4: estándar XDG + selección `--login` + `forgejo` canónico (incl. regla update-strategy + redacción de tokens).
- T5: cobertura extendida (releases, `tea actions` logs, `tea api` con `jq`) solo si T1 la prueba; si no, se recorta con razón.
- T6: guía operativa `docs/guides/tea-agent-skills.md` (re-ejecutar verificación, re-pinear, troubleshooting login/XDG).

## Non-Goals (explícitamente FUERA)
- Ningún cambio de gate: kubeconform sigue autoritativo; skills son señal/guía, nunca gate.
- Ningún cambio CI (Forgejo Actions untouched), ningún bump de tools existentes fuera de T2, ningún cambio de secretos, ningún rediseño de harnesses `validate-*.sh`.
- Ningún vendored ejecutable third-party en el loop (ethos `secrets-ops-skills`); upstream es fuente read-once con atribución.
- Wiki/SSH-keys/webhooks/time-tracking/org-labels salvo decisión explícita del usuario en T1.
- Ningún push/PR contra `github`/`github-backup`/`origin`; ningún rebase de `main`; ningún force-push sin autorización per-case.

## Base (locked)
- Rama de trabajo: `feat/tea-agentic-skills` (creada, en uso; sin upstream → private, `git rev-parse @{u}` falla: `no upstream configured`). Regla private → rebase permitido; no se hizo ningún rebase/merge en T1–T2.
- Base HEAD al redactar: `af0e2e4` (main, merge PR #22). Merge-base == HEAD, sin divergencia.
- Regla: no merge/sync de ramas mid-task. No switch/remove de worktrees por el agent.

## Authorized scope (este task no toca nada más sin preguntar)
- `odd/tasks/tea-agentic-skills.md` (este tracker)
- `.opencode/skills/tea-core/` + `.opencode/skills/tea-pr-workflow/` (T3, thin house — cada archivo con citas de evidencia)
- `mise.toml`, `mise.lock` (T2, solo pin `tea` + deps mínimas)
- `docs/guides/tea-agent-skills.md` + ajustes mínimos a `docs/conventions/forgejo-pr-body.md` si T4 lo exige (T4/T6, docs)
- Todo lo demás es READ-ONLY.

## Delegation mandate (full coordinator + scouts en implementación)
La implementación toca 4+ áreas (skills, `mise.toml`, conventions/docs, Forgejo/remotos) → delegación total obligatoria por task de implementación:
- El coordinador NO edita nada antes de que los scouts paralelos devuelvan evidencia `archivo:línea` (hard gate: cero edits del coordinador pre-evidencia).
- Los scouts devuelven evidencia solamente; el coordinador sintetiza y decide.
- Un writer por vez en el worktree; workers per-action (tests/validaciones) son fresh y no cambian la ruta.
- Excepción: este tracker se redacta y commitea directo (single-file conventional commit, sin push) — es artefacto de tracking, no implementación.

## Constraints (de AGENTS.md, mandatorios)
- Inspeccionar antes de mutar. Quedarse dentro del worktree asignado; nunca `wt switch/merge/remove` ni `git worktree`.
- Git integration gate: `no-upstream/private → rebase` permitido; `pushed/shared/main → merge` only. Antes de CUALQUIER rebase/merge/force-push declarar "private" o "shared", mostrar `git rev-parse @{u}` como evidencia y citar la regla. Sin evidencia no hay operación.
- Remotos: `forgejo` canónico para push y `tea` PRs. `github`, `github-backup`, `origin` son mirrors — nunca push de feature ni PRs contra ellos.
- Preguntar antes de operaciones destructivas. Jamás imprimir valores de secretos; jamás leer `*secret*`/`*credential*`/`*key*`, `.sops.yaml`, `.teller.yaml`. Tokens `tea` solo por nombre de login, nunca por valor (precedente `rotation-debt-2026-10-10.md:9`).
- Commits convencionales, sin atribución AI. Labels SSOT Kustomization (ADR-045). Cilium matchLabels con prefijo namespace (ADR-040). Taxonomía 4-bucket (ADR-047). Pathing ADR-007.
- Toda tool nueva DEBE ser pineable en mise o STOP.

## TDD mode (resolved)
- Resuelto: DISABLED. Fuente: sin runner aplicable (skills son Markdown + CLI; mismo criterio que `flux-agent-skills`).
- Runner: ninguno. Verificación vía checks de repo + prueba viva de cada comando `tea` citado (solo lectura salvo PR de prueba si el usuario lo autoriza).
- Reenviar modo + fuente + runner en cada delegación de implementación.

## Applicable checks (por task + repo)
- `mise install --locked` verde (o falla global-only preexistente documentada).
- `git status --porcelain` muestra solo archivos autorizados.
- Skills cargan (spot-check en una sesión cada uno); cada comando `tea` del skill ejecutado al menos una vez en modo lectura contra el backend real con evidencia pegada.
- Overlays tocados (si aplica): `kustomize build` + `kubeconform -strict`; `scripts/check-adr.sh` PASS si se tocó `docs/adr/**`.
- Heurística ~400 líneas autoradas por task ODD es solo planning (adiciones + borrados); nunca cap, stop, split trigger ni RDD trigger. Sin gaming de líneas.

## Delivery strategy
- Estrategia: `ask-on-risk` (default). Forecast: tracker + `mise.toml`/lock + 2 skills thin + guía — muy por debajo de 400 líneas autoradas; forma single-PR esperada.
- Push, PR y merge son decisiones del usuario bajo política ordinaria del repo.

## Execution model
- RDD: según switch del usuario (`gentle-ai review mode status` es read-only). Writer reporta `<comando>: <resultado observado>`; review nativo es el check independiente.
- Un writer por vez; sin writers paralelos.

## Checklist
- [x] T0 — Verify inputs: `tea --version`, `tea logins list` (con XDG correcto), `git rev-parse @{u}`, shape house confirmado, Forgejo alcanzable. Cero writes.
- [x] T1 — Evidence-pack read-only: comparativa deevus vs pkulik0, flag audit vs `tea 0.16.0`, pineabilidad mise, gaps Forgejo. Decisiones A–D autorizadas por el usuario (2026-10-14).
- [x] T2 — Pin `tea` en `mise.toml` + `mise.lock` (`mise install --locked` verde). Un work-unit commit.
- [x] T3 — Dos thin house skills con citas de evidencia. Un work-unit commit por skill (2026-10-14: tea-core + tea-pr-workflow, 214 líneas).
- [x] T4 — Estándar XDG/login/remoto + redacción (docs mínimos). Commit docs. (2026-10-14: núcleo normativo en `docs/guides/tea-agent-skills.md`, runbook operativo queda para T6.)
- [x] T5 — Cobertura extendida (releases/actions/api) o recorte justificado. Commit. (2026-10-14: aprobada con evidencia; releases + actions-logs + api/jq en `tea-core`, sin recorte.)
- [x] T6 — Guía `docs/guides/tea-agent-skills.md` (verificar digest/pin, troubleshooting). Commit docs. (2026-10-14: runbook operativo agregado y ejecutado en vivo — cadena `-h` ALL PASS, `mise install --locked` verde.)

## Verification before reporting
- `mise install --locked` verde.
- Cada skill carga y cada comando citado tiene evidencia de ejecución lectura.
- `git status --porcelain` solo archivos autorizados.
- Commits granulares por work-unit; docs/config/lock nunca mezclados con skills salvo thin justificado.

## Rollback
- Skills: `git checkout -- .opencode/skills/tea-core .opencode/skills/tea-pr-workflow`.
- Pin: `git checkout -- mise.toml mise.lock`.
- Docs: `git checkout -- docs/guides/tea-agent-skills.md docs/conventions/forgejo-pr-body.md`.
- Tracker: `git checkout -- odd/tasks/tea-agentic-skills.md`.

## Progress
- 2026-10-14: tracker redactado con scope expandido (explore inline por caída del scout delegado). Base `af0e2e4`. Next: commit single-file + autorización decisiones A–D + T0 en worktree `feat/tea-agentic-skills` (humano crea el worktree).
- 2026-10-14 (T0+T1, ruta: inline por orden explícita del usuario tras fallo del orquestador en fan-out x3 — fallback registrado): `tea 0.16.0` + logins (`athanor` default, `local`, `codeberg`) verificados con `XDG_CONFIG_HOME=/home/aner/.config`; flag audit completo (`--description-file` real en issues/pulls create/edit; nested help exige plural — `tea issue create --help` → `Error: No help topic`; ejemplos del blog Gitea con `tea issues comment 42` / `review --approve` NO existen en este `tea`); deevus = plantilla T3, pkulik0 = referencia T5; pin vía `aqua:gitea.com/gitea/tea` (registry.yaml upstream verificado). Evidencia en `/tmp/t1-tea/` (31 archivos). Decisiones A–D autorizadas por el usuario; correction: singular aliases do resolve help (verified live); plural stays canonical for scripts.
- 2026-10-14 (T2, ruta: inline — 1 archivo mecánico + lock generado, writer trigger no disparado; TDD DISABLED sin runner): pin `"aqua:gitea.com/gitea/tea" = "0.16.0"` en `mise.toml:30` (commit `aba2c27`); `mise install` OK (aqua resuelve el tag `v0.16.0` solo; warnings `repo_owner` benignos); `mise which tea` → mise-managed; `mise install --locked` verde (103/103). Nota: `mise` bajo sandbox exige `XDG_CONFIG_HOME=/home/aner/.config` o falla el template `read_file` del age key (preexistente, no causado por T2). RDD off (clone-local) → sin ceremonia de review. Mirror Engram `odd/tea-agentic-skills/tasks` PENDING (sandbox: `ambiguous_project`, getwd roto, sin lista para elegir — reintentar cuando Engram esté sano).
- 2026-10-14 (T3, ruta: delegated direct — writer trigger: 2 archivos no triviales; 1 writer `general` foreground, sin subagents en cascada; TDD DISABLED): `.opencode/skills/tea-core/SKILL.md` (104 líneas) + `.opencode/skills/tea-pr-workflow/SKILL.md` (109 líneas), forma house espejada de `namespace-contract` + `repository-lookup`, artefactos en inglés, cero secretos, atribución read-once deevus/pkulik0. Verificación: writer ejecutó `--help`/`-h` de cada subcomando citado (todos los flags existen, cero inventos) + `git status` limpio salvo los 2 archivos; padre releyó ambos archivos, retocó 2 líneas (ejemplo `--repo` a placeholder; plural obligatorio solo para help, `pr`/`pull` ejecutan como alias) y re-ejecutó `pulls create -h` como spot check (PASS). Assess nativo: `medium`/`under_budget`, `review_due:false` → writer self-verification basta (modelo full), sin verifier independiente; RDD off → sin review. Hallazgo: login `athanor` devuelve 403 en `/api/v1/user` (token caído en sandbox) mientras `codeberg` valida OK — por eso los `list` vivos no devuelven filas. Pendiente honesto: filas de `list` en vivo + ejecución de create/edit/merge (mutación, requiere token válido y autorización). Commits: un work-unit commit por skill.
- 2026-10-14 (T4, ruta: inline — 1 archivo nuevo mecánico, contenido ya probado en T1/T3; TDD DISABLED): núcleo normativo `docs/guides/tea-agent-skills.md` (58 líneas, en inglés como el árbol `docs/`, commit docs) con XDG obligatorio + tabla de logins + `forgejo` canónico + redacción de tokens; runbook operativo (re-verificación, re-pin, troubleshooting) queda para T6. Sin cambios a `forgejo-pr-body.md` (no hizo falta).
- 2026-10-14 (T5, ruta: inline — extensión de 1 archivo existente, flags probados contra `tea 0.16.0` en vivo; TDD DISABLED): `tea-core` suma pasos 7–9 + 2 filas de gates (releases create/assets, actions runs list/view/logs/delete, api+jq con `jq` pineado en `mise.toml`); sin recorte porque T1 probó los tres dominios. Verificación: `-h` en vivo de `releases create`, `releases assets`, `actions runs`, `runs list`, `runs logs` (todos los flags citados existen). Pendiente honesto heredado: ejecución en vivo contra backend (login `athanor` 403 en sandbox). Commit de skill + commit de tracker.
- 2026-10-14 (T6, ruta: inline — 1 archivo docs, contenido ya probado; TDD DISABLED): runbook operativo en `docs/guides/tea-agent-skills.md` (re-verificación install/coverage, re-pin con digest via `mise.lock`, troubleshooting con 6 síntomas) ejecutado en vivo: cadena `-h` de 9 subcomandos ALL PASS + `mise install --locked` verde (103/103). Feature completa T0–T6; mirror Engram sigue PENDING. Next: decisión del usuario (push a `forgejo`, PR con template vía `--description-file`).

## Follow-ups (scope nuevo, sin autorizar — lookupeables)
- Wiki/keys/webhooks/time-tracking si el uso real lo pide.
- Acciones Python bundladas tipo deevus para gaps API Forgejo (solo si `tea api` no alcanza).

## Acceptance criteria
- T0 clasifica inputs con citas archivo:línea; cero inventos.
- T1 deja decisiones A–D autorizadas con evidencia de flag audit.
- T2 deja `tea` resoluble desde el repo (`mise which tea`).
- T3: ambos skills cargan, cero flags alucinados, cero valores de secretos.
- T4/T6 dejan estándar XDG/login/remoto + guía operativa.
- Ningún gate existente cambia; ningún push/PR fuera de `forgejo`.
