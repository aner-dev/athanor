# Un loop de 5 minutos es invisible para una alerta de 15 minutos

## Contexto

El webhook de ESO reinició 673 veces en 3 días sin que ninguna alerta sonara,
aunque existe `KubeStateMetricsPodRestarting` (`increase(...[15m]) > 3`).

## Sorpresa

La aritmética es exacta y cruel: un loop de período 5m produce **exactamente 3
restarts por ventana de 15m**, y el umbral pide **más de** 3. El loop vive justo
en el punto ciego del operador `>`. No es que la alerta "casi" lo agarra: por
construcción nunca lo agarra. El fix no es bajar el umbral genérico (eso
repricinga el ruido de todos los workloads) sino un arm dedicado con ventana
larga: `increase(...{namespace="external-secrets",container="webhook"}[1h]) >
10 for 30m` — 12/h en loop contra 0 en sano, sin zona gris.

## La próxima vez

Cuando una tasa de fallo tiene período propio (checks, polls, cron), la ventana
de la alerta tiene que cubrir **varios períodos** (≥10× el período), no una
ventana fija "redonda". Si el período es desconocido, 1h es el default honesto.
Evidencia: `odd/tasks/extra-fallout.md` T2, PR #1018.
