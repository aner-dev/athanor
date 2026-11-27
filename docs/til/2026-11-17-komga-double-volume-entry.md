# TIL: dos volume-entries del mismo PVC cuelgan el kubelet

**Fecha:** 2026-11-17. **Caso:** Komga `ContainerCreating` sin IP (~1h, 3 pods + reboot).

## Regla

Un pod con **dos `volumes:` apuntando al mismo PVC** (distinto `subPath` cada uno)
cuelga el setup de volúmenes del kubelet: `failed to process volumes=[<primero>]:
context deadline exceeded` cada ~2m, sin `podIP`, sin `CiliumEndpoint`, sin `Pulling`.
Un solo entry con N `volumeMounts` (cada uno su `subPath`) arranca en segundos.

## Evidencia (throwaways mismo nodo/mismo PVC/mismo fsGroup, imagen `busybox:1.36`)

- 1 entry + 1 subPath → `Running` en 2.3s.
- 2 entries del mismo PVC → reproduce la firma exacta, `ContainerCreating` eterno.
- 1 entry + 2 subPath-mounts → `Running` sin errores.

El device estaba sano (`mount` OK en el dir del pod, Longhorn `healthy+attached`,
`dmesg` limpio, ownership `568:568` correcta): el hang es el paso subPath del
primer entry duplicado, no el storage.

## Fix

Fusionar entries: una `media-library: existingClaim: qbittorrent-data` con los dos
`globalMounts` (mismos paths, subPaths, RO). PR #602. Detalle: `docs/research/postmortem-2026-11-17-komga-pod-stall.md` §4-5, §9, §11.
