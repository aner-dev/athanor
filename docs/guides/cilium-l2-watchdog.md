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
