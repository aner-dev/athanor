---
name: agent-communication-reference
description: >
  Trigger: wt list ruidoso, qué worktree es dueña de qué lane, buscar sesión par,
  otro agente está trabajando en esto, lane ownership, limpiar worktrees viejas,
  avisar a otro lane. Lookup rápido de agentes, worktrees y sesiones en el homelab.
license: Apache-2.0
---

# Agent Communication Reference

Scope: homelab repo only. Responde "¿quién es dueño de este lane y está fresco?" sin leer 20 worktrees.

## Activation Contract

Apply when `wt list` (alias humano `wtl`) devuelve ruido, cuando hay que avisar a otro lane, o antes de tocar el cluster vivo o un worktree ajeno. Output alimenta el routeo del lane y el retiro (`limpia`). Nunca escribe en worktrees ajenos.

## Hard Rules

- Las worktrees humanas son human-only: nunca hacer checkout, editar ni commitear en la worktree donde te pusieron ni en las de otro humano.
- El checkout principal (`~/workspaces/homelab`) queda en `main` y es espejo de `forgejo/main`: nunca es workspace de feature.
- Un solo escritor sobre el cluster vivo (convención, sin lockfile). Pre-merge desde segunda worktree es misroute: va al lane que corresponda.
- Dry-run de lectura en throwaway detached bajo `mktemp -d` (no crea branch, no toca worktrees provistas) y se elimina después.
- Retiro (`wt remove`, marker clear, borrar branch, `gt pr merge`) solo con el token de voz/chat del humano (`mergeá`/`apruebo` para merge, `limpia` para retirar). Proponerlo no es ejecutarlo.

## Decision Gates

| Need | Action |
|---|---|
| Dueño de un lane | `git worktree list --porcelain` + `git log --oneline -3 <branch>`: el branch con el prefijo del lane (`fix/<slug>`, `feat/<slug>`) y commits recientes es el dueño |
| ¿Está fresco o podrido? | `git rev-list --count <branch>..forgejo/main` (atrás) y `git branch -r --contains <sha>` (¿ya mergeó?): mergeado + worktree viva = candidata a `limpia` |
| ¿Hay un par escribiendo en vivo? | `orchestrator_list` con filtro de texto del lane antes de asumir silencio |
| ¿Toco otro worktree? | No sin autorización del paso con path absoluto; lectura de material no sensible no necesita pregunta |
| Aviso a otro lane | Mensaje con branch + SHA + qué cambió + qué se espera del otro lado; nunca "ya está mergeado" sin prueba (`branch -r --contains`, estado del PR, objeto vivo) |

## Execution Steps

1. `git worktree list --porcelain` (estable) en vez de `wtl` para parsear; `wt list` solo para ojo humano.
2. Dueño: matchear `<type>/<slug>` de `docs/conventions/branch-worktree-naming.md` contra branches y `odd/tasks/*.md`.
3. Frescura: atrás/adelante contra `forgejo/main`; si el PR está `merged` y la worktree sigue viva, proponer `limpia` (nunca auto-retirar).
4. Pares: `orchestrator_list` filtrado por el lane; si hay sesión con trabajo clasificado sobre el mismo cluster, coordinar antes de escribir.
5. Avisos entre lanes: nombrar branch, SHA, archivos y comando de verificación por efecto; pedir acuse, no asumirlo.

## Output Contract

Return: worktree dueña (path + branch + SHA + atraso respecto a `forgejo/main`); sesión par o silencio confirmado; propuesta de `limpia` si aplica; comando exacto para verificar por efecto.

## References

- `docs/conventions/worktree-workflow.md` — pasos 8-9-11, tokens, UI nunca es el camino.
- `docs/conventions/branch-worktree-naming.md` — vocabulario `<type>/<slug>`.
- `.agents/skills/worktree-lifecycle/SKILL.md` — el lane completo (apertura, gates, retiro).
