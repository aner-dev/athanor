# gh-cli-zero-popups-2 — cero pop-ups de KeePassXC para `gh` en agentes

Status: Active. Date: 2026-11-22. Lane: `/home/aner/workspaces/homelab.fix-gh-cli-zero-popups-2`, branch `fix/gh-cli-zero-popups-2` desde `forgejo/main 8bf9c04cd`.
Objetivo: cerrar las superficies que esquivan el harness `gh` (ya mergeado en PR #655), cubrir los skills globales instalados y agregar fallo cerrado para que ningún agente vuelva a pedir un Allow de KeePassXC por comando `gh`.
Test runner: `tests/scripts/test-agent-credential-surface.sh`, `~/sysadmin/scripts/agent-bash-guard.sh --selftest`, suites offline existentes y verificación independiente con prueba en vivo de pop-ups.

## Specs

- S1 (pedido original, verbatim): "para resolver el problema que te voy a mencionar pero aún así increíblemente sigue pasando y es que cada vez que los agentes tienen que usar gh c li me sale un pop up de equipa sexy lo que no tendría que suceder ya que intenté rediseñar en los anteriores work trees el secret management standard para que hagan lookup del gh token y todos esos pt necesarios para comandear desde open bau y que solo haga un pop up de open bau root token y que eso lo desbloquee durante 6 horas así que investiga deply tanto el HNCMD agentic skills el harness documentation y standards para planificar el odd que finalmente arregle esto y que nunca más me pidan un pop-up de kipas para usar un gh pAT"
- S2 (alcance elegido, verbatim): "Todo + fallo cerrado" — "Repo, skills globales (~/.config/opencode), guard de regresión y un mecanismo que impida el `gh` bare en sesiones de agente. Es la única opción que realmente promete 'nunca más'."
- S3 (invariante heredada, `docs/conventions/host-credential-standard.md:22-25`, verbatim): "> el unico keepassxc pop-up DEBE ser siempre el 'openbao root token'. Si\n> PERMITO y ACEPTO, yo como dev manualmente, ese pop-up, el agente debe hacer\n> el lookup del token, sea cual sea (gt, gh, tea, etc), desde 'bao'/openbao\n> directamente."
- S4 (autorización de ejecución, verbatim): "Ok, me parece perfecto. Ejecuta todo ese plan de punta a punta y hacer énfasis en la documentación. E incluso un Doc Steel, ya que tenemos que aprender porque a pesar de que ya ejecuté esto tres o cuatro veces, en cuatro sesiones y mucho WorkTree separados, el issue de GH siendo popapeado desde equipas se mantuvo durante ese tiempo. Hay que aprender. Pero sí, ejecuta todo."

## Tasks

- T1 (S1-S4) — RED: suite de superficie + casos nuevos del selftest del guard; la rama actual debe fallar — route: inline — commit: pendiente
- T2 (S1,S3,S4) — Repo: AGENTS.md S12, skills y estándares sin ejemplos que esquiven el harness — route: inline — commit: pendiente
- T3 (S1,S2,S4) — Skills globales instalados (~/.config/opencode/skills) con ejemplos harness-only — route: inline bajo grant scoped — commit: fuera de repo, evidenciado acá
- T4 (S1-S4) — Fallo cerrado en `~/sysadmin/scripts/agent-bash-guard.sh` + doc + selftest — route: inline bajo grant scoped — commit: repo sysadmin
- T5 (S1,S4) — Doctor de worktrees stale (`scripts/check-agent-credential-surface.sh --all-worktrees`) + tarea mise — route: inline — commit: pendiente
- T6 (S1,S4) — Doc Steel: postmortem de recurrencia + TIL + índice + promoción a doctrina de aprendizaje — route: inline — commit: pendiente
- T7 (S1-S4) — Verificación: verifier independiente + suites + prueba en vivo de pop-ups — route: delegado — commit: n/a
- T8 (S1-S4) — Gates, commits firmados por slice, push y PR a forgejo (sin merge) — route: inline — commit: pendiente

## Log

- L1 (S4, original de esta ejecución): "Ok, me parece perfecto. Ejecuta todo ese plan de punta a punta y hacer énfasis en la documentación. E incluso un Doc Steel, ya que tenemos que aprender porque a pesar de que ya ejecuté esto tres o cuatro veces, en cuatro sesiones y mucho WorkTree separados, el issue de GH siendo popapeado desde equipas se mantuvo durante ese tiempo. Hay que aprender. Pero sí, ejecuta todo."
- L2 (plan presentado y aprobado): Lane `fix/gh-cli-zero-popups-2`, ocho tareas, alcance "Todo + fallo cerrado"; PR #655 ya mergeado (`aafbc0816`, commit `b29015c51`); `scripts/gh-harness.sh` idéntico entre checkout y forgejo/main.
- L3 (evidencia de raíz): checkout principal `38146a2f` sin S12; skills globales con `gh` bare en `issue-creation/SKILL.md:72,135,210-222`, `branch-pr/SKILL.md:198-201`, `chained-pr/references/chaining-details.md:89-91`, `cognitive-doc-design/SKILL.md:80`, `comment-writer/SKILL.md:73`; sesiones 2026-11-19T13:30 y 2026-11-21T14:09 ejecutaron `gh auth status`, `gh api`, `gh repo create` y `gh auth token`; `docs/conventions/host-credential-standard.md:129` aún recomienda `gh auth status`.
- L4 (fallo de red): `git fetch forgejo` → `ssh: connect to host 192.168.100.243 port 2222: No route to host`. Base usada: ref local `forgejo/main 8bf9c04cd`, verificada por ancestry al crear la rama. Push/PR se intenta una sola vez en T8; si la red sigue caída se reporta como pendiente, sin retry automático.
- L5 (grant fuera de repo): el usuario aprobó el alcance que nombra `~/.config/opencode/skills` y el mecanismo de fallo cerrado. Paths exactos: `~/.config/opencode/skills/{issue-creation,branch-pr,chained-pr,cognitive-doc-design,comment-writer}`, `~/sysadmin/scripts/agent-bash-guard.sh`, `~/sysadmin/docs/conventions/agent-bash-guard.md` y `~/.local/bin/agent-guard/{bash,sh}` (sin tocar el último par). Preservación: solo se editan líneas de ejemplos y el regex; rollback: `git -C ~/sysadmin checkout -- <archivos>` y restaurar copias de los skills desde el backup que se toma antes de editar. Ningún valor secreto transitó ni se va a transitar.
