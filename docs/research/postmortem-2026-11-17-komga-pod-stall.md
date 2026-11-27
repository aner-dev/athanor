# Postmortem — Komga `ContainerCreating` sin IP (2026-11-17)

> **Resolución documental — 2026-11-20:** PR #602 (`372b322d5`) fue mergeado a
> `forgejo/main` (ancestro verificado; PR #587 `133a3332f`, el reader, también).
> El fix es exactamente **una sola entrada `media-library`** en
> `apps/media/komga/base/helm-release.yaml`, con dos `globalMounts` RO sobre el
> mismo claim `qbittorrent-data`: `subPath: media/comics` →
> `/data/media/comics` y `subPath: media/manga` → `/data/media/manga`, ambos
> `readOnly: true`. El tracker `odd/tasks/komga-pod-stall.md` quedó cerrado con
> esta resolución. Todo lo que sigue es el **snapshot histórico del
> 2026-11-17**, conservado verbatim como evidencia del incidente: en ese momento
> el estado era `abierto. No arreglado` y §6 decía
> `No se creó odd/tasks/komga-pod-stall.md` (hoy existe y se cierra acá). Esta
> nota **no** afirma pod `Running`, IP asignada ni probes en verde: no hay
> evidencia live en el repo y la verificación post-reconcile (T5) sigue pendiente.

**Estado:** abierto. No arreglado. Pod sin IP, causa aislada a pre-CNI, falta mirada al nodo.
**Severidad:** solo Komga. El resto de `media` levanta y sirve; no es outage del cluster.
**Trackers canónicos:** `odd/tasks/manga-comics-reader.md` (slice `feat/manga-comics-reader`, PR #587 mergeado),
doctrina L7 `docs/til/2026-11-16-clusterip-internal-upgrade.md`.

## 1. Resumen para el que tiene 60 segundos

El pod `komga-7b6bfb9cfd-fwmpw` lleva ~1h en `ContainerCreating` sin `podIP` y sin
`CiliumEndpoint`. Solo tiene el evento `Scheduled`. El reemplazo anterior (`td6wz` →
`fwmpw`) reproduce el stall idéntico: sistemático, no estado wedged. Volúmenes attachados
a nivel nodo, mounts RWO probados por seeder throwaway, registry reachable, nodo `Ready`
sin pressures. La imagen `gotson/komga:1.30.1` no está cacheada y el pull **nunca empezó**
(sin evento `Pulling`). Un vecino con imagen cacheada (navidrome) se recreó y levantó en
~5m en el mismo nodo durante el incidente: el CNI anda. El fix L7 (`pod→ClusterIP`) queda
intacto y es no-op acá: el hand-off L7 necesita un paquete y este pod nunca tuvo IP.
No se borró el pod una segunda vez (ya existe una reproducción idéntica) ni se tocó YAML.

## 2. Impacto

| Plano | Estado durante el incidente |
|---|---|
| Komga (`komga.athanor.local`) | **Caído** — pod sin IP, probes sin arrancar |
| Resto de `media` (gost, lidarr, navidrome, prowlarr, qui, radarr, slskd, soularr) | Sanos, `Running` con IP |
| Gateway L7 / resto del cluster | Sano (ver señales vecinas abajo) |
| `qbittorrent-data` (60Gi, RWO) | Attachado al nodo, usable (seeder lo probó) |

Señales vecinas reales pero no bloqueantes: jobs `fqdn-egress-canary` en
`BackoffLimitExceeded` cada 5m, timeouts de probes radarr/lidarr hace ~35m (hoy `Running`),
`FreeDiskSpaceFailed` en el nodo (quiso liberar 6.2GB, 0 elegibles), `ImagePullBackOff` en
finance-hub/personal-site. Degradación del plano de imágenes, no del CNI.

## 3. Línea de tiempo

| Cuándo | Qué | Evidencia |
|---|---|---|
| 2026-11-16/17 | PR #587 mergea Komga (RO sobre `comics/`+`manga/`, 568:568, HTTPRoute interna, sin egress/ExternalAuth) | `odd/tasks/manga-comics-reader.md` L3 + `forgejo/main:apps/media/komga/` |
| -1h | `komga-…-td6wz` en `ContainerCreating` sin IP, solo `Scheduled` + `SuccessfulAttachVolume` | reporte operador, citado en prompt del worker |
| -35m | Seeder throwaway mismo nodo + mismo PVC corre entero (`mkdir/chown 568:568` + `ls` + exit 0), luego eliminado | reporte operador; hoy `kubectl -n media get pod komga-seed` → `NotFound` |
| 11:13 -0300 | `komga-7b6bfb9cfd-fwmpw` schedukeado a `athanor-node-01`, reproduce el stall idéntico | `describe pod`: `Start Time: Tue, 17 Nov 2026 11:13:29 -0300`, `IP: <none>`, único evento `Scheduled` |
| +11m | Re-verificación: sin `CiliumEndpoint`, imagen no cacheada, volúmenes attachados, navidrome levanta OK | esta sesión (comandos abajo) |
| cierre | Se decide **no** borrar por segunda vez ni tocar manifiestos; se escala con mirada de nodo pendiente | este documento |

## 4. Mediciones (comando + salida, resumida)

- `kubectl -n media get pod -l app.kubernetes.io/name=komga` → `komga-7b6bfb9cfd-fwmpw 0/1 ContainerCreating 11m`.
- `kubectl -n media describe pod komga-…-fwmpw` → `IP: <none>`, `SecurityContext: fsGroup 568, OnRootMismatch`,
  3 PVC-volumes (`comics`+`manga` del mismo `qbittorrent-data` por subPath, `config` komga), eventos: solo `Scheduled`.
- `kubectl get ciliumendpoints -n media` → 8 `ready` con IP; komga ausente ⇒ CNI ADD nunca completó.
- `kubectl -n media get pvc` → `komga Bound`, `qbittorrent-data Bound`.
- `kubectl describe node athanor-node-01` → `Ready`, sin Memory/Disk/PID pressure; `volumesAttached` e
  `volumesInUse` incluyen ambos PVCs; lista `Images` **sin** `gotson/komga` (pull pendiente), con `navidrome` presente.
- `kubectl get pods -n media -o wide` → todos `Running` con IP menos komga; `navidrome-…-kgr79` de 5m con
  `Pulled: already present on machine` + `Started`.
- `kubectl get events -A` → canary + ddns `BackoffLimitExceeded`, `FreeDiskSpaceFailed` (6.2GB pedidos, 0 liberables),
  `ImagePullBackOff` vecinos. `radarr/lidarr Unhealthy` hace ~35m, hoy sanos.
- `GET /api/v1/nodes/athanor-node-01/proxy/stats/summary` → `fs available ~19GB / capacity ~126GB / used ~101GB` (80%).
  Hay lugar para Komga: no es "disco lleno", es image-GC sin nada elegible.
- `git ls-tree forgejo/main apps/media/komga/` → `base/` + `production/` existen en el remoto; checkout local en
  `main@38146a2f0` (#531) está detrás de #587 ⇒ no se editó nada desde el principal.

## 5. Hipótesis ordenadas (veredicto con evidencia)

- (a) **CNI ADD nunca corrió — SOSTENIDA.** Sin IP, sin endpoint, sin `Pulling`; Cilium funciona para otros pods.
- (b) **Kubelet wedged en volúmenes — attach OK, mount incierto.** Attach probado a nivel nodo + seeder OK refutan
  wedge general/RWO/containerd; queda abierto mount lento (doble subPath del mismo RWO 60Gi + fsGroup) sin logs del nodo.
- (c) **Pull colgado contra docker.io — REFUTADA como causa activa.** El pull nunca empezó; registry reachable por el seeder/busybox.
- (d) **Degradación general del datapath — REFUTADA como causa única.** CNI crea endpoints hoy mismo; canary/probes/GC son
  degradación real del plano de imágenes, no del setup de red.

Sospechoso principal sin confirmar: kubelet detenido entre mount y CNI ADD para este pod, con image-GC wedged como marco
para una imagen grande no-cacheada. Confirmarlo exige el log del kubelet.

## 6. Lo que NO se hizo (y por qué)

- **No se ejecutó el `delete pod` pre-autorizado una vez más.** Ya existe la reproducción `td6wz` → `fwmpw` idéntica;
  repetirla no agrega discriminador y viola "un knob por ciclo con discriminador previo".
- **No se tocó ningún manifiesto.** Sin IP, cualquier cambio de Service/HTTPRoute/CNP es no-op por construcción.
  El checkout local además está stale respecto a `forgejo/main`.
- **No se creó `odd/tasks/komga-pod-stall.md`.** La regla del lane lo pide solo si hay cambio de manifiesto probable;
  no lo hay. Este postmortem es el artefacto.

## 7. Qué falta (mirada humana al nodo, Artix sin systemd)

No hay `journalctl` en este host (Artix, kernel `7.1.9-artix1-2`). Equivalentes pendientes, en orden:

1. Log del kubelet/k3s-agent por el medio local (`/var/log`, `logread`, `dmesg`, servicio runit/s6 de k3s):
   `grep -E "fwmpw|FailedMount|FailedCreatePodSandBox|ImageGC|FreeDiskSpaceFailed"` últimos 30m. Dice si está en Mount o en GC.
2. `mount | grep qbittorrent-data; crictl images | grep -i komga; df -h /var/lib/rancher/k3s/agent/containerd`.
3. `kubectl -n kube-system logs -l app.kubernetes.io/name=cilium-agent --tail=200 | grep fwmpw` (¿CNI ADD invocado?).
4. Si lleva >15m en Mount con `OnRootMismatch`: conteo de archivos bajo `comics/`+`manga/` (chown recursivo sobre 60GB).

## 8. Relación con el issue L7

Ninguna regresión del fix `pod→ClusterIP`. Komga ya lo aplica (HTTPRoute→Service, ping a ClusterIP DNS, sin egress,
sin ExternalAuth, según slice). El L7 vive **después** de la IP; este incidente vive **antes**. Cuando el pod tenga IP,
el hand-off L7 es el que ya está validado.

## 9. Fijación con acceso al nodo (2026-11-17 ~11:35, scope doas read-only)

Corrección de ruta: el kubelet dir real es `/var/lib/kubelet` (no la ruta rancher).

- `doas crictl … ps -a | grep komga` → vacío: ningún contenedor nació. Stall 100% pre-pull.
- `doas crictl … images` → 89 imágenes, `gotson/komga` ausente.
- `doas tail -n 2000 /var/log/k3s.log` → causa nominal: `Error syncing pod, skipping
  err="unmounted volumes=[manga], unattached volumes=[], failed to process volumes=[comics]:
  context deadline exceeded" pod="media/komga-7b6bfb9cfd-td6wz"`, repetido cada ~2m (10:52–11:12);
  fwmpw repite la firma desde las 11:15 (`unmounted volumes=[comics], failed to process volumes=[comics]`).
  Attach OK para ambos PVCs (`MountVolume.WaitForAttach succeeded` pvc-81e0… y pvc-5921…).
- `mount` → ambos devices montados en el dir del pod fwmpw
  (`/var/lib/kubelet/pods/80c0d679-1d1c-40f6-a0ce-d742483a74b3`): config ext4 + qbittorrent-data xfs.
  Lo que cuelga es el paso subPath (`media/comics`) u ownership posterior, no el device.
- Vecinos (lidarr, radarr, slskd, soularr) montan el mismo xfs y hoy están sanos; sus timeouts de probe
  de hace ~35m sugieren IO intermitente de ese fs.
- Hallazgo lateral: longhorn-manager intenta auto-salvar `pvc-675e09e2` cada 30s
  (`All replicas are failed … Failed to auto salvage volume: no data exists`); ningún PVC del cluster
  lo referencia → probable huérfano, verificar en UI de Longhorn y limpiar con autorización aparte.
- `dmesg` y `ls globalmount/media/` denegados sin root: pendiente una línea doas extra (ver §10).
- Decisión: **NO se ejecutó el `delete pod`**. Sería el tercer experimento idéntico sin discriminador nuevo;
  con firma de mount probada, el delete es no-op. La remediación vive a nivel fs (o en el mount), no en el RS.

## 10. Pendiente (una línea doas + una decisión)

- Línea extra para cerrar el discriminador ownership-vs-stall:
  `permit nopass aner as root cmd ls args -la /var/lib/kubelet/plugins/kubernetes.io/csi/driver.longhorn.io/0adebcfa43214f0dc29f813a9a4d39106e63ebf98845dc0e353a09e7d6404ab8/globalmount/media/`
  Si `media/comics` es 568:568 y chico → es stall del fs (triage xfs/Longhorn, humano con root).
  Si es otro UID o gigante → chown único vía throwaway + reintento (autorización aparte por escritura en datos).
- Revocar el scope al cerrar el incidente (quitar el bloque `# komga-pod-stall` de `/etc/doas.conf`).
