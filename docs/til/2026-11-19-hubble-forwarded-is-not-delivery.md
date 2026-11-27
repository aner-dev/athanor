# TIL: hubble `FORWARDED` no prueba que el paquete llegó — hay que leer el SYN-ACK (o su ausencia)

- **Date:** 2026-11-19
- **Context:** fix del 404/502 externo de `vpn.athanor.fyi` (lane `fix/vpn-fyi-road`, PRs #691 → #699 → #727).

## Lo que confundía

Dos PRs agregaron CIDR allows al CNP de `cloudflared` para llegar al `cilium-gateway-external-gateway` (`10.43.239.15/32`, después también la VIP `192.168.100.240/32`). Ambos mergearon con CI verde y Flux reconcilió. El edge seguía sirviendo 502 con `dial tcp 10.43.239.15:443: i/o timeout`.

La trampa: el chequeo de hubble parecía dar verde.

```
portfolio-site/dbg-vip-cloudflared-id -> kube-system/cilium-gateway-external-gateway:443
  to-proxy FORWARDED (TCP Flags: SYN)
```

`FORWARDED` significa **"Cilium entregó el SYN al proxy L7"**, no "el origen respondió". Tres SYNs repetidos, cero SYN-ACK. El veredicto era de tránsito, no de salud del camino.

## La medición que sí discriminó

Un probe con la **identidad real** del pod (netshoot con `app.kubernetes.io/name=cloudflared` en `portfolio-site`) contra `headscale:8080`:

```
headscale-system/headscale-sample-0:8080 (ID:82368)
  policy-verdict:none EGRESS DENIED (TCP Flags: SYN)
```

Eso sí era política — y con los dos peers Tier-0 (egress en `cloudflared`, ingress en `headscale-cnp`) el mismo probe dio **200 en 8ms**.

## Regla

Cuando un allow parezca no surtir efecto:

1. Leé el **flags y la secuencia**, no solo el veredicto: `SYN` repetido sin `SYN-ACK` = el destino no contestó, aunque hubble diga `FORWARDED`.
2. Compará con un destino vecino desde la **misma identidad**. Si ahí dice `EGRESS DENIED`, es política; si dice `FORWARDED` y calla, es datapath (en este caso el known pod→Gateway L7 hairpin de `docs/research/postmortem-2026-11-10-gateway-pod-to-vip-hairpin.md`).
3. `DROPPED` es la única señal concluyente de política. `FORWARDED` es solo el primer salto.

## Consecuencia

El fix definitivo no fue más CIDR: fue cambiar el origen del túnel a `http://headscale.headscale-system.svc.cluster.local:8080` (HTTP plano; CF edge termina el TLS público) con dos peers de política. Gate externo: 200 en `/` y `/health` desde CF-RAY CDG. La firma dejó de ser `server: envoy` — esperado, porque el bypass ya no pasa por Envoy.

## Ver también

- `docs/research/postmortem-2026-11-10-gateway-pod-to-vip-hairpin.md` — mecanismo de fondo (`127.0.0.1:<proxy>` como backend L7).
- `docs/conventions/netshoot-probe-standard.md` — identidad del probe = lo que mide; un probe neutral mide default-deny, no la política del workload.
