# Un fix mergeado no alcanza al agente si su worktree no lo leyó

Aprendido cerrando la recurrencia del pop-up de KeePassXC en `gh` (ODD `gh-cli-zero-popups-2`).

## Context

Cuatro sesiones y cuatro worktrees arreglaron el harness `gh`, publicaron PR #655 y probaron cero diálogos en el lane. El usuario seguía viendo un Allow por comando. La razón no estaba en el código: `forgejo/main` tenía el bloque S12 en `AGENTS.md`, pero el checkout principal estaba 970 commits detrás y `mise run creds:doctor` encontró 96 de 161 worktrees sin esa sección; además, cinco skills instalados en `~/.config/opencode/skills` seguían enseñando `gh` bare.

## Surprise

Un agente no lee el trunk: lee el `AGENTS.md` y los skills del directorio donde arranca. “Mergeado” es un hecho de git; “aplicado a la superficie que el agente consume” es un hecho distinto. Y un ejemplo en un skill es una instrucción ejecutable, no documentación decorativa.

## Next time

- Después de mergear una corrección de doctrina, correr un doctor sobre **todos los worktrees** y los registros de skills instalados; tratar cada `STALE` como work pendiente, no como ruido.
- Definir el criterio de cierre por el efecto observado por el humano (cero pop-ups), no por el origen interno del token.
- Si un error se repite cuatro veces, la quinta corrida incluye una prueba que falla en el estado anterior y una consecuencia mecánica (exit 97) para el comando prohibido.

Ver: [postmortem Doc Steel](../research/postmortem-2026-11-22-gh-popup-recurrence.md).
