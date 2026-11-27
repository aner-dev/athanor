# Handoff T4 — primer run manual FAILED (auth sistémico, bloqueador humano)

Fecha: 2026-11-01. ESO `renovate-secrets` en `SecretSynced`/`Ready=True` (T3 verificado) — el secreto existe en el cluster, pero Forgejo rechaza la credencial.

Manual job `renovate-manual-20261101` (creado 17:13:37Z aprox., `kubectl -n renovate create job --from=cronjob/renovate`):
- `wait --for=condition=complete --timeout=570s` → timeout, exit 1.
- `get job` → `Failed 0/1`, DURATION 9m38s; 2 pods `Error` (backoffLimit 1 agotado).
- Logs (ambos pods, idéntico): `renovateVersion 44.199.0` → `FATAL: Initialization error / "errorMessage": "Authentication failure"` → exit non-zero. Sin señal de red/endpoint (no es la forma del `RENOVATE_ENDPOINT`): es 401, la credencial no es aceptada.
- Job manual borrado tras capturar logs (`delete job` OK).

Confirmación de que es sistémico (no artefacto manual): el CronJob horario `:23` corrió solo (14:23 -03) y `job/renovate-29892563` falló idéntico (`Authentication failure`, 48s). Dos vías independientes, mismo 401.

Lectura: el valor en OpenBao ≠ PAT válido (paste truncado/con espacios en el `put`, valor equivocado, o token revocado en Forgejo). El agente no puede leer ni comparar valores (boundary MATERIAL) — no puede diagnosticar más adentro.

Remedio exacto (acto humano, en su shell):
1. UI Forgejo como `renovate-bot`: verificar que `renovate-cron-2026-11-01` sigue existiendo con `write:repository` + `write:issue` y restricción `forgejo_admin/athanor`. (Si el valor original se perdió: mintear nuevo con mismos scopes/restricción y usar ese.)
2. Re-hacer el put con cuidado (comilla simple, sin espacios ni newline): `bao kv put -mount=secret k8s/renovate/renovate token='VALOR'` (tras `eval "$(mise run cluster:bao-auth)"`).
3. `mise run bao:converge` → esperado `Nothing to converge` (el record ya existe; converge preserva).
4. Avisar: el agente hace force-sync del ESO, re-corre el manual job y verifica (incl. `Recent activity` del token en UI como señal de efecto).

Números del run fallido: duración job 9m38s (2 intentos × ~4-5m de init+retry contra `activeDeadlineSeconds: 600s`); memoria no medible (pods `Error`, sin métricas útiles; requests 256Mi/limits 512Mi declarados). Cero PRs abiertos (el fallo es pre-scan, `AUTODISCOVER=false` ni llegó a evaluarse).
`gt auth token`: nunca ejecutado. Ningún valor impreso.
