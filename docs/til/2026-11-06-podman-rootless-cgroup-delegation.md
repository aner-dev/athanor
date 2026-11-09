---
tags: [RSS]
---

# Rootless podman sin cgroup delegation ignora tus `--memory` en silencio

## Contexto

Deployando crawl4ai y SearXNG rootless en la workstation (ODD fetch-resilience,
T2/T3): el plan pedía `--memory=2g`, pero los límites nunca se aplicaron y
ambos containers reportaron RSS de ~11 GB antes de frenarlos con `stop`.

## Sorpresa

No fue un flag mal pasado: es el entorno. Verificado en la máquina:

- `which crun` → ausente; `podman info` reporta `cgroupManager: cgroupfs`
  (no `systemd`), `cgroupVersion: v2`.
- `/sys/fs/cgroup/user.slice/` no existe; la sesión vive en
  `user-1000.slice` sin delegación (`Slice=user-1000.slice`).
- Sin runtime OCI con soporte cgroup v2 rootless (crun) ni slice delegada,
  podman rootless **acepta `--memory` sin error y no lo impone**.

El costo: dos containers Java/Python sin techo comiéndose 22 GB hasta que
alguien mira `stats`. El `stop` manual no es estrategia de memoria.

## La próxima vez

- Antes de deployar rootless: `podman info | grep -i cgroup` + `which crun`
  + `ls /sys/fs/cgroup/user.slice/`. Si manager es `cgroupfs` y no hay crun,
  los límites de memoria son decorativos — deployar con esa premisa explícita
  o no deployar.
- Prerrequisito de redeploy con límites: instalar crun (o delegación
  systemd del user slice) y re-verificar que `podman info` reporte
  `cgroupManager: systemd` antes de pasar `--memory=2g`.
- Regla de SSOT: el redeploy reproducible vive en quadlets, no en el historial
  del shell — un `podman run` manual no es un deploy que sobreviva un reboot.

## Operator's words

[ ]
