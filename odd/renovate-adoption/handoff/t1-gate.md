# Handoff T1 — Gate gt:check-scopes (read-only)

Comando: `mise run gt:check-scopes -- --user renovate-bot --require read:repository`
Salida exacta:
```
[gt:check-scopes] $ scripts/gt-check-scopes.sh --user renovate-bot --require read:repository
error: account 'renovate-bot' no registrado en scripts/gt-check-scopes.manifest
[gt:check-scopes] ERROR task failed
```
Exit: 2 (script: 2 = uso incorrecto o account desconocido; 1 = scopes faltantes).

Veredicto: la matriz no tiene fila renovate-bot — coincide con lo esperado por el usuario (exit 1 o scopes parciales) salvo el código exacto: es 2, no 1, porque el account es desconocido, no un scope faltante. Registrado sin maquillaje. No se mintea, no se imprime ningún valor.
