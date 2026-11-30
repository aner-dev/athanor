# Postmortem — reboot deja CSI muerto y forgejo caído (2026-11-30)

**Estado:** recuperado y verificado. Longhorn sano, forgejo sirve HTTP 200, ESO 8/8 verde.
**Severidad:** forgejo + todo lo con PVC Longhorn caído ~4h post-reboot; resto del cluster degradado.
**Trackers canónicos:** sin ODD tracker (incidente operado en vivo, no feature). Doctrina: `docs/research/postmortem-2026-11-26-cordon-csi-outage.md` (misma familia, otra causa).

## 1. Resumen para el que tiene 60 segundos

Tras el reboot el nodo quedó `Ready` pero `longhorn-manager` entró en deadlock consigo mismo (su preflight exige el admission webhook que él mismo sirve; DNS refused durante el flap de Cilium → fatal tras 2m → CrashLoop, 153 restarts). Sin manager no hay CSI (`driver.longhorn.io not found`), sin CSI no hay mounts, y `forgejo-db-1` + app quedaron `Unknown` 22h. El `uncordon` manual no resucita fantasmas: se borran y los controllers recrean. En el camino aparecieron tres pistas falsas (pull de `postgres:16.1` "colgado", ESO en rojo, `personal-site` con 401) con tres veredictos distintos: pull lento pero sano, ESO auto-curado al volver openbao, y `personal-site` roto de antes del reboot. Ningún PVC fue tocado; ningún dato se perdió.

## 2. Impacto

| Plano | Estado durante el incidente |
|---|---|
| Forgejo (UI + SSH :2222) | **Caído** ~4h (pods `Unknown`, luego `Init`/pull) |
| Todo workload con PVC Longhorn | Sin mounts (`FailedMount` masivo) hasta ~12:10 |
| Longhorn plano (manager/csi-plugin/sidecars) | `CrashLoopBackOff` en cadena hasta el delete del manager |
| OpenBao + ESO | `openbao-0 Unknown`, store `InvalidProviderConfig`; se auto-curó (STS + transit auto-unseal, `Sealed false`) |
| `personal-site` | Caído antes y durante (release con digest que da 401); fuera del outage |
| `herdr-resurrect` / PR #1152 | Sin relación con el fix; el pin 0.9.5 salió por su lane |

## 3. Línea de tiempo (hora local -03)

| Cuándo | Qué | Evidencia |
|---|---|---|
| ~08:05 | Reboot del host; k3s + herdr-server arrancan; Cilium reinicia 12-19x | `cilium-d62r8` restarts con `63m ago` a las 09:08 |
| 09:08 | Operador ve `kube-system` (coredns ok 62m) y forgejo `Unknown` 22-23h; hace el `uncordon` olvidado al boot | `kgp` del operador; node pasa a `Ready` |
| 09:15-11:30 | Diagnóstico: node `Ready`; ghosts sin IP 0 restarts; `FailedMount driver.longhorn.io not found`; sidecars csi `CrashLoop` (`/csi/csi.sock` ausente); manager 1/2 153 restarts, fatal webhook healthz | `kubectl get/describe/logs`, `k3s.log` |
| ~12:05 | **Fix 1**: `delete pod longhorn-manager-8j6wm` → `q8mhk 2/2` en ~4m; csi-plugin 3/3, sidecars `Running`, instance-manager sale de `Unknown` solo | `kubectl get pods -n longhorn-system` |
| ~12:20 | **Fix 2**: delete de los 2 fantasmas de forgejo; el Deployment ya había recreado el suyo | `kubectl delete pod -n forgejo ...` |
| ~12:35 | `forgejo-db-1` nuevo queda `Terminating` 8m trabado en pull `postgres:16.1` → `--force --grace-period=0` → recreado; el pull completa (~10m total), `ready=true`, cluster `healthy` | events `Pulling→Pulled→Created→Started`, `bao`-no, `kubectl get cluster` |
| ~12:50 | ESO: store vuelve a `True`; `force-sync` a los 8 externalsecrets → `8/8 SecretSynced` | `kubectl get externalsecret -n forgejo` |
| ~12:55 | App forgejo `1/1`, HTTP 200 en ClusterIP; prune de `Completed` 192→121 pods; personal-site vuelve a schedularse pero 401 persiste (preexistente) | `curl 10.43.122.247:3000 → 200` |
| 13:0x | PR #1152 (herdr 0.9.5) pusheado y abierto — lane separada, no fix del incidente | `gt pr create` → pulls/1152 |

## 4. Hipótesis y veredictos

| # | Hipótesis | Veredicto |
|---|---|---|
| H1 | Falta `uncordon` | Descartada como causa: node `Ready`, pods `Unknown` no resucitan con uncordon (solo habilita scheduling nuevo) |
| H2 | CSI caído | **Confirmada como efecto**; causa = H3. `csidrivers` existía pero sin nodos registrados |
| H3 | Manager en deadlock de webhook | **Causa raíz**. Fatal `startWebhooksByLeaderElection` + DNS refused + v1 Endpoints vacío (ruido: el preflight hace GET, no lee Endpoints). Fix: delete del pod, self-heal ≤2m |
| H4 | DNS roto cluster-wide | Parcial/transitorio: refused a las 12:06 con coredns `Running`; kube-dns endpoints sanos; no reapareció. Sin prueba de cronicidad |
| H5 | Pull de ghcr colgado (containerd wedged) | Descartada: el pull completó (~10m, lento post-boot). `curl ghcr.io → 405` ok; probe `busybox` también lento, no roto. Sin error en `k3s.log` para ghcr |
| H6 | ESO/openbao requiere ceremonia | Descartada: openbao se auto-recuperó (STS + `Sealed false` por transit); bastó `force-sync` |
| H7 | `personal-site` víctima del outage | Descartada: 401 específico a `athanor/personal-site@sha256:07d96…` mientras `portfolio-site` hizo pull fresco ok 12:07. Release roto preexistente (digest ausente o token sin scope); no se tocó su deploy |

## 5. Acciones y no-acciones explícitas

Hecho: delete manager (1 pod) → delete 2 fantasmas forgejo → force-delete db-1 Terminating → prune `Succeeded` cluster-wide (192→121) → delete 4 fantasmas personal-site → `force-sync` ESO → `doas.d/60-agent-observability.conf` (scoped `crictl` read-only).
No hecho a propósito: no se tocó ningún PVC/PV/snapshot; no se tocó `ValidatingWebhookConfiguration` ni el Service del webhook; no se hizo rollback de `personal-site` (decisión del dueño); no se reinició k3s; no se usó token de OpenBao (innecesario); el merge de #1152 espera token humano.

## 6. Observability gap

La degradación (manager <2/2, CSI sin nodos, maxPods por Completed, ESO rojo) se detectó por inspección manual ~1h post-boot. Queda pendiente verificar si alguna regla de vmalert/cilium-hubble la cubre y, si no, proponerla (kube-state-metrics del manager + `FailedMount` rate + conteo de `Completed`). No se afirma que no exista regla: no se auditó el pack de alertas en este incidente.

## 7. Unknowns declarados

- Por qué DNS refused a las 12:06 con CoreDNS `Running` (¿flap de Cilium? — cilium reinició 12-19x en la ventana de boot).
- Por qué el pull tardó 10m+ (¿congestión post-boot o primera descarga real? — el digest no estaba cacheado).
- El 401 exacto de `personal-site` (digest GCado vs token sin scope): distinguirlo exige leer el secret o la API de packages con token — fuera de este incidente.
- `doas -n crictl` sigue pidiendo auth pese a la regla instalada (¿falta `include` en `doas.conf`? — `doas.conf` no es legible sin root; pendiente un `doas cat /etc/doas.conf` humano).

## 8. Links

- TIL deadlock: `../til/2026-11-30-longhorn-webhook-deadlock.md`. TIL fantasmas/maxPods: `../til/2026-11-30-completed-pods-maxpods.md`.
- Research herdr-resurrect (sesión paralela, mismo día): `2026-11-30-herdr-resurrect-native-session.md`.
- Familia: `postmortem-2026-11-26-cordon-csi-outage.md` (misma familia post-reboot, causa distinta: allá cordon, acá webhook).
