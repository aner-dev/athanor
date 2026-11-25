# ODD — `fix/dns-handoff-guard`: guarda mangle estrecha para el hand-off DNS (familia mark `0x200`)

Decisión del humano (2026-11-25): opción **(b)** — fix quirúrgico de largo plazo, sin workaround (a). Si el guard no se prueba en K3D, no aterriza nada: el lane puede cerrar en parked con evidencia.

## Specs

S1: "creo que prefiero B. Spineamos up un K3D cluster para testear y listo, ya que es la mas correcta a largo plazo."
S2: "Siempre es la mejor opción. Y no veo una necesidad de hacer un workaround rápido o parche como es opción A."
S3: "Si estás de acuerdo, diseña todo el ODD y si también eso está listo, empezó a ejecutarlo."
S4 (acuerdo parent, con condiciones): sí — (i) el sitio exacto del drop está NO medido (`in_martian_src` plano en el repro), así que T2 diseña primero la ladder de medición y recién después el guard; (ii) T4 debe definir el vehículo de delivery en prod (precedente: `scripts/cilium-proxy-return-rule.sh` + `/etc/local.d/*.start`), sin vehículo no hay merge aunque el guard funcione en K3D.

## Tasks

- T1 lane + tracker commit #1 — cubre S3 — route: parent inline — commit: pendiente
- T2 diseño: hipótesis del drop (H1 fib/martian vs H2 socket-lookup TPROXY) + ladder (LOG por hook, kfree_skb tracepoint en el nodo k3d — root disponible ahí) + guard candidate G1 y controles — cubre S1 — route: parent + worker K3D — commit: pendiente
- T3 ciclos K3D: baseline (redirect + received=0 con sVM=1) → G1 → reversión (vuelta a roto) → controles (sin rules.dns sigue denegado; ClusterIP excluido como artefacto) — cubre S1 — route: subagent `gentle-ai-worker`, surface: `odd/dns-handoff-guard/` — commit: pendiente
- T4 vehículo delivery prod + veredicto merge/parked — cubre S1+S2 — route: parent synthesis — commit: este (veredicto + vehículo)

## Veredicto T4 (2026-11-25, parent)

**S1 cubierta para el camino DNS.** G1 validada en K3D con reversión medida en ambas direcciones (filas 2/3, 8, 9/10) + controles (fila 6, G0 rechazada, ClusterIP excluido, reinicios de agente). Sitio del drop MEDIDO (`IP_LOCAL_SOURCE` en `ip_rcv_finish_core`, H1 confirmada, H2 refutada) — verificado por parent contra `raw/82` vs `raw/84` (PRE1_MARKED +4 sin retorno vs INQ/INREPLY +2) y `raw/11` (`received` 22, caché con IPs reales).

**Vehículo**: `scripts/cilium-dns-handoff-guard.sh` (status/add/remove, prio 8), mismo patrón que `scripts/cilium-proxy-return-rule.sh` + persistencia en `/etc/local.d/*.start`. El script mergeado NO aplica nada: la aplicación en el nodo es paso humano con root, con el canary como gate de aceptación y `remove` de un comando como rollback.

**Riesgo residual declarado**: G1 también matchea lookups `iif lo` de la familia gateway (`0x80200`) — camino NO medido. Por construcción no toca ingress externo (`iif eth0`) ni sockets upstream Envoy (`0x80b00` no matchea `0x200/0xf00`); el único solape es pod→VIP hairpin, ya no-fiable sin G1. Follow-up recomendado (no bloqueante del vehículo): ciclo K3D del camino gateway pod→VIP con G1.

**Respuestas al worker**: S1 sí se considera cubierta (camino DNS, con reversión); T4 no exige medir gateway antes del vehículo, pero el body del PR y el header del script declaran el solape como unknown.

## Log

- L1 (2026-11-25, pedido verbatim): "creo que prefiero B. Spineamos up un K3D cluster para testear y listo, ya que es la mas correcta a largo plazo. estas de acuerdo? Siempre es la mejor opción. Y no veo una necesidad de hacer un workaround rápido o parche como es opción A. Si estás de acuerdo, diseña todo el ODD y si también eso está listo, empezó a ejecutarlo."
- L2 base técnica heredada (pilot/fqdn-redirect-repro, mergeado): redirect programado (PROXY PORT 37591, `policy_missing_proxy_redirects=0`, proxy escuchando en 127.0.0.1:37591), veredicto `action redirect`, pero `received=0` + caché vacío + DNS muerto con `all.src_valid_mark=1`; con `0` todo green reversible. Mark del flujo: `0xd7920200` (`& 0xf00 = 0x200`); la guarda del TIL gateway (`-m mark 0x0f00/0x0f00 -j RETURN`) probada y NO sirve acá. Prod confirmado en `all=1`, `eth0=0` (L4 del pilot). Cilium 1.20.4 ambos lados.
- L3 T4 (2026-11-25): worker `mwwdeavg-6-jrh3` done; parent verificó REPORT-GUARD §4/§6 contra raw (82/84/11), `guard.sh` (G1 exacta + revert sin tocar sVM), teardown (solo `feat-supersonic-config` ajeno en pie), scratch /tmp eliminado por parent. Preguntas del worker respondidas en el veredicto.
