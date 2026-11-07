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
- Un backend `127.0.0.1:<puerto>` es el **proxy port de Envoy en el netns del
  host** (L7 LB). Ver §3: no es alcanzable desde el netns de un pod.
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
  (`127.0.0.1:18166`, `127.0.0.1:11809`): un listener loopback-only es la pista
  de que el backend L7 no es alcanzable desde fuera del netns del host.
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
- Consecuencia por clase de cliente:
  - **host netns** (procesos del nodo, contenedores podman del host): funciona —
    la entrega a `127.0.0.1` ocurre en el netns correcto.
  - **netns de un pod**: el DNAT a `127.0.0.1` apunta al loopback del propio pod,
    donde nadie escucha ⇒ SYN muerto, sin traza en hubble, timeout del cliente.
- **CORREGIDO (2026-11-07):** el TIL
  `docs/til/2026-10-17-cilium-gateway-l7-unreachable-from-node-host-netns.md`
  documentó **lo inverso**: el host netns NO alcanzaba los listeners L7 y los
  **pods sí**. Ese TIL registra además que en esa fecha los frontends L7
  aparecían **sin backends** en `cilium-dbg service list`. Hoy aparecen con
  backend `127.0.0.1:<proxy-port>` y los pods no llegan. **Hay un cambio de
  comportamiento entre el 2026-10-17 y el 2026-11-07 en cómo se representa y se
  alcanza el backend L7**, y es el candidato fuerte a causa raíz. No asumir que
  ninguno de los dos TIL/diagnósticos vale para la otra fecha.
- Sospecha concreta a validar: `bpf-lb-sock` ("socketLB") está en `false` en
  `cilium-config`. El socket-LB es el mecanismo que redirige en `connect()` al
  proxy port de loopback; sin él, un pod que resuelve a `127.0.0.1:<port>` por
  DNAT de TC no tiene a dónde ir. **[SOSPECHA — falta contrastar con la doc de
  la versión y reproducir.]**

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

## 5. Preguntas abiertas para completar este borrador

- [ ] ¿Qué cambió entre 1.20.x y v1.20.4 en la representación del backend L7
      (`sin backend` → `127.0.0.1:<proxy-port>`)? Revisar release notes/upstream.
- [ ] ¿`bpf.lbSock: true` restaura el camino pod→L7 sin romper TPROXY ni las
      políticas L7 existentes? Requiere prueba controlada + canary.
- [ ] Segundo defecto sin explicar: pod→VIP `:9444` (backend **pod real**, no
      loopback) también falla con policy abierta. Puede ser una capa distinta
      (routing a IP del nodo desde netns de pod) o la misma mal medida.
      Verificar con policy abierta y captura en `cilium_host`.
- [ ] ¿Cómo estaba CI verde el 2026-11-03 si el camino pod→Gateway hoy no existe?
      El TIL del 10-17 dice que los pods SÍ llegaban: cerrar la línea de tiempo.
- [ ] Contrato de `toFQDNs` + DNS proxy: por qué el cache tenía entradas y aun
      así el test con `toCIDR` explícito no cambió nada (probablemente porque el
      bloqueo real nunca fue policy — ver §1.4).

## 6. Procedencia

- `odd/tasks/gateway-envoy-repair.md` L31–L35 (mediciones de la sesión).
- `docs/til/2026-10-17-cilium-gateway-l7-unreachable-from-node-host-netns.md`.
- `docs/research/hostlegacyrouting-roi.md` (por qué H1 no es el fix).
- `docs/research/gateway-envoy-postmortem.md` (síntesis del incidente).
- Engram: obs 1410 (pod→Gateway estructural), 1415 (knobs sin efecto),
  1465 (veredicto post-power-cycle), 1469 (mirror del feature document).
