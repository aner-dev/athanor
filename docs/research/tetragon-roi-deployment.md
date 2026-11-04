# Tetragon — análisis de ROI para el homelab (borrador)

**Estado:** borrador de evaluación. No hay decisión de despliegue tomada.
**Origen:** incidente del Gateway (2026-11-02 → 11-04). Ver
`docs/research/postmortem-2026-11-04-gateway-proxy-return.md`.
**Pregunta que responde:** ¿Tetragon habría acortado este incidente? ¿Vale desplegarlo por eso?

---

## 1. Veredicto en una línea

**Habría acortado la atribución, no el diagnóstico.** Tetragon te habría dicho en segundos
*qué proceso* estaba colgado conectándose a *qué pod*; no te habría dicho *por qué* el reply
se perdía, porque el paquete murió en una decisión de ruteo y eso está fuera de su plano de
observación. Para este incidente puntual, un watcher del tracepoint `skb:kfree_skb` valía más
que Tetragon — y cuesta dos órdenes de magnitud menos.

**Recomendación:** no desplegarlo *por este incidente*. Evaluarlo por su valor propio
(seguridad de runtime y forense de procesos), y antes cerrar el hueco barato (sección 6).

---

## 2. Qué es y qué observa

Tetragon es observabilidad y enforcement de seguridad basados en eBPF (proyecto Cilium, hoy
Cisco/Isovalent). Corre como DaemonSet y hookea funciones del kernel con kprobes, tracepoints
y LSM hooks.

| Plano | Qué entrega |
|---|---|
| Procesos | `execve`/`exit`, argumentos, binario, pid, uid, pod/cgroup |
| Archivos | accesos, escrituras, con contexto de proceso |
| Red | eventos de socket: `connect`, `close`, transiciones de estado TCP, con proceso y pod |
| DNS | consultas y respuestas con proceso |
| Syscalls | trazas selectivas y enforcement (bloqueo, kill) |

La clave conceptual: **Tetragon observa operaciones sobre sockets y syscalls, no paquetes**.
Su unidad es "el proceso X hizo Y", no "el paquete P tomó la ruta R".

---

## 3. Contra el incidente real, punto por punto

### 3.1 Lo que sí habría dado (y costó caro obtener)

| Dato | Cómo lo obtuvimos | Con Tetragon |
|---|---|---|
| `cilium-envoy` es el proceso que conecta | `ss -tnpe \| grep <pod-ip>` + inferencia sobre netns | directo, en un stream, con pod y cgroup |
| El destino exacto (`10.42.67.252:3000`) | ídem | directo |
| La conexión queda en `SYN_SENT` y muere | `ss` + contadores de Envoy | transiciones de estado TCP con timestamps |
| La línea de tiempo (168 intentos) | contadores de Envoy, a mano | agregable por proceso/destino |
| Contraste con kubelet (que sí llegaba) | comparación manual de flujos en `monitor` | dos queries |

Ese bloque de atribución se comió **días de la sesión anterior**, con batches manuales de
`doas`. Con Tetragon habría sido una consulta. Ése es el valor real y no es menor.

### 3.2 Lo que NO habría dado (la causa raíz)

El paquete no murió en una operación de socket: murió en `fib_lookup`, después de que Cilium
lo entregó al stack. Tetragon de fábrica no expone:

- el `skb->mark` del socket (`0x80b00`),
- el contenido del `ip rule` / tabla de políticas,
- el veredicto de ruteo para un paquete con marca.

Y hay una trampa: `cilium-dbg monitor` mostraba `-> stack` y **era cierto** — Cilium cumplió.
La falla estaba un paso después, donde termina la visibilidad de Cilium. Tetragon vive en un
plano equivalente (funciones de socket del kernel), así que **hereda el mismo punto ciego**.

*Nuance honesto:* Tetragon **puede** apuntarse ahí con una `TracingPolicy` custom (kprobe
sobre `ip_route_input_slow` / `fib_lookup` capturando argumentos y mark). Es técnicamente
posible. Pero no viene nada empaquetado que lo haga, y escribirlo requiere ya saber qué
buscar — o sea, requiere haber resuelto el problema.

---

## 4. El hueco real, nombrado

El incidente tuvo **dos** fallas de observabilidad distintas y conviene no mezclarlas:

1. **Atribución** — "no sé qué proceso está fallando". Tetragon la resuelve bien.
2. **Decisión de ruteo** — "el paquete llegó al kernel y no sé adónde fue". Tetragon **no** la
   resuelve; el kernel sí, vía `skb:kfree_skb`.

Para el punto 2 la herramienta es del kernel, no un agente:

```
tracepoint:skb:kfree_skb      # location (símbolo) + reason
```

Con `dropwatch`, `bpftrace` o `perf trace`. Es la respuesta canónica a "¿en qué punto exacto
murió este skb?".

**Autocrítica registrada:** en este incidente no se usó al principio. Se llegó a él después de
tres knobs equivocados. Si se hubiera corrido en la primera hora, el `location` habría apuntado
al ruteo por marca casi de inmediato.

---

## 5. Costo de desplegarlo acá

| Dimensión | Evaluación |
|---|---|
| Recursos | DaemonSet, 1 pod por nodo. Consumo bajo pero **hay que medirlo**, no estimarlo: la regla del repo es dimensionar con `free` + `capacity-analyst` frescos. Con 27 GiB y ~9 disponibles al momento del incidente, entra; no se asume. |
| Kernel | Requiere BTF (este kernel 7.1.9 lo tiene); sin headers extra |
| Convivencia con Cilium | Ambos son eBPF. Conviven, pero es un plano más que puede fallar y un consumidor más de mapas/CPU en el nodo que ya fue escenario de dos incidentes de datapath |
| Operación | Nuevo DaemonSet, nuevas políticas, nuevo ciclo de upgrades; hoy no hay nada de Tetragon en el repo ni en el cluster |
| Vista | Es una herramienta de *seguridad* de runtime. Desplegarla solo para debugging sería usar un martillo hidráulico para colgar un cuadro |

---

## 6. Orden de valor (lo que sí conviene hacer antes)

1. **Watcher de drops de kernel.** `skb:kfree_skb` filtrado por pod-CIDR, con alerta a ntfy.
   Barato, sin DaemonSet nuevo, y cubre exactamente el punto ciego que ni Cilium ni Tetragon
   cubren. Encaja con el patrón `watcher-author` del repo.
2. **Watcher de salud del gateway.** Probar las piernas (VIP, SNI, cada hostname) y avisar en
   la transición 200 → 503. `blackbox-exporter` ya existe; falta la cobertura de las piernas.
3. **Cheat-sheet operativo** (sección 7) dentro de una skill, para que el próximo agente no
   recorra las mismas tres pistas falsas.
4. **Tetragon**, recién después y por su valor propio de seguridad.

---

## 7. Cheat-sheet que el incidente justifica (semilla de skill)

Orden de medición, de más barato a más caro:

```sh
# 1. ¿El listener está vivo? (sin SNI, no confunde upstream con listener)
curl -k -s -o /dev/null -w '%{http_code} %{time_total}\n' https://<VIP>/ 
# 404 en ~ms = listener OK, TLS OK; el problema es upstream

# 2. Atribución: ¿quién conecta y con qué marca?
ss -tnpe | grep <pod-ip>
# da proceso, pid, cgroup y fwmark en una línea

# 3. ¿Qué implica esa marca para el ruteo?
ip route get <destino> mark <0x...>

# 4. ¿Llegó al stack? (contadores, sin root)
cat /proc/net/snmp /proc/net/netstat   # delta idle vs ventana con el fallo

# 5. ¿Dónde murió el skb? (la que faltó usar primero)
bpftrace -e 'tracepoint:skb:kfree_skb { printf("%s %d\n", args->location, args->reason); }'

# 6. ¿Qué dice el proxy?
cilium-dbg envoy admin clusters | grep -E '<cluster>.*(cx_connect_fail|rq_success)'
```

Regla que sale del incidente: **medir con conexiones nuevas, no reusadas**. Envoy mantiene
upstreams vivos; un `200` puede ser caché de una conexión anterior.

---

## 8. Triggers para revisar esta decisión

- Si aparece la necesidad de **forense de procesos** (quién ejecutó qué, en qué pod) como
  requisito de auditoría o seguridad.
- Si se adopta enforcement de runtime por política (bloqueo de syscalls, kill de procesos).
- Si el riesgo de cadena de suministro pasa a ser un objetivo declarado del homelab.
- Si el watcher de `kfree_skb` resulta insuficiente para más de un incidente.

Mientras ninguna de esas se cumpla, la respuesta sigue siendo: **no por debugging**.

---

## 9. Lo que este análisis no decide

No decide si Tetragon es bueno (lo es, para lo suyo). No decide capacidad — eso pide
`capacity-analyst` con números frescos. No reemplaza un ADR si algún día se adopta: esa
decisión merece su propio documento con sus gates.
