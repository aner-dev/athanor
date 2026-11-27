# Las imágenes LSIO tienen que arrancar como root (s6), aunque corran como 568

## Contexto

Las imágenes `lscr.io/linuxserver/*` no arrancan la app directamente: arrancan
**s6-overlay**, un supervisor de init que corre como PID 1. La secuencia es
siempre la misma: `preinit` (como root) prepara el esqueleto — permisos de
`/run`, ownership de `/config` — y después `s6-overlay-suexec` baja la identidad
a `PUID`/`PGID` (en este repo, 568) y recién ahí ejecuta Prowlarr, qBittorrent o
lo que sea. El contenedor "corre como 568" solo *después* del handoff; *antes*
del handoff es root por diseño.

## La sorpresa

Si Kubernetes fuerza `runAsUser: 568` a nivel de pod y el contenedor lo hereda,
s6 muere antes de nacer:

```
s6-overlay-suexec: fatal: child failed with exit code 100
/package/admin/s6-overlay/libexec/preinit: fatal: /run belongs to uid 0
instead of 568, has insecure and/or unworkable permissions, and we're
lacking the privileges to fix it.
```

El pod entra en `CrashLoopBackOff` con `0/1` y el log *parece* un problema de
permisos del volumen (`/config`), así que el primer instinto — tocar
`fsGroup`, el storageClass, el PVC — apunta al lugar equivocado. No es el
volumen: es la **identidad del init**. Sin root en el arranque, nadie arregla
`/run` y nadie hace el setuid a 568.

Pasó dos veces con el mismo fatal: gluetun+qBittorrent el 2026-11-10 (con el
agravante de que gluetun sí necesita `NET_ADMIN` para iptables) y Prowlarr
post-#388, que heredó el `runAsUser: 568` del pod y crasheó idéntico (#391 lo
arregló espejando el molde).

## Qué hacer la próxima vez

- **Molde container-scoped para cualquier LSIO** (el pod-level 568 queda
  intacto; solo el contenedor overridea):
  `runAsNonRoot: false` + `runAsUser: 0` + `capabilities.add: [CHOWN,
  DAC_OVERRIDE, FOWNER, SETGID, SETUID]` + `drop: [ALL]`. El `drop: [ALL]`
  pelado le quita a root justo las caps que s6 necesita para el handoff
  (`unable to setgid` es la segunda forma del mismo muerto).
- **Síntoma de reconocimiento:** `CrashLoopBackOff` + `preinit: fatal: /run
  belongs to uid 0 instead of <puid>` = arrancar-como-no-root, nunca volumen.
  No toques storage; mirá `securityContext`.
- **PSS `restricted` va a quejarse** (`runAsUser=0`, caps en add, `runAsNonRoot
  != true`): es warning, no bloqueo, mientras el namespace sea `baseline`
  enforce + `restricted` warn. Si algún día se exige `restricted` enforce,
  las LSIO no entran — esa es una migración de imagen, no un ajuste de
  securityContext.
- **Dónde vive el precedente:** `apps/qbittorrent/base/helm-release.yaml`
  (contenedor qbit, con el comentario `live-proven 2026-11-10`) y
  `apps/media/base/helm-release.yaml` (contenedor prowlarr, #391).
