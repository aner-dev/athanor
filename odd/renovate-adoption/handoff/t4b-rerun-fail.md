# Handoff T4b — re-run tras re-put v2: SIGUE Authentication failure

Fecha: 2026-11-01. Humano re-hizo el put (record `secret/k8s/renovate/renovate` en versión 2, `created_time 2026-11-01T19:44:45Z`, `destroyed false`).

Secuencia del agente:
- Force-sync ESO (`annotate force-sync`) → `SecretSynced`/`True`, `LAST SYNC 15s` (v2 traído al cluster).
- `create job renovate-manual-20261101` (2.º intento, job name reutilizado tras el delete) → `wait --timeout=570s` → timeout exit 1.
- `get job` → `Failed 0/1`, 9m36s; pods `8prlb` + `fmvv8` ambos `Error`; logs de AMBOS: `FATAL: Initialization error / "errorMessage": "Authentication failure"` (idéntico al intento 1 y al `:23` horario).
- Job borrado tras capturar logs.

Lectura: v2 también es rechazado (401). El cluster recibe el valor (ESO verde), Forgejo lo rechaza. Hipótesis ordenadas:
1. El valor del put ≠ PAT vivo (copia equivocada, otro token, o el token fue eliminado/regenerado en UI después del put).
2. Whitespace/newline en el put.
3. Token existe pero algo en su estado lo invalida (solo visible en UI).

Lo que el humano puede leer SIN tocar valores (distingue hipótesis 1 de 3): en UI Forgejo, fila `renovate-cron-2026-11-01` → columna de actividad reciente. Tras 6 intentos 401, si sigue en "No recent act" → Forgejo jamás vio la credencial → el valor del put no corresponde a ningún token vivo (hipótesis 1). Si hay actividad reciente pero 401 → el token llega y es rechazado por scopes/restricción/estado (hipótesis 3).

Remedio (acto humano): verificar identidad del token en UI (existe? scopes? restricción? actividad?), re-`put` del valor correcto, avisar para force-sync + 3.er run.
`gt auth token`: nunca ejecutado. Ningún valor impreso.
