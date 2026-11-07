# DRAFT — Atlas de debugging low-level de Cilium (cilium-dbg, hubble, podman del host)

**Status: DRAFT, en construcción.** Nace en la sesión del 2026-11-07 sobre
`fix/gateway-envoy-repair` y **se sigue rellenando durante toda la sesión y el
worktree**. Regla de este documento: cada afirmación lleva la invocación o el
`path:line` que la respalda, y toda trampa de lectura que haya producido una
conclusión falsa se registra **con el caso concreto que la produjo**, no como
consejo genérico.

Destino: contexto curado para (a) mejorar el harness del agente y (b) sembrar
una skill de agente de debugging de networking en Cilium (candidata:
`.agents/skills/cilium-datapath-debug/`, que en esta rama todavía no existe).

## 0. Cómo extender este documento

- Una entrada por comando o por trampa, nunca por sesión.
- Si una conclusión previa se cae, **no borrar**: agregar `CORREGIDO:` con la
  medición que la refuta. El valor está en el error, no en la versión limpia.
- Marcar `[VERIFICADO <fecha>]` o `[SOSPECHA]`. No mezclar.

## 1. Atlas de comandos

### 1.1 `cilium-dbg service list` — el estado de traducción de Services

Salida real (2026-11-07, athanor-node-01, Cilium v1.20.4):

```
ID    Frontend                   Service Type   Backend
98    10.43.249.204:80/TCP       ClusterIP      1 => 127.0.0.1:18166/TCP (active)
99    10.43.249.204:443/TCP      ClusterIP      1 => 127.0.0.1:18166/TCP (active)
103   192.168.100.241:443/TCP    LoadBalancer   1 => 127.0.0.1:18166/TCP (active)
```

- Es la vista **autoritativa** de "¿este Service tiene frontend y a dónde va?".
- **No imprime nombres de Service.** Columnas: `ID`, `Frontend`, `Service
  Type`, `Backend`. Para mapear nombre→entrada, primero sacar ClusterIP/LB IP
  con `kubectl get svc` y después buscar **por IP**, nunca por nombre.
- Un backend `127.0.0.1:<puerto>` es el **proxy port de Envoy** (L7 LB). **No es un backend ruteable**: el campo que lo contiene guarda el puerto del proxy en network byte order y `cilium-dbg` lo decodifica para mostrarlo (upstream PR #31503 y PR #47164). Es decir: `127.0.0.1:18166` **no** significa "DNAT a loopback", significa "esta entrada L7 apunta al proxy port 18166 de Envoy". Ver §3 para la corrección de la corrección.
- Backend vacío = sin endpoints. `(active)` / `(inactive)` es salud del backend.
- Medido: 109 líneas el 2026-11-07; dos gateways programados idénticamente.

### 1.2 `cilium-dbg bpf lb list` — el mapa LB de eBPF

```
192.168.100.241:80/TCP (0)   0.0.0.0:0 (102) (0) [LoadBalancer, l7-load-balancer] (L7LB Proxy Port: 18166)
192.168.100.241:2222/TCP (0) 0.0.0.0:0 (104) (0) [LoadBalancer]
192.168.100.241:9444/TCP (1) 10.42.132.39:8443/TCP (105) (1)
192.168.100.241:0/ANY (0)    0.0.0.0:0 (0) (0) [LoadBalancer, non-routable]
```

- `[l7-load-balancer]` + `L7LB Proxy Port` = listener L7 servido por Envoy.
- El comodín `:0/ANY [non-routable]` **no es** un frontend real: es el marcador
  de "esta IP es LB pero no hay nada genérico". No confundirlo con ausencia.
- `(0) 0.0.0.0:0` como backend = sin backend en el mapa.
- **TRAMPA (caso real 2026-11-07):** leí esta salida como "no existe frontend
  para `:443`" y construí una conclusión entera encima. Era falso: `service
  list` mostraba el `:443` programado con backend activo. `bpf lb list` no es
  la vista completa de los listeners L7. **Contrastar siempre con §1.1 antes
  de afirmar que algo "no está programado".**

### 1.3 `cilium-dbg envoy admin metrics` / `stats`

- Nombres con prefijo `envoy_` y el cluster entre comillas:
  `envoy_cluster_upstream_cx_connect_fail{envoy_cluster_name="kube-system/cilium-gateway-internal-gateway/forgejo_forgejo-forgejo-http_3000"}`
- Discriminadores útiles y su lectura:

| Métrica | Lectura |
|---|---|
| `upstream_cx_connect_fail` / `connect_timeout` | el SYN no completa hacia el backend |
| `upstream_rq_pending_active` | request colgado en vuelo (firma del incidente: 1 sostenido) |
| `upstream_rq_total` vs `upstream_rq_completed` | completadas vs emitidas; divergencia = cola |
| `upstream_cx_http1_total` | conexiones HTTP/1 realmente establecidas |

- **Un cluster sano es `connect_fail 0`, `pending 0`, `completed ≈ total`.** El
  2026-11-07 post-power-cycle: `162/166/0` = sano. Durante el incidente:
  `connect_fail 132`, `rq_success 0`, `pending_active 1`.
- `stats` puede no devolver nada según la ruta de admin de la versión; `metrics`
  es la que funcionó en v1.20.4.

### 1.4 `hubble observe` — el veredicto por flujo

- Filtros que sirven: `--from-namespace`, `--from-pod`, `--to-pod`,
  `--verdict DROPPED`, `--protocol tcp`, `--type l7`, `--last N`, `--follow`.
- **`--type l7` devuelve vacío si la visibilidad L7 no está habilitada**, y eso
  NO significa "no hubo requests". Vacío ≠ ausente.
- **TRAMPA (caso real 2026-11-07):** usé `--to-identity 6` y obtuve cero flujos,
  lo que parecía "no hay tráfico". Con el filtro sin restringir aparecían los
  flujos. Un filtro demasiado específico produce el mismo silencio que la
  ausencia de tráfico.
- Ausencia de traza con timeout del cliente ⇒ el paquete salió y murió fuera de
  los hooks instrumentados (DNAT a un destino no entregable). Presencia de
  `DROPPED`/policy-verdict ⇒ es policy, no datapath. **Esa es la discriminación
  de oro: timeout-sin-traza = datapath; timeout-con-DROPPED = policy.**

### 1.5 Estado del agente y del Gateway

- `cilium-dbg status` → modo de datapath (`Routing: Native`, `Host: BPF`,
  TCX, KPR, masquerade). Leer antes de teorizar sobre eBPF host routing.
- `kubectl -n kube-system get gateway <n> -o jsonpath='{.status.conditions}'` →
  `Accepted=True Programmed=True` significa "Cilium cree que lo programó". **No
  prueba alcanzabilidad**; el 2026-11-07 el gateway estaba `Programmed=True`
  mientras el camino desde pods estaba muerto.
- `ss -tlnp` en el host revela los proxy ports de Envoy
  (`127.0.0.1:18166`, `127.0.0.1:11809`). **CORREGIDO (ver §3.1):** no leerlo
  como "DNAT a loopback". Es el puerto del proxy decodificado; la entrega real
  es redirect/TPROXY. Sirve para confirmar que Envoy escucha, no para inferir
  ruteo.
- `cilium-dbg statedb dump` sirve para services/endpoints, pero **no** para el
  cache FQDN; no asumir que un `rg` sobre él responde preguntas de `toFQDNs`.

## 2. Trampas de lectura que ya produjeron conclusiones falsas

Registradas porque costaron dos conclusiones incorrectas en una sola sesión.
Son errores de **método**, no de Cilium.

1. **Silencio de un `rg` no es prueba de ausencia.** Dos casos el 2026-11-07:
   (a) `cilium-dbg service list | rg internal-gateway` no matchea porque la
   salida no tiene nombres → lo leí como "no existe"; (b) `rg 'level=(error|warn)'`
   sobre logs en formato JSON (`{"level":"error"}`) da 0 hits y parece "sano".
   **Regla: antes de llamar limpio a un search, probar que el buscador matchea
   algo que sabés que existe** (contraprueba positiva obligatoria).
2. **`$?` después de un pipe mide el último comando.** `git ls-remote | head -3`
   devolvió `exit=0` mientras git había fallado con 128. Leer el exit del
   comando, no del pipe.
3. **`| tail -1` sobre stderr de un cliente se come el diagnóstico.** Tres tests
   seguidos mostraron solo `command terminated with exit code 1`; el mensaje útil
   (`wget: download timed out`) estaba dos líneas más arriba.
4. **Errores tipográficos de template en `--format` de podman/kubectl** (`{{.Id}}`
   vs `{{.ID}}`) devuelven cadenas vacías que se propagan como "no hay nada".
5. **`head -N` trunca dumps y crea falsos negativos**: un dump de mapas cortado
   a 60 líneas sostuvo durante una sesión entera la teoría de "generación rancias
   duplicadas" que luego murió.
6. **No confundir "el proceso vive desde X" con "el nodo no reinició".** `pod AGE`
   incluye el tiempo apagado (etcd persiste); la señal de boot real es el storm
   de container-restarts.
7. **`ip route get <dst> from <src>` sin `iif` miente.** Con `iif cilium_host`
   resuelve correctamente. (Fuente: `odd/tasks/gateway-envoy-repair.md` L7.)

## 3. Topología del Gateway L7 y por qué importa el netns

Estado medido el 2026-11-07 (Cilium v1.20.4):

- Los listeners L7 del Gateway tienen como backend el **proxy port de Envoy en
  loopback del host**: `192.168.100.241:443 → 127.0.0.1:18166`,
  `192.168.100.240:443 → 127.0.0.1:11809`.
- Consecuencia por clase de cliente (modelo vigente tras §3.1):
  - **host netns** (procesos del nodo, contenedores podman del host): funciona —
    la redirección al proxy se resuelve en el netns correcto.
  - **netns de un pod**: la redirección al proxy NO se completa ⇒ SYN muerto,
    sin traza en hubble, timeout del cliente. **No describirlo como "DNAT a su
    propio loopback"**: el display `127.0.0.1:<puerto>` es el proxy port
    decodificado, no el destino del paquete.
- **CORREGIDO (2026-11-07):** el TIL
  `docs/til/2026-10-17-cilium-gateway-l7-unreachable-from-node-host-netns.md`
  documentó **lo inverso**: el host netns NO alcanzaba los listeners L7 y los
  **pods sí**. Ese TIL registra además que en esa fecha los frontends L7
  aparecían **sin backends** en `cilium-dbg service list`. Hoy aparecen con
  backend `127.0.0.1:<proxy-port>` y los pods no llegan. **Hay un cambio de
  comportamiento entre el 2026-10-17 y el 2026-11-07 en cómo se representa y se
  alcanza el backend L7**, y es el candidato fuerte a causa raíz. No asumir que
  ninguno de los dos TIL/diagnósticos vale para la otra fecha.
- **CORREGIDO (2026-11-07):** el TIL
  `docs/til/2026-10-17-cilium-gateway-l7-unreachable-from-node-host-netns.md`
  documentó **lo inverso**: el host netns NO alcanzaba los listeners L7 y los
  **pods sí**. Ese TIL registra además que en esa fecha los frontends L7
  aparecían **sin backends** en `cilium-dbg service list`. Hoy aparecen con
  backend `127.0.0.1:<proxy-port>` y los pods no llegan. **Hay un cambio de
  comportamiento entre el 2026-10-17 y el 2026-11-07 en cómo se representa y se
  alcanza el backend L7**. Verificar qué versión de Cilium corría el 10-17.

### 3.1 Segunda corrección del mismo día — el "loopback" era un artefacto de display

Escribí arriba que el backend `127.0.0.1:<puerto>` era la causa ("DNAT a
loopback del pod"). **Es falso como mecanismo.** Upstream lo aclara:

- Para servicios con flag `l7-load-balancer`, el campo `BackendID` **no es un
  backend**: almacena el **puerto del proxy de Envoy** en network byte order, y
  las versiones recientes de `cilium-dbg` lo decodifican y lo imprimen como
  `127.0.0.1:<puerto>` (PR #31503, PR #47164). La salida cruda histórica era
  `0.0.0.0:0 (30) (0) [.., l7-load-balancer]`; ambas formas son la misma cosa.
- La entrega real al proxy es un **redirect/TPROXY**, no un DNAT: la doc de
  Gateway API dice que el tráfico que llega al Service se reenvía a Envoy
  transparentemente por `TPROXY`, y que con `bpf.tproxy=false` (default) el
  TPROXY lo implementa iptables, así que el nodo necesita iptables.
- Por lo tanto lo que está roto es **la redirección al proxy para tráfico
  originado en pods**, no un destino ruteable mal elegido. Clase upstream ya
  reportada: #39531 (l7lb, pod-to-service intermitente), #44187 y #47400
  (asimetrías de alcanzabilidad del Gateway).

Sospechosos concretos a probar en k3d (no en vivo): `bpf-lb-sock: false`,
`enable-bpf-tproxy: true` + `external-envoy-proxy: true`, y la versión exacta
(1.20.4) contra la que corría el 2026-10-17. **[SOSPECHA — sin confirmar.]**

## 4. Adyacencias de CI (podman del host)

- El runner de Forgejo corre como pod **sin runtime propio**: usa el socket de
  podman del host vía `DOCKER_HOST=unix:///run/user/1000/podman/podman.sock`
  (hostPath `podman-socket`). Los jobs son contenedores `FORGEJO-ACTIONS-TASK-*`
  en bridges `WORKFLOW-*`, con entrypoint `tail -f /dev/null` (esperan `exec`).
- Diagnóstico rápido de un job colgado, en este orden:
  1. `podman ps -a --filter name=FORGEJO-ACTIONS` — contenedores que quedan
     `running` para siempre = el runner abandonó el job.
  2. `podman exec <c> cat /proc/net/route` y `/etc/resolv.conf` (la imagen no
     trae `ps`; leer `/proc/<pid>/cmdline` para ver procesos).
  3. `podman exec <c> git ls-remote <url>` reproduce el camino del checkout.
- El prefijo del log del runner **distingue el lado**: `⚙️ [runner]:` es el
  daemon (netns del pod); el resto es el job (netns del host). Un mismo síntoma
  puede venir de dos redes distintas — no colapsarlos.
- `podman events --since 5m --stream=false --format '{{.Time}} {{.Type}} {{.Status}} {{.Name}}'`
  da la secuencia create/start/exec/exec_died/kill/remove y expone el ciclo real.
- Los timestamps `Exited (0) 292 years ago` son `FinishedAt` en cero: **artefacto
  de display de podman**, no corrupción ni skew de reloj.

## 3.2 Pista A (esquivar el Gateway en CI) NO es viable — verificado

El `clone_url` que el runner usa no es configurable del lado del runner: viene
en el payload de la task, construido por Forgejo desde `ROOT_URL`.

- Medido leyendo el payload real que el runner extrajo al contenedor del job:
  `podman exec <c> cat /var/run/act/workflow/event.json` →
  `repository.clone_url = https://forgejo.athanor.local/forgejo_admin/athanor.git`.
- El clone lo hace **el runner** (no el job): el log muestra
  `git ... -C /data/.cache/act/<hash> ...` con prefijo `⚙️ [runner]:`.
- Forgejo solo documenta `[server] ROOT_URL` y `[server] LOCAL_ROOT_URL`.
  `ROOT_URL` gobierna el `clone_url`; cambiarlo rompe browsers/TLS/cookies.
  `LOCAL_ROOT_URL` es para los workers internos de Forgejo, **no** para el
  runner. No hay override de clone URL para runners en el cheat sheet.
- Conclusión: **no existe una Pista A limpia.** Mientras pod→Gateway L7 esté
  roto, la CI no puede clonar. El único camino a CI verde es arreglar el
  datapath (o esperar un fix upstream).

## 5. Preguntas abiertas para completar este borrador

- [x] Reproducir en k3d (2026-11-07, L38): HECHO. Cilium 1.20.3 con defaults
      reproduce `pod → Gateway L7 ClusterIP:80` = timeout; socket-LB y tproxy
      quedan falsados. Siguiente: bisect de versión (ver §5.1).
- [ ] Confirmar qué versión de Cilium corría el 2026-10-17, cuando el TIL dice
      que los pods SÍ alcanzaban los listeners L7. (Explorer en curso; registrar
      chart + imagen + commit.)
- [ ] Segundo defecto sin explicar: pod→VIP `:9444` (backend **pod real**) también
      falla con policy abierta. Puede ser una capa distinta (routing a IP del
      nodo desde netns de pod) o la misma mal medida. Verificar con policy
      abierta y captura en `cilium_host`.
- [ ] ¿Cómo estaba CI verde el 2026-11-03 si el camino pod→Gateway hoy no existe?
      El TIL del 10-17 dice que los pods SÍ llegaban: cerrar la línea de tiempo.
- [ ] Contrato de `toFQDNs` + DNS proxy: por qué el cache tenía entradas y aun
      así el test con `toCIDR` explícito no cambió nada (probablemente porque el
      bloqueo real nunca fue policy — ver §1.4).

## 5.1 Bisect de versión en k3d (plan vigente)

Objetivo: convertir "nos pasa" en "se rompió entre X e Y".

- Punto de referencia sano: versión que corría el 2026-10-17 (TIL dice pods SÍ
  llegaban). Candidata a confirmar por el explorer (timeline de chart/imagen).
- Punto roto: 1.20.3 (repro de L38) y 1.20.4 en vivo (misma firma).
- Método por versión candidata: `cilium install --version <v>` en clúster k3d
  limpio + CRDs Gateway API v1.5.0 experimental (`--server-side`, por el límite
  de annotations) + `gatewayAPI.enabled=true` con `k8sServiceHost/Port`
  explícitos (trampa #9) + manifiestos `/tmp/gw-repro/` + probe
  `pod → Gateway ClusterIP:80`.
- Criterio de parada: primera versión sana encontrada → reportar rango a
  upstream con esta evidencia; si ninguna versión vieja sana aparece, el caso
  es "siempre roto en este modo" y se documenta como tal.

## 6. Procedencia

- `odd/tasks/gateway-envoy-repair.md` L31–L35 (mediciones de la sesión).
- `docs/til/2026-10-17-cilium-gateway-l7-unreachable-from-node-host-netns.md`.
- `docs/research/hostlegacyrouting-roi.md` (por qué H1 no es el fix).
- `docs/research/gateway-envoy-postmortem.md` (síntesis del incidente).
- Engram: obs 1410 (pod→Gateway estructural), 1415 (knobs sin efecto),
  1465 (veredicto post-power-cycle), 1469 (mirror del feature document),
  1483 (inversión de alcanzabilidad pod→Gateway desde el 2026-10-17).

### 3.3 Hipótesis fuerte y concreta: socket-LB sólo en host-ns

Config viva el 2026-11-07 (`cilium-config`):

```
kube-proxy-replacement            true
bpf-lb-sock                       false
bpf-lb-sock-hostns-only           true
enable-bpf-tproxy                 true     # default upstream: false (iptables)
enable-l7-proxy                   true
enable-envoy-config               true
enable-gateway-api                true
enable-xt-socket-fallback         true
```

Lectura: `bpf-lb-sock-hostns-only: true` habilita socket-LB **sólo para el netns
del host** y lo deja apagado para pods. Eso reproduce exactamente la asimetría
medida:

| Cliente | socket-LB aplica | Resultado |
|---|---|---|
| proceso/contenedor del host | sí (hostns-only) | el `connect()` al VIP se redirige al proxy port de Envoy → **funciona** |
| pod | **no** | sin redirección en `connect()`; el camino TC no tiene backend ruteable para el servicio L7 → SYN muerto, sin traza |

Y la doc de Gateway API suma el otro ingrediente: el reenvío al proxy es
**TPROXY**, que con el default `bpf.tproxy=false` lo implementa **iptables** —
acá está en `true`, o sea eBPF. O sea: dos desvíos del default
(`bpf-lb-sock-hostns-only`, `enable-bpf-tproxy`) sobre el mismo camino.

**Predicción falsable:** con `bpf.lbSock: true` (socket-LB para pods), un pod
alcanza `https://<gateway VIP>:443` y, por lo tanto, el runner puede clonar.
Si no se cumple, el sospechoso pasa a `enable-bpf-tproxy`.

**FALSADA (2026-11-07, L38, k3d):** con `bpf-lb-sock=true` +
`hostns-only=false` el pod sigue sin llegar; y con `enable-bpf-tproxy` en
default (iptables) el fallo aparece igual. Ver §3.4. No reabrir sin evidencia
nueva.

### 4.1 Bloqueo del lane k3d (2026-11-07)

`mise run k3d:up` falla en Stage 1/6: `/sys/fs/cgroup is not writable (no cgroup
delegation for this session)`. No es un bug del repo: es un prerequisito de host
que **sólo root puede resolver** (delegar una hoja de cgroup al usuario y
habilitar `cpu,cpuset,io,memory,pids` en `subtree_control`), o levantar un socket
podman rootful efímero. Sin eso, k3d no levanta y no hay validación previa al
cambio en vivo.

**Lección de método (nueva trampa #8):** el job se lanzó como
`mise run k3d:up 2>&1 | tail -40` y el runner reportó **exit 0** aunque la tarea
falló — el `$?` del pipe es el de `tail`. Es la trampa #2 aplicada a la
herramienta que usamos para todo: **cuando el objetivo es el exit code, nunca
pipear a `tail`**; redirigir a archivo y leer, o usar `PIPESTATUS`.

### 4.2 Lane rootful de podman para k3d (operativo, 2026-11-07)

El lane k3d **no** corre sobre el socket rootless del usuario: falla por cgroups.
El repo ya trae un servicio dedicado, `/etc/init.d/podman-rootful-k3d`, que
levanta un API rootful efímero:

```
command="/usr/bin/podman system service --time 0 unix:///run/podman-rootful/podman.sock"
start_pre:  /run/podman-rootful root:aner 0750
start_post: chown root:aner + chmod 0770 del socket
```

- Arranque (humano, root): `doas rc-service podman-rootful-k3d start` — idempotente,
  si ya estaba levantado no hace nada.
- Uso desde el agente: `export DOCKER_HOST=unix:///run/podman-rootful/podman.sock`.
- Verificación de que es el daemon correcto:
  `podman --remote --url unix:///run/podman-rootful/podman.sock info --format 'rootless={{.Host.Security.Rootless}}'`
  → debe imprimir `rootless=false`.
- El socket rootless del usuario (`/run/user/1000/podman/podman.sock`) sigue siendo
  el que consume el **runner de CI**; no son intercambiables.

### 3.4 Reproducción aislada en k3d (2026-11-07) — el fallo NO es de nuestra config

Clúster efímero `fix-gateway-envoy-repair` (k3d v5.9.0 + k3s v1.34.5 + Cilium
**1.20.3 con defaults**, sin Flux, sin L2 announcer, sin VIP, sin nada del stack
de producción), con Gateway API v1.5.0 experimental (¡ojo: Cilium 1.20 exige
`tlsroutes`/`referencegrants` en **v1**, que recién existen en v1.5.0; con v1.2.1
o v1.4.0 el operator no levanta el controlador de Gateway).

| Medición | Resultado |
|---|---|
| `pod → Gateway L7 ClusterIP:80` con defaults (`bpf-lb-sock=false`, `hostns-only=true`) | **timeout** (reproduce producción) |
| `pod → Service ClusterIP normal` (echo:8080) | **OK** (la red del pod está sana) |
| `pod → Gateway L7 ClusterIP:80` con `bpf-lb-sock=true` + `hostns-only=false` | **sigue timeout** |

**Consecuencia: la hipótesis de socket-LB queda FALSADA.** No es
`bpf-lb-sock`, no es `bpf-lb-sock-hostns-only`, y como en k3d `enable-bpf-tproxy`
está en el default (`false`, iptables) y el fallo igual aparece, tampoco es
`enable-bpf-tproxy`. El fallo del camino **pod → Gateway L7** se reproduce sin
ninguna de las desviaciones de producción ⇒ es de la implementación, no de
nuestra config.

Servicio tal como lo ve Cilium en k3d: `10.43.54.40:80/TCP ClusterIP 1 =>
127.0.0.1:17663/TCP (active)`, y Envoy sí tiene el listener
(`gw-repro/cilium-gateway-repro-gw/listener::127.0.0.1:17663`). O sea: el
frontend existe, el listener existe, y el tráfico de un pod igual no llega.

**Confinador metodológico a corregir antes de concluir más:** en k3d el "host" es
el contenedor del nodo, así que `ss` en la estación de trabajo NO ve los proxy
ports (son del netns del nodo de k3d). Cualquier comparación host-vs-pod dentro
de k3d exige `podman exec <nodo-k3d> ss -tlnp`, no `ss` local. Las mediciones de
"host" hechas desde la estación no son evidencia de la clase host-ns de prod.

**Trampa #9 (nueva):** `cilium upgrade` (cilium-cli) hornea el endpoint del
port-forward (`https://0.0.0.0:46027`) si no se le pasan `k8sServiceHost`/
`k8sServicePort` explícitos → el operator entra en CrashLoop y el GatewayClass
queda `Accepted=Unknown`. Es la trampa que la skill `k3d-local-dev` ya documenta
para `install`, y aplica igual a `upgrade`.

### 3.5 Bisect 1.20.1–1.20.3: negativo (2026-11-07)

Mismo clúster k3d, mismos manifiestos, mismo probe `pod → Gateway L7
ClusterIP:80`: 1.20.1=timeout, 1.20.2=timeout, 1.20.3=timeout; control
`pod → echo:8080` OK en los tres. Como prod-10-17 alcanzaba L7 con 1.20.2
(mañana) y 1.20.3 (tarde, tras el fix CEC `7e8eacf`), la conclusión es que el
fallo NO es una regresión de versión en este rango. Siguiente: discriminar
modo/config (L2/VIP, flags gatewayAPI extra de prod, tproxy/external-envoy),
no seguir bajando versiones.

### 3.6 Deltas de modo/config: ninguno restaura (2026-11-07)

Probados de a uno en k3d 1.20.3 (con backend L7 confirmado activo antes de medir):
`gateway-api-alpn/app-protocol=true` → timeout; `bpf-masquerade=true` +
`devices=eth0` → timeout; `bpf-tproxy=true` → inconcluyente (pierde la
programación del backend en la ventana medida, revertido). Asimetría
host-vs-pod replicada: pod normal = timeout sin traza, pod hostNetwork =
refused inmediato, con Envoy `upstream_cx_total 0` en ambos casos.

### 4.3 Operativa del lab: la programación del backend L7 flapea con cada restart

Tras `rollout restart ds/cilium`, `cilium-dbg service list` muestra el frontend
del Gateway SIN backend durante un rato (probe = `refused`). Medir en esa
ventana produce un dato falso. Procedimiento obligatorio: confirmar backend
`1 => 127.0.0.1:<proxy> (active)` antes de cada probe; si no vuelve solo,
`rollout restart deploy/cilium-operator` + espera. **TRAMPA #10:** un `refused`
con backend vacío es artefacto de ventana de reprogramación, no evidencia de
clase de fallo.
