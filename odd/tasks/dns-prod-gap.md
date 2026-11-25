# ODD — `fix/dns-prod-gap`: por qué el redirect enganchado no alimenta al proxy en prod

Dispara: #951 mergeado + gate rojo con G1 presente + revert #956. Ventana: el CNP con `rules.dns` sigue vivo hasta que Flux reconcilie el revert.

## Hipótesis a discriminar (medición, no inferencia)

- H1 (placement): el redirect DNS se instala por el path de decisión del puerto 53. En K3D la CNP sintética tenía lane `:53` propio CON `rules.dns`; en prod el `:53` lo abre `ccnp-global-dns-egress` (L4, sin rules) y el `rules.dns` vive en el lane `:443`. Predicción: `bpf policy get` del endpoint canary muestra `53/UDP` SIN `PROXY PORT` (0) aunque la CNP tenga rules.
- H2 (hand-off prod distinto): redirect sí instalado (PROXY PORT ≠ 0 en 53) pero el paquete muere después (kfree reason ≠ IP_LOCAL_SOURCE, o TPROXY no matchea el mark real de prod).
- H3 (G1 no matchea en prod): mark real del flujo canary con magia distinta a `0x200/0xf00`, o la regla fue pisada (revisar `ip rule show` + contadores).

## Plan (todo read-only salvo el probe efímero, ya autorizado)

- T1 lane + tracker (este doc) — commit #1.
- T2 probe diagnóstico con labels del canary (`app.kubernetes.io/name=fqdn-egress-canary`, ns `victoriametrics`, efímero, se borra al final) + `bpf policy get`, verdict DNS, `getent`/`curl` controlados, `received`/cache antes/después.
- T3 nodo (debug read-only): contadores TPROXY pre/post query, `ip rule show` (G1 presente), si H1 refutada y H2 viva: `kfree_skb` reason.
- T4 veredicto + fix (G2 = mover/duplicar `rules.dns` al lane `:53` si H1, o lo que mida H2/H3) o parked.

## Log

- L1 (2026-11-25): gate #951 rojo con G1 presente (3 runs, `received=0`); revert #956 abierto por contrato; humano ordena diagnóstico de punta a punta.
- L2 ceremonia: probe efímero + `kubectl debug` read-only autorizados en la orden ("medi todo vos, y aplica todo vos"). Sin mutaciones de config en vivo; el CNP cambia solo vía repo+PR.
- L3 diagnóstico prod nocturno (2026-11-25, todo read-only; probes y debug pods ya borrados): redirect INSTALADO (PROXY PORT 34933 en 53/UDP del EP canary); hand-off completo (received/forwarded +N por query); forward sale del host (POSTROUTING +4, mark 0x6c20b01, OUT=cilium_host, source spoofeado = IP del pod); upstream sano (directo instantáneo); CERO kfree UDP, CERO drops Cilium atribuibles, caché vacía, proxy i/o timeout; host-firewall inerte (no es); G1 presente. Descartado: v6 (A record), timeout (exit 7 instantáneo pre-G2), redirect ausente (H1 refutada por bpf policy get), hand-off roto (recibidos suben). Angostado a: forward muere entre POSTROUTING y CoreDNS, o el reply se pierde sin traza — ambos silenciosos a kfree/monitor/conntrack. Siguiente medida propuesta: receipt del lado CoreDNS o trace BPF con correlación de task.
- L4 cierre nocturno (2026-11-25): receipt PROBADO con cron suspendido (correlación limpia: CoreDNS responde sufijo-1 NXDOMAIN en 0.0001s); el reply no llega a ningún observador (pod InDatagrams=0, sin socket del agente que lo reclame — verificado 2 veces, mark forward `0x6c20b01` fuera de familia `0x200` así que G1 no lo toca en ningún sentido, tabla 52 = tailnet irrelevante); ingress-deny refutado como causa (monitor limpio en 3 ventanas + G3 sin efecto); `from podIP` falla en `ip route get` pero es test sintético, no el send real (POSTROUTING prueba el send). Con CoreDNS respondiendo y nada llegando: el tramo CoreDNS→proxy/pod pierde el reply sin traza en ningún instrumento disponible read-only. Estado final: G1+G2+G3 mergeados y en prod, hand-off completo, forward emitido, upstream sano, reply fantasma. Opciones: (a) bundle upstream (humano filea, constraint vigente), (b) instrumentación BPF con correlación (fuera del alcance de hoy), (c) parked con evidencia. canary rojo por diseño hasta que el reply aparezca.
