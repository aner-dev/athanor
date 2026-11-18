# Workflow Guide — instancia personal de gentle-shell

> Esta es la instancia de gentle-shell del operador: el harness de gentle-shell como
> estructura base, con el workflow devops personalizado encima. Referencia principal
> para humanos y agentes. Idioma: español rioplatense (el humano); comandos en inglés
> verbatim. Si una convención de `docs/conventions/` contradice este archivo, manda la
> convención y este archivo se actualiza en el próximo slice docs.

## 1. El modelo mental (una frase)

**Una sesión = un lane = una branch = un worktree = un doc `odd/tasks/`.**
El checkout principal (`~/workspaces/homelab`) es un espejo read-only de
`forgejo/main` (ADR-087): nunca se trabaja ni se commitea ahí.

## 2. Roles: quién decide, quién ejecuta

| Actor | Hace | No hace |
|---|---|---|
| Humano | autoriza la sesión; da tokens por voz/chat (`mergeá`, `apruebo`, `limpia`); decide riesgo | no abre la UI, no mergea, no borra branches, no retira worktrees |
| Agente | ejecuta TODO por CLI; verifica gates; trae evidencia; pide el token exacto que falta | no mergea sin token; no retira sin `limpia`; no publica sin autorización |

### Tokens (los únicos tres)

- `mergeá` / `apruebo` → `gt pr merge` por CLI + verificación de que `forgejo/main` avanzó.
- `limpia` → `wt remove` + `wt config state marker clear` + `git push forgejo --delete`
  (si el remoto ya se auto-borró, se saltea) + verificación con `wt list`.
- Batch: `mergeá la cola verde` = un token para un conjunto pre-verificado (el agente trae
  la tabla con checks primero). Un token por tabla, nunca un click por PR.

La UI de Forgejo no existe en esta rutina: ni para mergear, ni para "ver cómo viene".
El estado se pide en chat (`¿cómo viene la cola?`) y vuelve como tabla.

## 3. Testing: qué corre y cuándo (sin mover un dedo)

1. **Pre-PR, en el lane**: testing harness del cambio + `scripts/check-base-integrity.sh
   --base forgejo/main --all`. Si algo falla, ni se pushea.
2. **En el PR**: la CI es la quality baseline. Verde total o no hay merge — los PRs en
   rojo se quedan afuera solos, sin discusión.
3. **Post-merge**: el agente verifica `main`, la branch se auto-borra
   (`default_delete_branch_after_merge`), y el agente entrega el summary human-oriented.
   Recién ahí, `limpia` retira el worktree.

Capas (ver `docs/guides/testing-and-validation.md`): L1 sintaxis → L2 render →
L3 schema → L4 policy; L6/smoke solo post-merge y en el lane que corresponda.

## 4. Merge: approval-token flow y auto-merge

- El merge lo ejecuta **siempre** el agente por CLI, **independientemente del riesgo**.
  El riesgo define qué gates se exigen, nunca quién mergea.
- El auto-merge se arma **por PR**, no es global. Armado + verde = mergea solo y el
  agente sigue al próximo task. No armado + verde = espera tu `mergeá`.
- Alcance final al momento del push: después del verde no se pushea nada más al lane
  (un push post-merge recrea la branch borrada — incidente medido, ver
  `odd/tasks/auto-merge-contract.md`).
- Nunca inferir un merge desde un run verde: se chequea el `state` del PR.

## 5. Cierre de conocimiento (knowledge lifecycle)

El merge cierra el código; el conocimiento se cierra aparte:

1. El tracker llega a estado terminal **antes** del merge (el retiro borra la branch).
2. Sin follow-ups: `mem_session_summary` de Engram + resumen didáctico y sintetizado
   para humanos (qué cambió, por qué, evidencia).
3. Con follow-ups: se rutean a draft tasks o se dropean con motivo.
4. `limpia` retira el lane. El flip `pending → done` del Post-merge, si quedó
   pendiente, sale en su propio micro-commit docs (del lane muerto no sale nada
   pusheable).

## 6. Rutina multi-sesión (para recorrer N lanes)

Ante cada sesión/lane, estas 4 preguntas en orden:

| ¿PR? | ¿Checks? | Estado | Acción |
|---|---|---|---|
| mergeado | — | falta close-out | el agente debe el summary; después `limpia` |
| abierto | todos verdes | listo | `mergeá` → merge CLI + post-merge + summary |
| abierto | alguno rojo | fix round | el agente propone fix; el humano solo aprueba el re-push |
| no hay | — | pre-PR | el agente pushea y abre el PR solo |

Reglas de la recorrida: secuencial (un merge mueve `main`; los flags de mergeable
pueden quedar stale y se re-verifican por lane), excluidos con motivo (rojo,
conflictos, alto riesgo sin review), y reporte final con un summary por lane.

## 7. Reglas duras (no negociables en esta instancia)

- `forgejo` es canónico; `origin`/`github` son mirrors de `main`. Push y PRs solo a `forgejo`.
- Todo commit firmado GPG + `Signed-off-by`; sin trailers de AI. Autor = operador humano.
- Base siempre `forgejo/main`; `update-strategy.md` regla 4 (pushed/shared → merge only).
- Secretos: se nombran, nunca se imprimen (ver `docs/guides/homelab-secret-management.md` §6).
- Un writer vivo por vez en el cluster post-merge; validación pre-merge solo en el
  loop `k3d-local-dev`.
- Commits en slices revisables (~400 líneas), tests y docs junto al comportamiento.

## 8. Dónde vive cada regla (esta guía no duplica, apunta)

- Cierre de lanes y tokens: `docs/conventions/worktree-workflow.md`,
  `docs/conventions/branch-worktree-naming.md`, `docs/conventions/pr-standard.md`.
- Ciclo de vida del lane como skill: `.agents/skills/worktree-lifecycle/SKILL.md`.
- Testing: `docs/guides/testing-and-validation.md` + skill `k3d-local-dev`.
- Contrato de secretos: `docs/conventions/external-secrets-contract.md`.
- Historia medida (auto-merge, incidentes): `odd/tasks/auto-merge-contract.md`.
