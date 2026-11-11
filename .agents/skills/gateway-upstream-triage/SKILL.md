---
name: gateway-upstream-triage
description: >
  Trigger: gateway 503 global, Envoy upstream stall, pod con SYN_RECV
  pile-up, CT ProxyRedirect con Tx 0, cx_connect_fail o cx_none_healthy
  subiendo en ingress-cluster (503 inmediato sin upstream sano). Triage
  ordenado de un stall gateway-Envoy→pod: EDS,
  delta de contadores por curl, CT watch con sport fresco, monitor
  filtrado, ss owner, iptables counters, ip route con iif, generaciones
  bpftool. Baselines sanas pendientes de S1-green.
license: Apache-2.0
---

# Gateway Upstream Triage

Scope: un stall donde el proxy L7 de Cilium/Envoy no completa el
handshake upstream con los pods (síntoma 2026-11-02: Forgejo `0/1`,
endpoints vacíos, gateway 503 global, L4 directo sano). Cadena ordenada
de efecto, de barato a invasivo. No muta nada: todo paso es lectura.

## Hard rules

- Read-only. Ningún paso reinicia Envoy/agent, flushea CT, ni live-patchea
  CNPs. Esos son writes con dueño explícito, fuera de este skill.
- Los comandos con raíz (`bpftool`, `iptables-save -c`, `ss -tnp`,
  `cilium-dbg bpf`, `ptcpdump`) los ejecuta el humano vía
  `shell-paste-harness` (el agent shell no tiene tty y `doas` siempre
  pide clave). El agente prepara bloques de una línea, el humano pega.
- Un curl = una conexión nueva con sport efímero fresco. Ese sport es
  el correlador entre pasos 2–4. Sin sport fresco no hay delta confiable.
- El contador decide el arco antes que nada: `cx_none_healthy` ⇒ readiness/EDS,
  `cx_connect_fail` ⇒ socket Envoy→pod, `rq_timeout` ⇒ request/reply. Ver paso
  1b; es el único paso que puede cerrar un arco sin bajar al nodo.
- Nunca inferir salud desde `Gateway Programmed=True` ni desde el
  status del objeto CEC: el reflector puede dropear la CEC entera por
  un nombre xDS duplicado sin tocar el status (ver TIL
  `2026-10-17-cilium-cec-duplicate-resource-name-drop.md`).

## Cadena (en este orden)

1. **EDS: clusters de Envoy.** `cilium-dbg envoy admin clusters`
   (o `config_dump` para el listener). Mirar el `ingress-cluster` y los
   clusters del backend sospechado: `cx_connect_fail` alto con
   `rq_success=0` y `health_flags::healthy` = Envoy cree sano lo que no
   conecta. Anotar los contadores ANTES del probe.
1b. **El contador nombra el arco (tabla de decisión).** Antes de bajar al
   datapath, leer los tres contadores del cluster upstream en
   `cilium-dbg envoy admin metrics` (no existe `envoy admin stats`: los
   subcomandos son `certs`, `clusters`, `config`, `listeners`, `logging`,
   `metrics`, `serverinfo`). Medido 2026-11-11 en
   `...forgejo_forgejo-forgejo-http_3000`: `cx_none_healthy=12`,
   `cx_connect_fail=5`, `rq_timeout=0`, `cx_total=102` ⇒ no fue timeout,
   fue ausencia de upstream sano.

   | Firma | Modo | Arco / dueño | Próxima medición |
   |---|---|---|---|
   | `cx_none_healthy` sube | EDS sin ningún host sano: **no se intentó conexión** | descubrimiento/readiness (kubelet + EDS, no Envoy) | `kubectl get endpointslice -n <ns>`, readiness del pod, `cilium-dbg envoy admin clusters` (`health_flags`) |
   | `cx_connect_fail` sube uno por request | se intentó conectar y no cerró el handshake | socket Envoy→pod | pasos 3–6 de esta cadena (`ss -tnp`, CT, monitor, iptables) |
   | `rq_timeout` sube | conexión establecida, respuesta fuera de deadline | request/reply (app o datapath) | logs de la app del pod destino + delta de `rq_success` |
   | `rq_timeout = 0` con `none_healthy` subiendo | no hubo timeout **ni intento** | explícitamente **NO** el hairpin pod→VIP | nada: el hairpin queda descartado, no es un candidato débil |

   La firma del hairpin pod→VIP es un timeout **determinista de 5.0 s** con
   contadores subiendo por request: un `rq_timeout` en cero la excluye. Y un
   `503` inmediato también puede ser `none_healthy` — no siempre es un drop de
   política, así que esta lectura va antes de atribuir al datapath.

   **Alertas que ya consumen estos contadores**
   (`infrastructure/controllers/core/networking/cilium/base/observability/alerts-rules/envoy-upstream-rules.yaml`):

   | Alerta | Paso de esta cadena |
   |---|---|
   | `CiliumGatewayUpstreamNoneHealthy` | 1b fila `cx_none_healthy` → readiness/EDS (paso 1) |
   | `CiliumGatewayUpstream5xxRateHigh` | 1b fila `rq_timeout`/`rq_success` → logs del pod destino |
   | `CiliumGatewayUpstreamConnectFail` | 1b fila `cx_connect_fail` → pasos 3–6 |
   | `CiliumEnvoyScrapeDown` | ningún paso: es defecto de colección (VMServiceScrape `envoy-metrics` 9964), no datapath |

   Dashboard `gateway-envoy-upstream` (Grafana) sigue los tres contadores por
   cluster sin bajar al nodo.

2. **Delta de contadores por curl.** Un solo
   `curl -sk -o /dev/null -w '%{http_code} %{time_total}\n' https://<host>/`
   y releer los contadores. Si `cx_connect_fail` sube exactamente con el
   probe, el stall es upstream Envoy→pod, no downstream cliente→Envoy.
   Si no se mueve nada, el tráfico ni llega a Envoy (mirar CNP/LB).
3. **CT watch con sport fresco.** `ss -tnp` local del curl da el sport
   (o `curl --local-port` no existe: usar el sport efímero que elija el
   kernel y leerlo con `ss`). Luego
   `cilium-dbg bpf ct list global | grep <sport>` en loop corto.
   Sano L4: `TxClosing` (ida y vuelta OK). Trabado L7: entrada
   `ProxyRedirect` con `TxFlagsSeen=0x00`, `RxClosing`, `Packets=0`
   (ver TIL `2026-11-02-proxyredirect-ct-tproxy-flows.md`).
4. **`cilium-dbg monitor` filtrado.** Siempre con `--type` primero
   (`--type drop`, `--type trace`, …) y acotado
   (`... 2>&1 | head -N` o `timeout Ns ...`).
   WARNING: `head -N` trunca el stream, no filtra — lo que queda fuera
   del head nunca se vio. Filtrar en origen, acotar en destino, y decir
   en voz alta qué filtro se usó antes de concluir "no hay drops".
5. **`ss -tnp` owner check.** En el pod destino (`SYN_RECV` pile-up?) y
   en el nodo: ¿quién tiene el socket? El 2026-11-02 todo el pile-up
   venía de `10.42.61.59` (IP host de Cilium = origen de kubelet Y de
   Envoy). Sin owner check, kubelet-probes y Envoy-upstream son
   indistinguibles en la CT (ver TIL
   `2026-11-02-kubelet-shares-cilium-host-src-ip.md`).
6. **`iptables-save -c` counters.** Volcar antes y después de un probe
   y difear: la regla/cadena que cuenta el probe dice por dónde pasó
   (TPROXY redirect, NOTRACK, etc.). Cero movimiento en todas las
   cadenas = el paquete murió antes de netfilter (socket-LB/BPF).
7. **`ip route get ... iif <iface>`.** Siempre con `iif` del ingress
   real (normalmente la física, `eth0`). Un `from <ip>` pelado sin `iif`
   miente en presencia de policy routing / marcas TPROXY
   (ver TIL `2026-11-02-ip-route-get-from-without-iif-lies.md`).
8. **Generaciones `bpftool net` / `bpftool map`.**
   `bpftool net show`, `bpftool map show`: programas detached o
   generaciones viejas son INERTES hasta probar que la datapath los
   consulta (ver TIL `2026-11-02-detached-bpf-generations-inert.md`).
   Nombres truncados a 15 chars en `bpftool` (ver TIL
   `2026-11-02-bpftool-15-char-truncation.md`): correlacionar por ID,
   no por nombre.

## Healthy baselines

> S1-green parcial 2026-11-06 (incident track declara L7 fixeado;
> verificado desde agent shell). Dos señales con número propio, dos
> pendientes explícitas — no inventar las que faltan.

- [x] gateway→forgejo `200` en 5.4ms (`curl -sk
  https://forgejo.athanor.local/`, 2026-11-06, sin stall de 5s).
- [x] gateway→grafana `302` en 5.2ms (`curl -sk
  https://grafana.athanor.local/` → redirect a `/login`, respuesta
  sana sin autenticar; el `200` lo sirve `/login` al browser).
- [ ] runner toma un job en <2min — PARCIAL: runs del 2026-11-06
  picked-up y ejecutados (17:27→17:57, 30min wall = el runner toma
  trabajo). Falta precisión del pickup (<2min) y hay nota de
  "CI runner-auth block" en un título de run: confirmar con humano.
- [ ] cero CT `ProxyRedirect` trabadas (`TxFlagsSeen=0x00` +
  `Packets=0`) — PENDIENTE batch en nodo (`cilium-dbg bpf ct list
  global | grep ProxyRedirect`, humano, 1 curl en vuelo).

## References

- `docs/til/2026-11-02-cilium-l7-proxy-outage.md` — el incidente que
  originó esta cadena (evidencia por efecto, root cause, fix inmediato).
- `docs/til/2026-11-02-*.md` (batch datapath) — un TIL por eslabón.
- `.agents/skills/shell-paste-harness/SKILL.md` — formato de handoff
  para los comandos con raíz (una línea, acotados, verificables).
