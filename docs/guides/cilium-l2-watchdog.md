# Cilium L2 watchdog (`arp-watchdog`) — SSOT

Por qué existe, qué mide, qué no mide, y cómo leerlo. Si este documento y el
script discrepan, manda el script y este documento se actualiza.

## 1. Necesidad funcional (por qué un pod hace esto)

El 2026-10-29 el nodo rebooteó y las VIPs L2 anunciadas (`.240`–`.243`)
quedaron oscuras ~40 minutos **con todo el plano de control en verde**:
leases presentes y renovando, frontends programados en BPF
(`cilium-dbg service list`), `curl` local a las VIPs OK, `cilium-dbg status`
OK, cero errores en logs. Único síntoma: los ARP de hosts LAN remotos no
recibían respuesta. Detalle y root cause (race de boot vs `leaseDuration`
de 15s) en `docs/til/2026-10-29-cilium-l2-announcer-silent-after-reboot.md`.

Lección: ningún indicador interno (leases, BPF, status, logs) prueba que el
datapath L2 sirva. Solo una sonda sintética que haga el camino real — SYN
TCP contra la VIP, desde dentro del clúster — lo prueba. Eso es este
watchdog: el testigo sintético del datapath L2, con push a ntfy cuando el
datapath está dark.

No lo cubre nada más hoy: las VMRules miran agentes, scrapes y Envoy, no
"¿la VIP atiende TCP?". Ver §7 para el mapa completo de solapamientos.

## 2. Contrato (qué significa cada salida)

Report-only, fail-loud, nunca verde silencioso:

- `exit 0` = todas las VIPs descubiertas aceptaron TCP en un puerto
  conocido. Nada más que eso.
- `exit 0` **en ventana de arranque** = el barrido no corrió: el nodo está
  dentro de `BOOT_GRACE` (900s) y la corrida imprime una línea `GRACE:` con
  los segundos restantes. Es un verde explícito, nunca silencioso (§3 bis).
- `exit 1` = una o más VIPs dark (alerta pusheada o intentada), incluyendo
  VIP sin puertos conocidos (discovery gap — fail-loud, nunca se asume sana).
- `exit 2` = no se pudo medir: faltan herramientas, cero VIPs descubiertas y
  ninguna manual, API inalcanzable, o el push ntfy falló.

Desde 2026-11-25 el veredicto es **L4-only**: un handshake TCP completo es
green. Todo check de payload HTTP es diagnóstico (`l7_note`) que se imprime
como contexto y **nunca cambia el veredicto**. Motivo: los frentes TS2021
responden a un GET pelado con HTTP 400, 426 o silencio — que es lo sano para
un protocolo que exige `Upgrade: tailscale-control-protocol` byte por byte.
El gate HTTP anterior marcaba DARK a `.245` sano; esa clase de falso positivo
ya no puede ocurrir.

## 3. Diseño de implementación

- **CronJob `*/5** en `kube-system`
  (`infrastructure/controllers/core/networking/cilium/base/arp-watchdog-cronjob.yaml`):
  imagen `netshoot` pineada por digest, `hostNetwork: true` (el ARP debe
  salir por `eth0`), `readOnlyRootFilesystem` + `emptyDir` en `/tmp` para el
  cooldown, `dnsPolicy: ClusterFirstWithHostNet`.
- **Script junto a su CronJob** vía `configMapGenerator`
  (`disableNameSuffixHash`): el script viaja con quien lo ejecuta.
  Excepción conocida: `scripts/arp-watchdog.sh` es una copia standalone
  vieja (pre-L4-only) recuperada como huérfana — **diverge del base y no se
  usa**; follow-up pendiente: decidir si converge o se elimina.
- **Discovery, nunca lista hardcodeada**: Services con
  `athanor.io/l2-announced=true` UNION `status.addresses` de Gateways (y
  `spec.listeners[].port` como puertos). Las LB IPs del pool `.240–.254`
  son asignadas; solo `.242`/`.243` están pineadas por anotación. Una lista
  estática se pudre en falsos positivos.
- **ARP es solo contexto**: en single-node el self-probe ARP nunca re-entra
  por `eth0`, así que el responder BPF no escucha al lease-holder.
  Probado 2026-10-30: la laptop escucha 5/5 ANSWER, el nodo 0/5, con L4/L7
  verdes. `arping` corre, su salida va a stderr como `context only`, y jamás
  decide nada.
- **RBAC mínimo y de solo lectura**: `list services`, `list gateways`
  (`arp-watchdog-cronjob.yaml`). Cualquier extensión que pida más verbos
  (p. ej. leer leases) debe justificarse contra §6.
- **Cooldowm anti-spam**: 300s por VIP en `emptyDir` (runtime, nunca
  commiteado). Re-push solo vencido el cooldown.
- **Path de alerta honesto**: el push pod → ClusterIP `ntfy.ntfy.svc`
  sobrevive a un outage L2, pero la entrega al teléfono viaja por los
  Gateways: en outage total la notificación humana espera a la recuperación
  y la señal durable meanwhile es el historial rojo de Jobs.

## 3 bis. Gracia de arranque (por qué el watchdog calla los primeros 15 min)

El nodo rebootea todos los días por `safeoff` (~08:30 local) y tarda ~6
minutos en volver; el CronJob corre cada 5. Antes de esta gracia **cada
reboot garantizaba 1-3 jobs rojos** y ~20 horas de pods `Error` en
`kubectl get pods -n kube-system` para un set de VIPs que estaba dark solo
porque todavía no escuchaba nada. Medido el 2026-11-27:

```
DARK: 192.168.100.247 — no TCP service port answered
RESULT: 4/8 VIP(s) dark or unverifiable
```

y 30 segundos después la misma CronJob reportaba `Complete 1/1`.

**El probe de boot age**: `/proc/uptime` (primer campo: segundos desde
boot). Es el único camino sin RBAC nuevo: `get nodes` (condición Ready,
`lastTransitionTime`) y `list pods` (start time de coredns/cilium-agent)
están denegados al serviceAccount `arp-watchdog`, que solo tiene `list
services` y `list gateways`. Además `/proc/uptime` **no está namespaced**,
así que el pod (hostNetwork) lee el uptime real del nodo. Tradeoff: es un
detalle de `/proc` de Linux, no una señal declarada de Kubernetes, y mide
la edad del **kernel**, no la madurez del clúster. Ventaja frente a la
condición Ready: un flap de Ready sin reboot se ve joven, `/proc/uptime` no
puede mentir así.

- `BOOT_GRACE` (env del CronJob, default 900s): dentro de la ventana el
  barrido se **salta antes del discovery** — durante el boot la API tampoco
  contesta y un discovery fallido es otro `exit 2`. La corrida imprime
  `GRACE: node is 300s into boot (grace 900s); sweep skipped, 600s of grace
  remaining` y `RESULT: boot grace — no verdict, no VIP probed`.
- 900s es la **misma calibración** que la VMRule del plano de datapath
  (`time() - max(node_boot_time_seconds) < 900`), o sea 2.5x el camino
  sano de 6 minutos: las dos supresiones post-boot no pueden derivar.
  `BOOT_GRACE=0` la apaga.
- **Si el probe falla, no hay gracia**: `WARN: cannot read node boot age
  from /proc/uptime` y el veredicto sale normal. Fail-loud: un guard que no
  puede medir lo dice, nunca saltea el barrido en silencio.
- `failedJobsHistoryLimit: 1` (era 3): a un run cada 5 minutos, 3 fallos
  retenidos eran ~20h de pods `Error` por un solo incidente. Uno alcanza
  para debuggear el último.
- Prueba offline: `bash tests/scripts/test-arp-watchdog-boot-grace.sh`
  (stubs en PATH, sin clúster).

## 4. Mapa de VIPs (dueños a la fecha)

| VIP | Dueño | Puertos probados |
|---|---|---|
| `.240` | gateway externo (cilium) | 80, 443 |
| `.241` | gateway interno (cilium) | 80, 443, 2222, 9444 |
| `.242` | blocky (DNS) | 53 (+4000) |
| `.243` | forgejo SSH (TCPRoute, eBPF puro) | 2222 |
| `.244` | headscale plaintext (`service-plaintext`) | 80 |
| `.245` | headscale HAProxy `mode tcp` (ADR-137/138) | 443 |

Pool L2: `infrastructure/controllers/core/networking/cilium/production/ipam/ip-pool-lan.yaml`
(`.240–.254`).

## 5. Cómo leer una corrida

- `OK: <vip> datapath live` / `OK: <vip>:<puerto> accepts TCP` = veredicto.
  `INFO: ... L7 diagnostic ... (not a verdict)` = contexto, ignorable.
- `GRACE: node is <n>s into boot (grace 900s); sweep skipped, <m>s of grace
  remaining` = el nodo está arrancando: **no se probó nada** y por eso el
  job queda `Complete`. Se lee como "todavía no hay veredicto", no como
  "todas las VIPs están verdes". No es un fallo, y no requiere acción.
- `DARK: <vip> — <motivo>` + `ALERT: ...` = veredicto rojo real.
- `DEBUG: ... TCP open but no HTTP response` ya no existe como línea de
  veredicto (era el gate viejo); si la ves, estás leyendo un Job anterior
  al fix L4-only.
- `RESULT: 3/6 VIP(s) dark or unverifiable` cuenta también VIPs sin puertos
  (fail-loud a propósito).
- Un run aislado en rojo tras un reboot/agente-restart, seguido de verde
  (caso real 2026-11-25: runs `29926810/15/20` rojos, `29926930` 6/6 green),
  es flap transitorio desde vantage pod, no L2 caído. Tres rojos seguidos
  = lane de LB/backend, no de announcement.

## 6. Límites conocidos (no son bugs, son bordes documentados)

- **Sin deadman**: nada afirma que el CronJob corrió; "no corre" y "todo
  verde" hoy son indistinguibles. Propuesta (no implementada): VMRule
  `CiliumL2WatchdogStale` sobre
  `kube_cronjob_status_last_successful_time{cronjob="arp-watchdog"}`
  espejando `fqdn-egress-rules.yaml`.
- **Punto ciego aceptado dentro de la ventana**: los primeros 900s post-boot
  el watchdog no da veredicto, así que un outage L2 que empiece en esos
  minutos lo reporta el plano de agentes (VMRule del datapath), no este
  sintético. Es el precio de no fabricar rojos en cada reboot; la alternativa
  (reportar) fabricó 1-3 rojos por día hasta 2026-11-27.
- **Copia `scripts/` divergente**: ver §3, follow-up abierto.
- **Costo L7 acotado**: el diagnóstico suma hasta TIMEOUT (5s) por puerto
  que acepta TCP sin hablar HTTP (SSH, DNS). Veredicto-neutral.
- **Vantage pod**: la sonda corre en un pod con la red del nodo; un flap
  pod→VIP (hairpin) se ve igual que un backend caído. Atribución en §5.

## 7. Qué NO es (relación con las otras señales)

- **No es el bypass HAProxy**: HAProxy (`.245`, L4) resuelve que el
  handshake TS2021 llegue a headscale *dado que la VIP responde*. El
  watchdog responde la pregunta anterior: *¿la VIP responde?*. Capas
  distintas, sin solapamiento.
- **No es el canary FQDN** (`fqdn-egress-canary`): ese mide egress DNS→HTTPS
  a `quay.io` (falla roja conocida del blackhole FQDN); este mide L2 local.
  Un rojo del canary con watchdog verde = problema FQDN, no L2.
- **No duplica VMRules**: `cilium-rules.yaml` (agente/operador/hubble),
  `envoy-upstream-rules.yaml` (upstreams por cluster), blackbox probes
  (operator, hubble-relay) y `KubeDnsDown` ya cubren salud de componentes.
  Ninguna prueba "la VIP atiende TCP". Extensiones analizadas y
  descartadas (CoreDNS funcional, estado del agente, leases, listeners,
  hubble-relay): todas duplican señal existente o fusionan causas en un
  solo exit code — el caso monstruo que este diseño evita.

## 8. FAQ del pod watchdog

- *¿Por qué un pod y no una métrica?* Porque no existe serie que diga
  "SYN a la VIP completó". Cuando exista, este CronJob se jubila.
- *¿Por qué `hostNetwork`?* El ARP debe salir por `eth0` al segmento LAN;
  desde pod-netns el broadcast no representa al caller LAN.
- *¿Por qué cada 5 min y no más seguido?* Un flap de segundos no es
  accionable y cada run con L7 cuesta hasta TIMEOUT por puerto; 5 min es
  la granularidad del resto del plano (`fqdn-egress-canary` igual).
- *¿Por qué no alerta los primeros 15 minutos?* Porque el nodo tarda ~6 min
  en volver y el Job corre cada 5: sin gracia, cada reboot fabricaba 1-3
  jobs rojos (§3 bis). El probe es `/proc/uptime`, sin RBAC nuevo.
- *¿Por qué el tópico `athanor-flux` y no `athanor-system`?* Herencia del
  incidente original (todo lo de Flux iba ahí). Las VMRules de networking
  van a `athanor-system`; unificar es follow-up, no este documento.
- *¿Puedo probar a mano?* Sí:
  `kubectl -n kube-system create job --from=cronjob/arp-watchdog
  arp-watchdog-manual-<fecha>` y leer el log. No edita nada.

## Referencias

- Script: `infrastructure/controllers/core/networking/cilium/base/arp-watchdog.sh`
- CronJob: `infrastructure/controllers/core/networking/cilium/base/arp-watchdog-cronjob.yaml`
- Incidente origen: `docs/til/2026-10-29-cilium-l2-announcer-silent-after-reboot.md`
- Veredicto L4-only: lane `fix/fqdn-blackhole-probe` (T3a, 2026-11-25)
- Vecinos: `infrastructure/controllers/core/networking/cilium/base/observability/{alerts-rules,probes,scrapes}/`,
  `infrastructure/controllers/extended/observability/victoriametrics/base/observability/canary/`
- Gracia de arranque: `odd/tasks/arp-watchdog-boot-grace.md`,
  `docs/til/2026-11-27-arp-watchdog-boot-window.md`,
  `tests/scripts/test-arp-watchdog-boot-grace.sh`
