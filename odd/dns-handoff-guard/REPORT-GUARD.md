# T3 — K3D descartable: ladder de medición, guard G1 y reversión (evidencia cruda)

- **Rama**: `fix/dns-handoff-guard` · **Cluster**: `fix-dns-handoff-guard` (nombre = slug de la rama)
- **Lane**: `disposable-full` según `.agents/skills/k3d-local-dev/SKILL.md` (Cilium instalado, Flux bootstrap
  **salteado a propósito**: el repro es sintético y el teardown es agent-owned §6).
- **Cubre**: **S1** — la opción (b) del humano sólo aterriza si el guard se prueba en K3D. S2 (sin workaround)
  y S3 (diseño/ejecución) no son de T3; S4(ii) (vehículo de delivery a prod) es T4 y este documento **no** lo decide.
- **Superficie tocada**: sólo `odd/dns-handoff-guard/`. Task doc sin tocar, clúster vivo sin tocar, sin commit.
- **Kubeconfig dedicado**: `/tmp/dns-handoff-guard-k3d/.k3d-fix-dns-handoff-guard.kubeconfig` (scratch fuera
  del worktree, nunca el contexto por defecto). Cada script aborta si `KUBECONFIG` no contiene el slug.
- **Runtime**: podman **rootful** `unix:///run/podman-rootful/podman.sock` (socket ya levantado por el humano;
  no se ejecutó sudo propio). `CONTAINER_HOST` es la variable que lee el CLI de podman (no `DOCKER_HOST`).

## 1. Paridad verificada antes de instalar

| pin | valor | fuente |
| --- | --- | --- |
| Cilium | `1.20.4` | `infrastructure/controllers/core/networking/cilium/base/repository-oci.yaml` (`spec.ref.tag`) |
| Cilium en el lane | `1.20.4` | `cilium install --version 1.20.4`; `cilium status` → `Helm chart version: 1.20.4` |
| k3s | `v1.34.5+k3s1` | imagen `rancher/k3s:v1.34.5-k3s1` (pin del skill) |
| k3d / cilium-cli | `5.9.0` / `0.19.7` | shims de `mise` |
| kernel del nodo | `7.1.9` | `kubectl get node -o wide` |

## 2. Qué se aplicó (`manifests/`)

| archivo | contenido |
| --- | --- |
| `00-namespace.yaml` | ns `dns-handoff-guard` |
| `10-probe-endpoint-dns.yaml` | probe `curlimages/curl:8.11.0`, `dnsPolicy: None` + `dnsConfig.nameservers: [<IP del pod de CoreDNS>]` |
| `20-cnp-with-dns-rules.yaml` | **A**: `toFQDNs` `:443` + `:53` hacia kube-dns **con `rules.dns: matchPattern "*"`** |
| `30-cnp-without-dns-rules.yaml` | **B (control)**: idéntico **sin** bloque `rules` |

El probe resuelve por el **endpoint IP** de CoreDNS, nunca por el ClusterIP de kube-dns: en un nodo k3d
pod→ClusterIP no se traduce antes del chequeo L3 (k3d-local-dev, Hard Rules 2026-11-13), así que un veredicto
medido contra ClusterIP sería un artefacto. **No se usó ClusterIP en ninguna fila.**

Ejecutores: `scenario.sh <with|without|none> [--restart-agent]` (monta/limpia escenario),
`measure-row.sh <label>` (fila), `ladder.sh <label>` (instrumentos), `guard.sh <apply|revert|apply-g0|revert-g0|status>`.

## 3. Ladder de medición — el sitio del drop NO estaba medido

Todo se midió **dentro del nodo k3d** (uid 0 en el contenedor del nodo, kernel del host). Un knob por ciclo,
cada uno con su reversión medida.

| # | instrumento | dónde mira | resultado medido | veredicto |
| --- | --- | --- | --- | --- |
| I1 | reglas `LOG` en `mangle PREROUTING` pos.1 (marca proxy vs sin marca), appendeada al final de la cadena, y en `mangle INPUT` (query dport 53 / reply sport 53) — **el contador de la regla es la medición** | netfilter del netns del nodo | baseline: `PRE1_MARKED +4`, `PRE1_UNMARKED 0`, `PREEND 0`, `INQ 0`, `INREPLY 0` | el paquete **sí** llega a PREROUTING **con** la marca de proxy, y **no** vuelve de la cadena ni llega a INPUT |
| I2 | tracepoint `skb:kfree_skb` en instancia tracefs aislada (`instances/dhg`), ventana entre marcadores | kernel del host (global) | `location=ip_rcv_finish_core+0x24d reason: IP_LOCAL_SOURCE`, con **`getent-<pid>` como task** en la ventana del query | el skb se libera en la **validación de source** del route-input, después del redirect |
| I3 | contador de la regla TPROXY en `CILIUM_PRE_mangle` | netfilter del netns del nodo | baseline `udp +4`; G1 `udp +2` | la regla de redirect **matcheó**: el TPROXY ocurrió |
| I4 | `/proc/net/stat/rt_cache` (columna `in_martian_src`, netns del nodo) | contador del FIB | baseline `358 → 359` con 3 drops; otra corrida `415 → 836`; otra `756 → 347` | **instrumento inutilizable** en este kernel: no correlaciona y puede bajar. El "plano" del pilot no era evidencia |
| I5 | fila de `/proc/net/udp` del socket del proxy (`0100007F:<port>`, el nodo no tiene `ss`) | socket del agente | fila presente, `rx_queue=0` en todas las muestras | el socket existe y está bindeado, pero la cola instantánea no sirve como instrumento de drop (el proxy drena al instante) |

**Instrumentos descartados por medición, no por opinión:**

- `ip route get <ip> iif <dev> …` devuelve `RTNETLINK answers: Invalid argument` **también sin marca** (falla
  propia del request de input, no del flujo) → **no** es un instrumento válido (es la trampa del TIL
  2026-11-06: "un `ip route get` no sirve como medición del FIB de un paquete de entrada").
- `iptables -j CLASSIFY` como regla contadora sin efecto: el kernel la rechaza (`RULE_APPEND failed (Invalid argument)`).
- El mensaje de kernel de `-j LOG` no se imprime en el netns del nodo (`net.netfilter.nf_log_all_netns` ya no
  existe en 7.1): el contador de la regla LOG es el instrumento; el mensaje sería un bonus.
- `cilium-dbg monitor --type drop|trace`: cero eventos para el flujo (el pilot ya lo había medido) — el drop
  no es un veredicto de datapath de Cilium.

## 4. Dónde muere el paquete (cadena medida)

Estado del nodo medido con el escenario A aplicado (`raw/82-ladder-baseline-final.log`):

```
ip rule:  9: from all fwmark 0x200/0xf00 lookup 2004
table 2004: local default dev lo proto kernel scope host
mangle CILIUM_PRE_mangle:
  -A … -p udp -m mark --mark 0x21a80200 -j TPROXY --on-port 43041 --on-ip 127.0.0.1 --tproxy-mark 0x200/0xffffffff
```

Cadena, toda medida pieza por pieza:

1. El programa eBPF de egress del endpoint marca el query con la magia de proxy: `0x21a80200` (`& 0xf00 = 0x200`).
2. El paquete **llega a `mangle PREROUTING`** con esa marca (I1: `PRE1_MARKED +4`; ninguna otra marca).
3. `CILIUM_PRE_mangle` **matchea** la regla TPROXY (I3: `+4`). TPROXY busca el socket `127.0.0.1:43041`,
   setea `mark = 0x200` (`--tproxy-mark 0x200/0xffffffff`), dropea el `dst` y devuelve `NF_ACCEPT`: la cadena
   **termina** (por eso `PREEND` queda en 0 aunque el paquete no murió ahí).
4. Viene el route-input del paquete ya sin `dst`: la marca `0x200` matchea `ip rule 9` → tabla 2004
   `local default dev lo` → el destino resuelve `RTN_LOCAL`.
5. En esa rama, `fib_validate_source` re-resuelve el **source** (`10.0.0.2`) **con la misma marca**;
   `net.ipv4.conf.all.src_valid_mark = 1` ⇒ la marca se consulta ⇒ el source también resuelve `local`
   ⇒ `-EINVAL` ⇒ **martian** ⇒ `kfree_skb(reason = IP_LOCAL_SOURCE)` en `ip_rcv_finish_core`.
6. El cliente nunca recibe respuesta: es el timeout de ~4.76 s y `received=0` del baseline.

Con G1 aplicado el mismo paquete **sí** completa el camino: `INQ +2` (mangle INPUT, query) e `INREPLY +2`
(reply), además de `PREEND +2` (`raw/84-ladder-g1-final.log`). Es decir: el drop está **entre el TPROXY y el
input**, en la validación de source, y no en el hook de mangle.

### H1 vs H2

| hipótesis | predicción | medición | veredicto |
| --- | --- | --- | --- |
| **H1** fib/martian por la marca `0x200` | drop en la validación de source del route-input, `src_valid_mark` como interruptor, ningún hook de mangle después del TPROXY | `IP_LOCAL_SOURCE` en `ip_rcv_finish_core` (I2) + `sVM=0` arregla / `sVM=1` rompe (filas 8/9) + G1 (que sólo toca el lookup de validación) arregla | **confirmada por medición** (no por inferencia) |
| **H2** socket-lookup del TPROXY | el redirect matchea pero el socket no se asigna ⇒ el proxy no ve nada aun con la validación sana | con G1 aplicado **y `sVM=1` intacto** el proxy recibe (`received +6/+2`), llena el caché y el `curl` da 200 | **refutada por efecto**: el socket-lookup estaba sano |
| (contraprueba al pilot) `in_martian_src` plano | el contador sube 1:1 con los drops | no correlaciona y puede bajar (I4) | el "plano" del pilot era **el instrumento**, no el mecanismo |

## 5. Guard candidate G1 (diseñada desde lo medido)

```bash
# en el nodo (netns del host del nodo k3d) — NO usar en prod sin el vehículo de T4
ip rule add prio 8 iif lo fwmark 0x200/0xf00 lookup main
```

Por qué **esta** y no la guarda del TIL del Gateway:

- La guarda `-m mark 0x0f00/0x0f00 -j RETURN` dentro de `CILIUM_PRE_mangle` no puede ver este paquete: la
  cadena la termina el TPROXY y el drop ocurre **después**, en el route-input. Medido: fila 4, idéntica al
  baseline (Δ`received` = 0). Se conserva como **G0 rechazada** en `guard.sh apply-g0`.
- Lo que hay que separar son **dos lookups del kernel que hoy caen en la misma regla**: el lookup de
  **destino** (lo hace el route-input con `iif = <lxc>`; necesita tabla 2004 `local` para entregar al socket
  del proxy) y el lookup de **validación de source** (`fib_validate_source` lo hace con
  `flowi4_iif = LOOPBACK_IFINDEX`; necesita resolver el source como unicast, y hoy resuelve `local`).
- Una regla `ip rule` de mayor prioridad que matchea **`iif lo`** toca sólo el segundo lookup: la validación
  va a `main` (donde `10.0.0.2` resuelve `dev cilium_host`, unicast) y el destino sigue en 2004 (entrega
  local al proxy). El mark de Cilium y `src_valid_mark` quedan **sin tocar** (`sVM=1` en todas las filas de G1).

## 6. Tabla baseline → G1 → reversión

`received`/`forwarded` = Δ del escenario sobre `cilium_policy_l7_total{proxy_type="fqdn"}`.
Caché = `cilium-dbg fqdn cache list`. Todas las filas con el probe por **endpoint IP** (nunca ClusterIP).

| # | escenario | knob | `received`/`forwarded` (Δ) | caché FQDN | `getent hosts example.com` | `curl -4 https://example.com` | veredicto |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | A `rules.dns` | — (baseline) | 16→16 (**0**) | vacío | **falla (exit 2)** | `000` @4.766 s | **roto** (baseline heredada reproducida) |
| 2 | A `rules.dns` | **G1** (`iif lo` rule) | 16→22 (**+6**) | **`example.com.` → 104.20.23.154, 172.66.147.243** | **104.20.23.154** (exit 0) | **200** @0.028 s | **arreglado** |
| 3 | A `rules.dns` | G1 revertida | 26→26 (**0**) | vacío | falla (exit 2) | `000` @4.766 s | **roto otra vez** (causal, no orden) |
| 4 | A `rules.dns` | **G0** (guarda Gateway `0x0f00`) | 26→26 (**0**) | vacío | falla (exit 2) | `000` @4.765 s | **roto** — la guarda del TIL no aplica acá |
| 5 | B sin `rules.dns`, **sin** reiniciar agente | — | 26→26 (0) | vacío | resuelve | **200** | **descartada**: residuo de `ipcache` (`fqdn:*` sigue mapeada), no es una fila válida |
| 6 | B sin `rules.dns`, agente reiniciado | — | 0→0 (0) | vacío | resuelve (exit 0) | `000` @8.002 s (**denegado**) | **control**: sin `rules.dns` sigue denegado (firma de prod) |
| 7 | A `rules.dns`, agente reiniciado | — | 0→0 (**0**) | vacío | falla (exit 2) | `000` @4.765 s | roto tras reinicio (sin residuo) |
| 8 | A `rules.dns`, agente reiniciado | **G1** | 0→6 (**+6**) | **`example.com.` → IPs reales** | resuelve (exit 0) | **200** @0.027 s | **arreglado sobre agente limpio** |
| 9 | A `rules.dns` | `net.ipv4.conf.all.src_valid_mark=0` (referencia) | 6→12 (**+6**) | **lleno** | resuelve | **200** | arregla (el gatillo H1, sin guard) |
| 10 | A `rules.dns` | `sVM` restaurado a `1` | 12→12 (**0**) | vacío | falla (exit 2) | `000` @4.766 s | roto (el sysctl era el interruptor) |

Controles cubiertos: (i) sin `rules.dns` sigue denegado (fila 6, con agente reiniciado); (ii) nada se concluyó
por ClusterIP; (iii) reinicio del agente entre filas para el residuo de `ipcache` (fila 5 descartada, filas 6-8
válidas); (iv) cada knob tiene su reversión medida (filas 3 y 10).

## 7. Límites del lane (lo que esto NO prueba)

- **El vehículo de delivery a prod no está decidido acá.** `ip rule add iif lo …` es un knob del nodo, no un
  manifiesto; T4 debe elegir el vehículo (precedente `scripts/cilium-proxy-return-rule.sh` + `/etc/local.d/*.start`)
  y su reversión. Sin vehículo no hay merge aunque G1 funcione.
- **El valor de `src_valid_mark` y las reglas de prod no se tocaron** (prohibido). Que el nodo k3d venga con
  `sVM=1` es un hecho de este lane; que prod lo tenga es del pilot (L4) y no se re-midió.
- **El mark concreto del flujo en prod** puede diferir (`0x21a80200` acá depende de la identidad del endpoint);
  por eso G1 matchea `0x200/0xf00` (la magia de proxy), no el mark completo.
- La instancia tracefs `kfree_skb` es **global al kernel del host**: la atribución se hace por task
  (`getent-<pid>`) + correlación con contadores, nunca por "apareció un drop en la ventana".
- Riesgo de G1 fuera de este flujo: una regla `iif lo fwmark 0x200/0xf00 lookup main` afecta **todo** lookup de
  validación de source de paquetes marcados como proxy (Gateway/envoy incluidos). En este lane sólo se midió el
  camino DNS; el blast radius del camino Gateway queda para T4 (y su medición, si se quiere, es una fila nueva).
- `cilium connectivity test` / `preflight validate-cnp` no se corrieron (repro sintético, no validación de slice).

## 8. Índice de evidencia cruda (`raw/`)

| archivo | qué contiene |
| --- | --- |
| `00-guard-status-baseline.log`, `80-guard-status-final-broken.log` | estado del nodo sin guard (`ip rule`, `sVM`, `CILIUM_PRE_mangle`) |
| `01-row-baseline-rules-dns.log`, `81-row-baseline-final.log` | **fila 1** (roto: `received` Δ0, caché vacío, `getent` exit 2, `curl` 000) |
| `02-ladder-baseline-rules-dns.log`, `82-ladder-baseline-final.log` | **ladder baseline**: I1 (PRE1_MARKED +4 / PREEND 0 / INQ 0), I3 (TPROXY +4), I2 (`IP_LOCAL_SOURCE` con task `getent`), I4 (`in_martian_src` inutilizable) |
| `10-g1-apply.log`, `11-row-g1-iif-lo-rule.log`, `12-ladder-g1-iif-lo-rule.log` | **filas 2 + ladder con G1** (`INQ +2`, `INREPLY +2`, caché lleno) |
| `20-g1-revert.log`, `21-row-g1-reverted.log` | **fila 3**: vuelve a roto |
| `30-g0-apply.log`, `31-row-g0-mangle-guard.log`, `32-g0-revert.log` | **fila 4**: la guarda del TIL no aplica (medida) |
| `40-scenario-without-rules-dns.log`, `41-row-without-rules-dns.log` | **fila 5** (descartada por residuo de ipcache) |
| `43-scenario-without-rules-dns-restart.log`, `44-row-without-rules-dns-agent-restarted.log`, `42-ladder-without-rules-dns.log` | **fila 6**: control, sin `rules.dns` sigue denegado; en el ladder los contadores de mangle quedan en 0 (el flujo sin proxy se switchea pod→pod sin pasar por el stack del host) |
| `50-scenario-with-rules-dns-restart.log`, `51-row-with-rules-dns-agent-restarted.log` | **fila 7**: roto sobre agente limpio |
| `60-g1-reapply.log`, `61-row-g1-after-agent-restart.log`, `83-g1-final-apply.log`, `84-ladder-g1-final.log` | **fila 8**: G1 sobre agente limpio (Δ+6, caché lleno, 200) |
| `70-svm0-apply.log`, `71-row-svm0-reference.log`, `72-svm1-revert.log`, `73-row-svm1-restored.log` | **filas 9/10**: el gatillo `src_valid_mark` (causalidad) |
| `62-g1-revert-again.log`, `85-g1-final-revert.log` | reversiones |

## 9. Teardown

Cluster `fix-dns-handoff-guard` creado por esta sesión; teardown agent-owned §6 con las tres precondiciones
medidas en `raw/90-teardown.log`: (a) slug == rama (`fix/dns-handoff-guard`), (b) este reporte escrito **antes**
del delete, (c) `k3d cluster list` sin otro dueño de ese cluster. Resultado observado:

```
$ k3d cluster delete fix-dns-handoff-guard
INFO Successfully deleted cluster fix-dns-handoff-guard!
$ k3d cluster list
NAME                     SERVERS   AGENTS   LOADBALANCER
feat-supersonic-config   0/1       0/0      false      # pre-existente, no es de esta sesión
```

El contenedor del nodo desapareció con el cluster, así que las reglas LOG/kfree_skb y la regla `ip rule` de
G1 no dejan rastro en el host. Scratch fuera del worktree que queda para que el parent limpie (el sandbox del
worker bloquea `rm`): `/tmp/dns-handoff-guard-k3d/` (kubeconfig del lane) y `/tmp/dhg-ss-*.txt`.
