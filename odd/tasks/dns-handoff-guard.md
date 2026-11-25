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
- T4 vehículo delivery prod + veredicto merge/parked — cubre S1+S2 — route: parent synthesis — commit: pendiente

## Log

- L1 (2026-11-25, pedido verbatim): "creo que prefiero B. Spineamos up un K3D cluster para testear y listo, ya que es la mas correcta a largo plazo. estas de acuerdo? Siempre es la mejor opción. Y no veo una necesidad de hacer un workaround rápido o parche como es opción A. Si estás de acuerdo, diseña todo el ODD y si también eso está listo, empezó a ejecutarlo."
- L2 base técnica heredada (pilot/fqdn-redirect-repro, mergeado): redirect programado (PROXY PORT 37591, `policy_missing_proxy_redirects=0`, proxy escuchando en 127.0.0.1:37591), veredicto `action redirect`, pero `received=0` + caché vacío + DNS muerto con `all.src_valid_mark=1`; con `0` todo green reversible. Mark del flujo: `0xd7920200` (`& 0xf00 = 0x200`); la guarda del TIL gateway (`-m mark 0x0f00/0x0f00 -j RETURN`) probada y NO sirve acá. Prod confirmado en `all=1`, `eth0=0` (L4 del pilot). Cilium 1.20.4 ambos lados.
