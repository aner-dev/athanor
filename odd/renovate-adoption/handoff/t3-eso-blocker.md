# Handoff T3 — ESO NOT Ready: falta el record en el provider (bloqueador humano)

Fecha: 2026-11-01. PR #277 mergeado como `3a1d85eb` (confirmado en `forgejo/main`; tip actual `24f96f5c` = #278 velero).

Comando: `kubectl get externalsecret -n renovate` →
`renovate-secrets ... SecretDeleted True ... 24m` (exigido: `Ready=True` con sync real — NO se cumple).

Detalle (`describe`, solo forma/nombres):
- `Status.Conditions`: `Type: Ready, Status: True, Reason: SecretDeleted`, `Message: secret deleted due to DeletionPolicy=Delete`.
- Evento (x3 en 24m): `MissingProviderSecret: secret does not exist at provider using spec.dataFrom[0] (key=k8s/renovate/renovate)`.
- Controller log (`deploy/external-secrets-external-secrets`): `"deleted secret" ExternalSecret renovate/renovate-secrets`.
- `kubectl -n renovate get secret` → `No resources found` (el target nunca se materializó).
- `kubectl get externalsecret -A` → 25/26 `SecretSynced`/`True`; solo `renovate/renovate-secrets` en `SecretDeleted`. Store `openbao-store` `Valid`/`Ready True`. Pipeline sano; el problema es solo el record ausente.

Lectura: el "converge hecho" reportado no está en el provider (o cayó en otro path / no persistió). El agente no puede crearlo: converge escribe lo que el entorno lleva y el PAT solo lo tiene el humano (skill `bao-operator`, boundary never-mint-token).

Remedio exacto (acto humano):
1. Humano: verificar el record con `bao kv metadata get -mount=secret k8s/renovate/renovate` (solo versiones/fechas, nunca el valor).
2. Humano: `mise run bao:converge` con el PAT de `renovate-bot` en el entorno (payload `secret/k8s/renovate/renovate`, propiedad `token`).
3. Humano o agente (post-converge): forzar resync `kubectl -n renovate annotate externalsecret renovate-secrets force-sync=$(date +%s) --overwrite` y exigir `SecretSynced` + `Ready=True`.
4. Recién entonces: T4 manual job, T5 dashboard, T6 R-H6.

`mise run bao:audit --live` desde esta sesión: no concluyente (16 `live-unavailable`, todos los records incluidos — sin auth OpenBao en el shell del agente,/fallo ambiental, no evidencia del provider).
`gt auth token`: nunca ejecutado (prohibido).
