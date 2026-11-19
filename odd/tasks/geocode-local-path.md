# fix/geocode-local-path — el PVC no entraba por techo de Longhorn

Status: Active
Lane: ~/workspaces/homelab.fix-geocode-local-path — branch fix/geocode-local-path off forgejo/main

## Specs

S1 — Al recrear el PVC de 40Gi tras el wave de `full` (#677), el pod quedó en `Init` con `FailedAttachVolume: volume ... is not ready for workloads` y el volumen Longhorn en `Robustness: faulted`.
S2 — Causa raíz, medida: `Scheduled=False ReplicaSchedulingFailure: precheck new replica failed: insufficient storage`. El disco Longhorn tiene 810 GiB, **794 GiB ya programados**, techo ~729 GiB (`storage-minimal-available-percentage=10`). El disco **sí tiene 303 GiB libres** — bloquea el techo de scheduling, no el espacio.
S3 — Hay **27 PV Released** (sin PVC) que suman **635 GiB** de deuda de scheduling: 2×100Gi rustfs, 3×60Gi forgejo-db-1, 3×10Gi WAL, 4×15Gi openbao, y 2 míos de geocode (25Gi + 40Gi). Los dejó el patrón `helm.sh/resource-policy: keep` + `Retain` en cada wipe.
S4 — Decisión del operador (2026-11-19): **poner geocode en `local-path`** y seguir hoy; la limpieza de huérfanos queda como tarea aparte.
S5 — Justificación técnica: `local-path` no tiene techo de provisioning, y este dato es **reconstruible** con un reimport, así que perder snapshots de Longhorn acá no cuesta nada.
S6 — El volumen Longhorn de 40Gi quedó `faulted` como residuo: también es deuda de limpieza.

## Tasks

- T1 [x] `storageClass: longhorn-strict-local → local-path` con la medición en el comentario
- T2 [x] helm template confirma `storageClassName: local-path` y `storage: 40Gi`
- T3 [ ] Gates + push + PR + merge + wipe + import `full` completo
- T4 [ ] Verificar por efecto: `Ciudad Evita`, autosuggest y un POI por nombre

## Deuda registrada (no se toca en esta lane)

- Limpiar los 27 PV huérfanos (635 GiB) para devolver capacidad de scheduling a Longhorn — decisión del operador, toca forgejo/openbao/rustfs.
- El volumen Longhorn `faulted` de 40Gi de geocode, residuo de este incidente.
- `IMPORT_STYLE=full` corre sobre `local-path`: si el nodo pierde el disco, se reimporta.

## Log

L1 — 2026-11-19: el wave de storage destapó que el cluster está sobre-provisionado en Longhorn (794 de 729 GiB); el operador eligió local-path para no esperar una limpieza ajena a esta feature.
