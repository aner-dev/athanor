# Runbook: rotación del token de autounseal de OpenBao (transit)

Ceremonia ejecutada por el humano. El agente nunca lee ni imprime valores.
Origen único: Secret `openbao-transit-token` (lo escribe tofu, lo leen el
Deployment `openbao-transit` vía `TRANSIT_TOKEN` y el StatefulSet principal
vía `BAO_TOKEN`). Ventana de solape obligatoria, nunca flag-day.

## Pre-requisitos

1. Flux sano (puede reconciliar `openbao`) y transit desellado (`bao status`:
   `Initialized true`, `Sealed false`).
2. Snapshot Raft fresco (ADR-033) antes de tocar tokens.
3. El humano guarda el valor ACTUAL en KeePassXC (`Athanor/OpenBao`,
   entrada `transit-token-anterior`): es la red de rollback. Solo el humano
   lo lee en su shell; jamás va a chat, commits ni memoria.

## Rotación (solape)

1. Humano: respalda el valor actual (paso 3) y deja constancia de fecha.
2. Nuevo valor: `tofu -chdir=tofu/openbao taint random_id.transit_token` y
   luego `apply` (solo ese recurso + el Secret que lo consume). Verificar que
   el Secret `openbao-transit-token` cambió de `resourceVersion` (nombres y
   metadatos, nunca el valor en pantalla compartida).
3. Ceremonia root del transit (un solo pop-up de KeePassXC, autorizado por
   operación): con el root del transit, crear el token NUEVO
   (`token create -id=<nuevo> -policy=autounseal -orphan`). El token VIEJO
   sigue válido: hay solape, el plano no cae.
4. Reiniciar el StatefulSet principal (`kubectl -n openbao rollout restart
   sts/openbao-openbao`) y esperar 1/1 estable 10 min. Probar round-trip
   contra transit (encrypt/decrypt de prueba).
5. Solo con el paso 4 verde: revocar el token VIEJO en el transit y volver a
   verificar 1/1 + ESO `openbao-store` Ready.
6. Cerrar: anotar fecha en este runbook (log de abajo) y purgar restos
   (tmpfs del humano, nunca en disco sin cifrar).

## Rollback

Si el paso 4 falla: re-crear el token con el valor respaldado (paso 3 de
pre-requisitos), reiniciar el StatefulSet, verificar. Recién después
investigar; no rotar dos veces seguidas sin verde intermedio.

## Nota de diseño

Migración futura opcional: si algún día se quiere Secret gestionado por
Flux/SOPS en vez de tofu, el camino es Secret SOPS live primero, verificar
que ambos lados lo lean, `tofu state rm` de los dos recursos, borrar
`tofu/openbao/base/transit_autonseal.tf`, `apply`, y probar con un rollout
restart del transit. Nunca flag-day. (2026-11-08: se eligió tofu-escritor
por ser el origen único existente, lane-correcto y sin manipulación de
valores; ver `odd/tasks/fix-openbao.md` L3.)

## Log de rotaciones

- (pendiente primera rotación bajo este runbook)
