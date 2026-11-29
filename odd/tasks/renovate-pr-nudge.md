# renovate-pr-nudge — watcher de PRs chore/renovate-* + receta de triage batch

Objetivo: nadie mira la UI; un watcher semanal avisa cuando hay PRs de RenovateBot verdes esperando arming, y la guía operadora define la sesión batch que los arma sin clicks (`gt pr merge --auto`).
Parent track: odd/tasks/renovate-repair.md (Status: open). Branch `fix/renovate-pr-nudge` desde `forgejo/main`.

## Specs

- **S1** Pedido usuario verbatim: "Ya no mergeo manualmente los PR. ... ¿cómo podemos integrar el mergeo de todos los PR de RenovateBot? Deberíamos setapear alguna alerts pipeline."
- **S2** Hábito propuesto usuario verbatim: "simplemente yo tener como hábito cada algunos días abrir una sesión y decirle al agente de gentle-shell: 'che hay PRs de RenovateBot para mergear, hacelo.' así?"
- **S3** Orden usuario verbatim: "si, armalo, hace falta esperar al watcher o podes ejeuctarlo ahora? pero analizalo criticamente y thoroughly la implemetnacion"
- **S4** Mecanismo de arming verificado (no asumido): `gt pr merge --auto` = "Merge once the required checks succeed" (`gt pr merge --help`). La sesión triage arma patch verdes; Forgejo mergea al verdear. `--match-head-commit` NO combina con `--auto` (mismo help): armar solo con CI verde + diff revisado.
- **S5** Límites honestos del watcher: no clasifica lanes patch/minor/major (lo hace la sesión con el skill `renovate`); "unarmed" no se detecta (un armado se mergea solo y desaparece de la lista — self-limiting); necesita `BAO_TOKEN` (cron lo obtiene vía `eval "$(mise run bao:auth)"`: cero diálogo con child/machine-DB vivos, exit 2 accionable si expiró).
- **S6** Estándar: `docs/conventions/watcher-scripts.md` (report-only, --cron quiet, state file, NTFY_URL mandatorio, exits 0/2, sink externo ntfy.sh, un topic por fuente,cron semanal lunes 11:00); referencia `scripts/check-runner-path.sh`; test stubbed sin dependencia live.
- **S7** Restricciones: report-only siempre (el watcher nunca mergea/arma); tópico externo minteable por agente (ruling 2026-11-27), suscripción en dispositivo + instalación cron humanas; Conventional Commits + `-S -s`; base `forgejo/main` + base-integrity.

## Tasks

- T1 (S6) `scripts/check-renovate-prs.sh`: lista open `chore/renovate-*`, checks por PR, actionable = verde total; state file con transición; exits 0/2. Route: inline. Commit: work-unit 1 con T2–T4.
- T2 (S6) `scripts/cron/renovate-prs.cron` + topic runtime minteado (solo status-code verify) + mise task `check:renovate-prs`. Route: inline. Commit: con T1.
- T3 (S2,S4) Receta batch en `renovate-operator-guide.md` (Triaging): list → checks → arm patch con `--auto`, minor/major a mano. Route: inline. Commit: con T1.
- T4 (S6) Test stubbed (fake `mise` en PATH + `STATE_FILE` temp): verde→silencio, nuevo→un push, rerun→silencio, vault muerta→exit 2. Route: inline. Commit: n/a (evidencia en Log).
- T5 (S7) PR + CI verde; merge solo con token explícito (no incluido en S3). Route: inline. Commit: n/a.

## Log

- L1 (2026-11-29, usuario verbatim): "ok, entonces, todo lo de renovate-esta done?"
- L2 (2026-11-29, usuario verbatim): "Ya no mergeo manualmente los PR. Tengo muchas sesiones en paralelo si en Agentic Programming Moderna ya no se va la UI para mergear el PR a menos que sea un cambio de no sé más de mil líneas de código o 2000. Entonces, ¿cómo podemos integrar el mergeo de todos los PR de RenovateBot? Deberíamos setapear alguna alerts pipeline. Y simplemente yo tener como hábito cada algunos días abrir una sesión y decirle al agente de gentle-shell: 'che hay PRs de RenovateBot para mergear, hacelo.' así? o incluso debería pasar en background automáticamente?"
- L3 (2026-11-29, usuario verbatim S3): orden de armar ahora + análisis crítico.
- L4 (decision): NO a merge 100% automático en background (un minor/major camuflado mergeándose solo es el riesgo que T3 existe para evitar); SÍ a watcher semanal + sesión batch que arma patch verdes con `--auto`.
- L5 (evidence, 2026-11-29): stubbed test green — fake `mise`+`curl` on PATH, temp STATE_FILE: (1) no bot PRs → OK silent exit 0; (2) new green bot PR → one ntfy push exit 0; (3) rerun → silent, no second push; (4) vault dead → exit 2 accionable; (5) pending-only → silent backlog, no push. Topic minteado runtime (`renovate-prs.env`, 0600, probe HTTP 200 por status-code). PR #1107.
- T6 (ocr, #1107) Fix round: positive checks proof (total>0 && all success), notify-before-persist, exit-aware list query, flock, branch-column anchor + RENOVATE_PRS_BRANCH rename, empty-state consistency. Route: inline. Commit: work-unit 2.
- L6 (evidence, 2026-11-29): ocr-bot review (7 findings, 3 medium + 1 high + 2 low routed) — all adopted: high (zero-matches-as-green) validated against live `cat -A` (`^I` tabs confirmed) then fixed with positive proof; comm/sort -n misalignment fixed with sort -u; push-before-persist reordered; empty-list exit-status split; flock added. Stubbed suite 18/18 (anchor, running-state backlog, zero-rows exit 2, push-fail retry, comm 2/10-vs-3/10, vault dead) + live run OK exit 0.
