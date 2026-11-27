# Handoff T4c — 3.er run tras valor regenerado: MISMO 401

Fecha: 2026-11-01. Humano regeneró el PAT en UI y puso el valor nuevo en OpenBao.

Secuencia del agente:
- Force-sync ESO → `SecretSynced`/`True`, sync 15s (valor nuevo en el cluster).
- `create job renovate-manual-20261101` (3.er intento) → `wait --timeout=570s` → timeout exit 1.
- `get job` → `Failed 0/1`, 9m36s; pods `x98mq` + `t296j` ambos `Error`; log muestreado: `renovateVersion 44.199.0` → `FATAL: Initialization error / "errorMessage": "Authentication failure"` (misma firma que intentos 1-2 y `:23`).
- Job borrado tras capturar logs.

Lectura nueva: la UI muestra `Last used on Nov 1, 2026` en el token → la credencial SÍ llega a Forgejo y autentica a nivel token. Un 401 persistente con token válido apunta a una llamada puntual del init (endpoint o scope), no a la credencial en sí. Candidatos: `RENOVATE_ENDPOINT=https://forgejo.athanor.local` (la forma sin `/api/v1` nunca se confirmó contra docs — T2 lo dejó a "confirmar en el primer dry run"); o el init de `platform=forgejo` llamando un endpoint fuera de los 4 scopes de la restricción (p. ej. `/user`).
NO verificado: cuál llamada 401ea. El siguiente paso diagnóstico es UN run con `LOG_LEVEL=debug` (el propio log lo sugiere) para ver la URL exacta — requiere inyectar env temporal (propuesta al humano, no ejecutado: muta el CronJob vivo o crea un pod debug ad-hoc; va por decisión explícita).

Distinguidor sin tocar valores (humano, UI): ¿`Last used` se movió de nuevo tras este 3.er run? Si sí → el token autentica y el 401 es de endpoint/scope (confirma hipótesis, autoriza debug run). Si no → el valor nuevo tampoco es el del token vivo (repetir put con el valor correcto).

Números: 3 manuales + 1 horario, todos `Failed 0/1` ~9m36s (2 intentos c/u contra `activeDeadlineSeconds 600s`); cero PRs; memoria no medible (pods `Error`).
`gt auth token`: nunca ejecutado. Ningún valor impreso.
