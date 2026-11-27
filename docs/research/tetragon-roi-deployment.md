# Tetragon — análisis de ROI para el homelab (borrador)

**Estado:** borrador de evaluación. **Decisión del operador (2026-11-04):** no es mandatorio
ahora ni es una necesidad funcional nacida de este incidente; despliegue previsto a corto plazo
como **observación únicamente** (sin enforcement) y con resources declarados. Triggers de
revisión en la sección 9.
**Origen:** incidente del Gateway (2026-11-02 → 11-04). Ver
`docs/research/postmortem-2026-11-04-gateway-proxy-return.md`.
**Preguntas que responde:** ¿Tetragon habría acortado este incidente? ¿Este incidente *sube*
objetivamente su ROI? ¿Cuánto pesa en recursos reales? ¿Cuánta curva de aprendizaje agrega?

---

## 1. Veredicto en una línea

**Habría acortado la atribución, no el diagnóstico.** Tetragon te habría dicho en segundos
*qué proceso* estaba colgado conectándose a *qué pod*; no te habría dicho *por qué* el reply se
perdía, porque el paquete murió en una decisión de ruteo y eso está fuera de su plano de
observación. Para este incidente puntual, un watcher del tracepoint `skb:kfree_skb` valía más
que Tetragon — y cuesta dos órdenes de magnitud menos.

**Recomendación:** no desplegarlo *por este incidente*. Evaluarlo por su valor propio
(seguridad de runtime y forense de procesos), y antes cerrar el hueco barato (sección 7).

---

## 2. ¿Este incidente sube objetivamente el ROI de Tetragon?

Hay que separar dos afirmaciones que suenan parecidas y no lo son:

| Afirmación | Veredicto |
|---|---|
| "El incidente demostró que hace falta mejor observabilidad" | **Cierto.** Tres planos de telemetría reportaron sano mientras el tráfico moría. |
| "Por lo tanto Tetragon sube de valor" | **Falso como silogismo.** El hueco demostrado no era de Tetragon; era de ruteo por marca. |

Y hay una razón todavía más concreta para no inflar el ROI: **la capacidad que se extrañó ya está
cubierta por otra cosa que sí se entregó**.

- La atribución ("¿quién se cuelga conectando y adónde?") la resuelve `ss -tnpe`, gratis, sin
  DaemonSet. Está documentada en `docs/til/2026-11-04-reading-cilium-skb-marks.md`.
- La causa ("¿por qué se pierde el reply?") la resuelve `ip route get <dst> mark <M>`, también
  gratis, y está en la misma TIL.
- El hueco real ("¿dónde murió el skb?") lo resuelve `skb:kfree_skb`, del kernel, no un agente.

Entonces, objetivamente: el incidente **sí** sube el ROI de la *observabilidad de datapath*, y
**apenas** sube el ROI de Tetragon, porque el delta atribuible a Tetragon se solapa con
herramientas que ya existen y no cuestan runtime.

Contraargumento honesto, para no sesgar: Tetragon da ese dato **continuo y con contexto de
proceso**, no solo cuando alguien se acuerda de correr `ss`. Si la tasa de incidentes de esta
familia es de dos por semana (fue el caso: dos en una semana), el ahorro de atribución es real
y repetido. Lo que lo diluye es que ahora existe el cheat-sheet: el costo de re-derivar el
diagnóstico bajó sin desplegar nada.

**Conclusión de esta sección:** el incidente mueve el ROI de "no justificado por debugging" a
"levemente justificado por atribución repetida", que **sigue por debajo** del watcher de
`kfree_skb`. No lo convierte en una compra obvia.

### 2.1 Mandatorio vs. conveniente

"Necesidad funcional" tiene un significado preciso: **sin esa pieza, algo que se requiere no se
puede hacer**. Con ese criterio, este issue no crea ninguna necesidad funcional:

| Requisito | ¿Se cumple sin Tetragon? |
|---|---|
| El gateway sirve | Sí — la regla de ruteo lo resolvió |
| Diagnosticar esta familia de fallos | Sí — `ss`, `ip route get`, `/proc/net/*`, `monitor`, `kfree_skb` |
| Prevenir la recurrencia del síntoma | Sí — la regla persiste por `local.d` |
| Saber qué proceso conecta a qué pod, continuamente | **No** — y esa sí es la única casilla que Tetragon llena |

La última fila es real pero **no bloquea nada**: es comodidad operativa, no capacidad faltante.
Por eso la clasificación honesta es **conveniente con triggers claros**, no mandatorio — y
tampoco "necesidad naciente", porque lo que este incidente demostró que faltaba
(visibilidad de caída de paquetes en ruteo) no lo provee Tetragon.

---

## 3. Qué observa (y qué no)

Tetragon es observabilidad y enforcement de seguridad basados en eBPF (proyecto Cilium, hoy
Cisco/Isovalent). Corre como DaemonSet y hookea funciones del kernel con kprobes, tracepoints y
LSM hooks.

| Plano | Qué entrega |
|---|---|
| Procesos | `execve`/`exit`, argumentos, binario, pid, uid, pod/cgroup |
| Archivos | accesos, escrituras, con contexto de proceso |
| Red | eventos de socket: `connect`, `close`, transiciones de estado TCP, con proceso y pod |
| DNS | consultas y respuestas con proceso |
| Syscalls | trazas selectivas y enforcement (bloqueo, kill) |

La clave conceptual: **observa operaciones sobre sockets y syscalls, no paquetes**. Su unidad es
"el proceso X hizo Y", no "el paquete P tomó la ruta R". Por eso no ve `fib_lookup`.

---

## 4. Contra el incidente real, punto por punto

### 4.1 Lo que sí habría dado (y costó caro obtener)

| Dato | Cómo lo obtuvimos | Con Tetragon |
|---|---|---|
| `cilium-envoy` es el proceso que conecta | `ss -tnpe \| grep <pod-ip>` | directo, con pod y cgroup |
| El destino exacto (`10.42.67.252:3000`) | ídem | directo |
| La conexión queda en `SYN_SENT` y muere | `ss` + contadores de Envoy | transiciones de estado con timestamps |
| La línea de tiempo (168 intentos) | contadores de Envoy, a mano | agregable por proceso/destino |
| Contraste con kubelet (que sí llegaba) | comparación manual en `monitor` | dos queries |

Ese bloque de atribución se comió días de la sesión anterior, con batches manuales de `doas`.
Con Tetragon habría sido una consulta. Ése es el valor real y no es menor — el problema es que
`ss -tnpe` ya lo da.

### 4.2 Lo que NO habría dado (la causa raíz)

El paquete no murió en una operación de socket: murió en `fib_lookup`, después de que Cilium lo
entregó al stack. Tetragon de fábrica no expone el `skb->mark`, ni el `ip rule`, ni el veredicto
de ruteo.

Y hay una trampa: `cilium-dbg monitor` mostraba `-> stack` y **era cierto** — Cilium cumplió. La
falla estaba un paso después, donde termina la visibilidad de Cilium. Tetragon vive en un plano
equivalente, así que **hereda el mismo punto ciego**.

*Nuance honesto:* puede apuntarse ahí con una `TracingPolicy` custom (kprobe sobre
`ip_route_input_slow` / `fib_lookup` capturando argumentos y mark). Es posible. Pero no viene
nada empaquetado que lo haga, y escribirlo requiere ya saber qué buscar.

---

## 5. Análisis de resources

### 5.1 El presupuesto del nodo (fuente: `docs/conventions/hardware-limits.md`)

| Límite | Valor |
|---|---|
| CPU del nodo | Ryzen 5 5600GT, 6 núcleos / **12 hilos** |
| Reservas no negociables | 4 hilos + 4 GB |
| Disponible para workloads | **≤ 8000m CPU / ≤ 28 GB** |
| **Caps absolutos de requests** | **≤ 7000m CPU / ≤ 24 Gi** |
| Steady-state actual (plano VM, snapshot generado) | 1100m / 2048Mi |
| Headroom vs caps absolutos | **5900m / 22528Mi** |

Lectura: hay margen de sobra. **El fit no es el problema.** El problema sería otro: dos agentes
eBPF privilegiados en el mismo nodo que ya fue escenario de dos incidentes de datapath.

### 5.2 Qué consume Tetragon realmente (evidencia medida, no estimada)

| Fuente | Escenario | CPU | Memoria |
|---|---|---|---|
| gist de validación (nodo real) | reposo | 4–6m | ~117 MiB |
| ídem | pico de 1000 iteraciones | 9m | ~125 MiB |
| Benchmark Dedico | 120 pods, 3 TracingPolicies | 45m avg / 110m p99 | 95 MiB |
| `safeguard.sh` (EKS c6i.4xlarge) | **24 TracingPolicies** activas | 180m avg | 280 MiB RSS |

Dos matices que importan para *este* nodo:

- **Los mapas eBPF per-CPU escalan con los hilos.** `cilium/tetragon#4394` documenta el problema
  en nodos de 32–128 CPUs. Con 12 hilos el footprint es varias veces menor que el peor caso
  reportado.
- **El chart oficial trae `resources: {}`** — sin requests ni limits. Declararlos no es opcional:
  sin requests el pod queda en QoS `BestEffort`, y un limit ajustado lo reinicia justo durante un
  incidente, que es cuando más se lo necesita.

**Envelope de planificación recomendado para este nodo:** requests `100m / 256Mi`, limits
`500m / 512Mi` (categoría *Pequeño* de la tabla del repo, con la fila de agentes de nodo agregada
en `hardware-limits.md` a partir de este análisis). Queda **muy** por debajo del headroom.

### 5.3 Veredicto de fit

- **Recursos: no es un problema.** ~100m/256Mi de request sobre 5900m/22528Mi de headroom es
  ruido estadístico.
- **El costo real no es de recursos, es de superficie:** capacidades `SYS_ADMIN`, `SYS_PTRACE`,
  `SYS_RESOURCE`, `DAC_OVERRIDE`, `hostPID`, más un agente eBPF nuevo compitiendo por planos que
  ya se rompieron dos veces. Eso no se mide en milicores.

---

## 6. Complejidad de despliegue y curva de aprendizaje

### 6.1 Desplegarlo: mecánicamente fácil

Encaja en lo que ya sabés hacer, sin conceptos nuevos de operación:

- HelmRelease vía Flux (mismo patrón que `cilium-hr`), chart `cilium/tetragon`.
- Requisitos: kernel ≥ 4.19 con BTF (tenés 7.1.9 con BTF — Cilium ya lo usa), `hostPID`,
  capacidades ya listadas, y `/sys/kernel/btf/vmlinux` montado.
- Por defecto **filtra el namespace `kube-system`**, lo cual evita el ruido del propio Cilium.
- Salida: eventos JSON a stdout/archivo → se enchufa a VictoriaLogs con el mismo pipeline que ya
  tenés.

Es una tarde, no una semana. El riesgo de despliegue es bajo; el riesgo de *enforcement*
(distinto, sección 6.3) no.

### 6.2 La curva de aprendizaje: incremento, no reinicio

Comparado con estos 8 meses de Cilium, la respuesta honesta es **no, no es otra Cilium**.

| Lo que ya tenés de Cilium | Lo que Tetragon reusa |
|---|---|
| Modelo mental de eBPF: programas que se enganchan a funciones del kernel | idéntico |
| Mapas BPF, per-CPU, memlock, BTF | idéntico |
| Selectores estilo label para "a quién aplico" | idéntico en espíritu |
| Identidad de workload por pod/cgroup/namespace | idéntico |
| Formato de salida JSON hacia el stack de observabilidad | idéntico |

Lo que es genuinamente nuevo:

1. **Pensar en términos de "qué función del kernel responde mi pregunta"**. Cilium te da eso
   empaquetado (`monitor`, `hubble`, `bpf ct`). Tetragon te da el mecanismo para armarlo vos:
   elegir kprobe/tracepoint, qué argumentos capturar, cómo filtrar.
2. **`TracingPolicy`**: un DSL declarativo de selectores + hooks + filtros de argumentos +
   acciones. Nuevo en sintaxis, familiar en concepto (es un CRD con selectores, como una CNP).
3. **Árbol de procesos**: el modelo "proceso → ancestros → pod" es más de forense que de red. Es
   el único cambio de cabeza real.
4. **Enforcement** (bloquear syscalls, matar procesos): esto sí es una categoría aparte y con
   consecuencias inmediatas si te equivocás. No hace falta para observar.

Traducción: la curva es **una extensión de lo que ya sabés**, del orden de "un fin de semana para
escribir TracingPolicies útiles", no "volver a empezar". Y si el objetivo es solo atribución
("¿quién hizo qué conexión?"), ni siquiera hace falta escribir políticas: los eventos de red
vienen por defecto.

### 6.3 El riesgo que sí es nuevo

Enforcement. Cilium te puede dejar sin red (ya lo viviste); Tetragon puede matar procesos. Un
`action: Sigkill` mal filtrado en un nodo único no tiene segundo nodo al cual failover. Si algún
día se adopta: **observación primero, enforcement nunca sin ADR propio y ventana de prueba**.

---

## 7. Orden de valor (lo que sí conviene hacer antes)

1. **Watcher de drops de kernel.** `skb:kfree_skb` filtrado por pod-CIDR, con alerta a ntfy.
   Barato, sin DaemonSet nuevo, y cubre exactamente el punto ciego que ni Cilium ni Tetragon
   cubren. Encaja con el patrón `watcher-author`.
2. **Watcher de salud del gateway.** Probar las piernas (VIP sin SNI, cada hostname) y avisar en
   la transición 200 → 503. `blackbox-exporter` ya existe; falta la cobertura de las piernas.
3. **Skill `cilium-datapath-debug`** (borrador en
   `docs/research/cilium-datapath-debug-skill-proposal.md`).
4. **Tetragon**, recién después y por su valor propio de seguridad.

---

## 8. Cheat-sheet que el incidente justifica (semilla de skill)

```sh
# 1. ¿El listener está vivo? (sin SNI, no confunde upstream con listener)
curl -k -s -o /dev/null -w '%{http_code} %{time_total}\n' https://<VIP>/
# 404 en ~ms = listener OK, TLS OK; el problema es upstream

# 2. Atribución: ¿quién conecta y con qué marca?
ss -tnpe | grep <pod-ip>          # proceso, pid, cgroup y fwmark en una línea

# 3. ¿Qué implica esa marca para el ruteo?
ip route get <destino> mark <0x...>

# 4. ¿Llegó al stack? (sin root)
cat /proc/net/snmp /proc/net/netstat   # delta idle vs ventana con el fallo

# 5. ¿Dónde murió el skb? (la que faltó usar primero)
bpftrace -e 'tracepoint:skb:kfree_skb { printf("%s %d\n", args->location, args->reason); }'

# 6. ¿Qué dice el proxy?
cilium-dbg envoy admin clusters | grep -E '<cluster>.*(cx_connect_fail|rq_success)'
```

Regla que sale del incidente: **medir con conexiones nuevas, no reusadas**. Envoy mantiene
upstreams vivos; un `200` puede ser caché de una conexión anterior.

---

## 9. Triggers para revisar esta decisión

- Necesidad de **forense de procesos** (quién ejecutó qué, en qué pod) como requisito de
  auditoría o seguridad.
- Adopción de **enforcement** de runtime por política.
- Si el riesgo de cadena de suministro pasa a ser objetivo declarado del homelab.
- Si el watcher de `kfree_skb` resulta insuficiente en más de un incidente.

Mientras ninguna se cumpla, la respuesta sigue siendo: **no por debugging**.

---

## 10. Lo que este análisis no decide

No decide si Tetragon es bueno (lo es, para lo suyo). No reemplaza un ADR si algún día se adopta:
esa decisión merece su propio documento con sus gates. Y no autoriza el despliegue: el envelope
de recursos de 5.2 es una entrada de planificación, verificable con
`scripts/capacity-vm-inventory.sh` + `capacity-analyst` al momento de decidir, no una aprobación.

## Fuentes

- Tetragon: `upstream:install/kubernetes/tetragon/values.yaml` (chart oficial), referencia del Helm chart
  (`tetragon.io/docs/reference/helm-chart/`), FAQ de instalación (kernel ≥ 4.19, BTF),
  `cilium/tetragon#4394` (mapas per-CPU y memoria en nodos grandes), `cilium/tetragon#1425`
  (resources del operador).
- Mediciones: `safeguard.sh` (eBPF security controls en producción, EKS), benchmark Dedico
  (120 pods / 3 policies), gist de validación de performance (reposo y pico).
- Este repo: `docs/conventions/hardware-limits.md` (presupuesto y caps), `docs/guides/capacity-vm-plane.md`
  (snapshot generado — nunca editar a mano), `.agents/skills/capacity-analyst/SKILL.md` (procedimiento).
