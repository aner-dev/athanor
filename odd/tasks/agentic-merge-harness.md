# Agentic merge harness — human approves by voice, agent merges by CLI

Status: Closed
Lane: ../homelab.feat-agentic-merge-harness
Branch: feat/agentic-merge-harness
Base: forgejo/main (9ceff413)

## Specs

- **S1** (user, verbatim): "dale, me parece perfecto, pero el 'human step' NO debe significar YO yendo a UI, sino yo diciendo 'mergeá, apruebo', y que el agente mergee through CLI independeintemente del riesgo. Asegura eso y arranca con toda la implementacion en un worktree nuevo"
- **S2** (user, verbatim): "todos los 'human step' son harness viejo creados por un agente cunado EMPECE a usar gentle-shell y que nunca analicé, asi que claramente necesita un big refactor!"
- **S3** (user, verbatim): "quiero que el harness sea muy agentic-based, el 'human step UI merge' no tiene NADA de sentido y es 100% objetivamente negativo"
- **S4** (user, original intent, verbatim): "O (importantisimo!), si NO hay nada con lo que seguir, que me tire el 'mem_session_summary' de engram y/o una explicacion didactica y sintetizada human oriented de sus cambios de su worktree. Y que si yo lo apruebo diciendo 'limpia', que haga 'wt remove & wt state marker clear & git push forgejo --delete' y todas las operaciones de 'clean' de las branches y worktrees."
- **S5** (contract, derived from S1): `human step` means the human's voice/chat approval token (`mergeá`, `apruebo`, `limpia`). It never means the human clicking in the Forgejo UI. Execution is always the agent through CLI (`gt pr merge`, `wt remove`, `wt config state marker clear`, `git push forgejo --delete`). Risk tier changes which gates and evidence are required, never who executes the merge.
- **S6** (inherited constraints): `forgejo` canonical; `scripts/check-base-integrity.sh --base forgejo/main --all` before push; signed commits + `Signed-off-by`, no AI trailers; secrets named never printed; `Risk:` per task.

## Tasks

| ID | Spec | Route | Status |
|----|------|-------|--------|
| T1 | S2,S3 | inline (inventario human steps con evidencia file:line) | done — ver Log L4 |
| T2 | S1,S5 | inline (reescribir `branch-worktree-naming.md` closure + `worktree-workflow.md` checklist + `pr-standard.md`: approval token + CLI execution) | done — ver Evidence |
| T3 | S4 | inline (documentar close-out `mem_session_summary` + resumen didáctico + `limpia` como autorización scopada por lane) | done — `worktree-workflow.md` paso 10 |
| T4 | S5,S6 | inline (push + PR piloto de este slice, `check-base-integrity --all`, sin auto-merge armado en este PR) | done — PR #480, `check-base-integrity --all` PASS, firma G+G |
| T5 | S5 | inline (alinear `worktree-lifecycle/SKILL.md` a doctrina agentic + nota superseded en `branch-worktree-naming.md` + portabilizar `Lane:`) | done — ver Evidence |
| T6 | S5 | inline (review fresco PR #480: alinear `AGENTS.md` Worktrees/Markers/Remotes a token + CLI, sin UI) | done — ver Evidence T6 |
| T7 | S4 | inline (flip Post-merge pending→done con evidencia observada + Status Closed + retiro del lane muerto) | done — ver Evidence |

## Log

- **L1** (user, verbatim): "estoy implementando feat/testign-harness, y la idea que te vengo a presentar esta relacionada, es harness y workflow general tambien. Tengo +10 worktrees esperando merge del PR, y siempre despues de eso sigue un post-merge y quiza otro PR o el fin de la session. Y suelo escalar a una cantidad tal, que es inmanejable en paralelo, lo que ralentiza mi trabajo, ya que el merge en UI manual es cumbersome e innecesario! no da ningun control, solo es añadir un workload a mi como DEV manual y que gasta tiempo innecesario, sin ninguna ventaja funcional. entonces, ya que estoy añadiendo testing, podemos hacer el rationale de la harness implementation para un auto-merge pure through CLI? Antes del PR, el nuevo testing harness asegura que el code esta testeado, y la CI es otra 'quality baseline' que se aplica; si ella tambien da verde, que el agente auto-mergee el code through CLI y que siga con lo que sigue! O (importantisimo!), si NO hay nada con lo que seguir, que me tire el 'mem_session_summary' de engram y/o una explicacion didactica y sintetizada human oriented de los cambios de su worktree. Y que si yo lo apruebo diciendo 'limpia', que haga 'wt remove & wt state marker clear & git push forgejo --delete' y todas las operaciones de 'clean' de las branches y worktrees."
- **L2** (user, verbatim): "te parece correcta la idea? que plan propones para la implementacion mecanica en el cluster de este high-level intent de workflow y estandar?"
- **L3** (user, verbatim): "todos los 'human step' son harness viejo creados por un agente cunado EMPECE a usar gentle-shell y que nunca analicé, asi que claramente necesita un big refactor! dado esto, cambia tu plan mecanico? quiero que el harness sea muy agentic-based, el 'human step UI merge' no tiene NADA de sentido y es 100% objetivamente negativo"
- **L4** (agent 2026-11-14): inventario human steps — `branch-worktree-naming.md` Worktree rules ("Push and PR creation are the agent's under the authorized session; `wt merge` and `wt remove` stay human", "the merge does not — it stays human"); `worktree-workflow.md` checklist pasos 8-9-11 (merge/sync/retire como humano); `.agents/skills/worktree-lifecycle/SKILL.md` Invariants ("Plumbing is the agent's; decisions are the human's", "merging — the merge is human-ordered, after a fresh-session review") y Bindings pasos 8-9 ("Human step: merge", "Human step: retire"). Este slice los reemplaza por S5.
- **L5** (user, verbatim): "dale, me parece perfecto, pero el 'human step' NO debe significar YO yendo a UI, sino yo diciendo 'mergeá, apruebo', y que el agente mergee through CLI independeintemente del riesgo. Asegura eso y arranca con toda la implementacion en un worktree nuevo"
- **L6** (reviewer, verbatim): "Spec: odd/tasks/agentic-merge-harness.md, T5 (nuevo), S5. Leé hasta ## Log. Alineá .agents/skills/worktree-lifecycle/SKILL.md a la doctrina agentic: Invariants + Decision Gates + Bindings 8-9 pasan a 'el humano da el token mergeá/apruebo/limpia por voz/chat, el agente ejecuta gt pr merge / wt remove / marker clear / push --delete por CLI, UI nunca es vía'. Sacá la prohibición de merge/retiro al agente. Aclarás en branch-worktree-naming.md que el párrafo de auto-merge quedó superseded por approval-token, no lo borres. Portabilizás Lane: en odd/tasks a relativo/wt list, nada de /home/... absoluto. Extendés el feature doc con T5 + L6 verbatim de este pedido. Sin secretos, sin workflows, Risk: por tarea. Devolvé qué S# cubriste y diff --stat."
- **L7** (user, verbatim): "hace esos cambios menores vos, pusheá y cuando CI verde mergeo"
- **L8** (agent 2026-11-14): review fresco PR #480 — tabla File|Change sin fila de `.agents/skills/worktree-lifecycle/SKILL.md`; evidencia `head 2 ahead` desactualizada (son 4 commits); `AGENTS.md` Worktrees/Markers/Remotes aún prohibía `wt merge/remove` y merge humano vs doctrina S5. T6 lo alinea sin tocar workflows/manifiestos/secretos.
- **L9** (user, verbatim): "hace 1 y 2 vos, tengo otra idea que necesito comunicarte, pero necesito que ejecutes todo lo pending que queda"

## Evidence

- Lane: `wt switch --create feat/agentic-merge-harness --base forgejo/main --no-cd` → `~/workspaces/homelab.feat-agentic-merge-harness` @ `9ceff413`.
- T1: lecturas `docs/conventions/branch-worktree-naming.md`, `docs/conventions/worktree-workflow.md`, `docs/conventions/pr-standard.md`, `.agents/skills/worktree-lifecycle/SKILL.md`, `odd/tasks/auto-merge-contract.md`.
- T2: `branch-worktree-naming.md` (Worktree rules + Naming authority: merge/retire/marker-clear/branch-delete son del agente bajo la sesión; el humano aporta el token `mergeá`/`apruebo`/`limpia`); `worktree-workflow.md` (pasos 8-9-11-12: `gt pr merge` por CLI, sync ff-only como agente, retire completo con `limpia`); `pr-standard.md` (bullet Merge execution agentic).
- T3: `worktree-workflow.md` paso 10 (`mem_session_summary` + resumen didáctico + token `limpia`).
- T6: `AGENTS.md` (Worktrees: prohibición reducida a checkout ajeno + principal, merge/retiro/branch-delete al agente bajo token; Markers: retire-time clears al agente bajo `limpia` step 11; Remotes: push/pr create/pr merge/remove/marker clear/branch delete plumbing bajo token, nunca UI); base `forgejo/main 9ceff413`, ancestry OK, 4 ahead.
- T7: `git ls-remote` sin ref (branch remota borrada por auto-delete); 6/6 commits `G` en `forgejo/main`; spot-check doctrina en `main` (5 archivos con marcadores approval-token); merge `--no-ff` bajo branch protection = GATE L2/L3 verdes; lane `feat/agentic-merge-harness` retirado (`wt remove`, marker clear, `wt list` limpio) con `limpia` de esta sesión; `mem_save` Engram id 1746.

## Risk

- **T1 — Risk: none.** Solo lecturas + este documento. Ningún workflow, manifiesto o secreto tocado.
- **T2/T3 — Risk: none.** Prosa en dos conventions + un bullet en `pr-standard.md`. No cambia settings, workflows, manifiestos ni secretos; el comportamiento de merge en sí no cambia hasta que un PR futuro lo ejecute (este PR #480 NO tiene auto-merge armado).
- **T4 — Risk: none.** Push + PR piloto con `check-base-integrity --all` PASS, commits firmados GPG + `Signed-off-by`, sin secretos. Auto-merge deliberadamente NO armado en este PR: espera tu token.
- **T7 — Risk: none.** Un campo de estado + una fila + una entrada de Log + un bullet de evidencia en el feature doc. Sin secretos, sin workflows, sin manifiestos; la branch vieja ya está mergeada y borrada, nada que romper.

## Post-merge (done 2026-11-14)

- PR #480 mergeado a `main` (`1e5847da`, `--no-ff`); `forgejo/main` avanzó con 6 commits firmados G (T1–T6); branch remota borrada (`ls-remote` vacío); spot-check de doctrina en `main` (5 archivos con marcadores approval-token); merge bajo branch protection = GATE L2/L3 verdes.
- Cierre de conocimiento: `mem_save` Engram id 1746 + resumen didáctico entregado; flip a done en micro-lane `docs/postmerge-480-close` (T7); lane muerto retirado con `limpia` de esta sesión (`wt list` limpio).
