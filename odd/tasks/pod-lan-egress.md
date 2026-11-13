# pod-lan-egress — ningún pod del cluster alcanza 192.168.100.0/24

Explicar y decidir el hallazgo medido el 2026-11-13: desde cualquier pod, todo
destino en la LAN del nodo (`192.168.100.0/24` — los dos VIP del gateway, el
propio IP del nodo) **no responde**, mientras ClusterIPs e internet funcionan
desde el mismo pod y la política **ni siquiera emite verdicto** para esos SYNs.
No es cosmético: rompió el rollout de Forgejo (init OIDC contra
`auth.athanor.local`) y dejó el canario de observabilidad FQDN en rojo
estructural (ver `odd/tasks/fqdn-egress-observability.md` L19-L20).

Status: Active. Date: 2026-11-13 (last Status Date).

Branch TBD (`wt switch -c <type>/<slug> --base forgejo/main`). Delivery:
`ask-on-risk`. Test runner: ninguno unitario — medición de datapath (read-only
sobre el nodo vivo) + loop `k3d-local-dev` si hace falta reproducir. Lane:
`live-read-only` para el diagnóstico; cualquier cambio de valores de Cilium es
post-merge single-writer y va con gate humano.

## Problem

Medido 2026-11-13 sobre el cluster live (`routingMode: native`, `masquerade:
BPF [eth0] 10.42.0.0/16`, `bpf ipmasq list` → sin entradas, o sea SNAT global
sin exclusiones):

| Origen | Destino | Resultado |
|---|---|---|
| pod `vmalert` (egress world 80/443) | `192.168.100.241` VIP interno :443 | TIMEOUT ×3 |
| pod `vmalert` | `192.168.100.240` VIP externo :443 | TIMEOUT |
| pod `vmalert` | `192.168.100.239` (el propio nodo) :10250 http y https | TIMEOUT |
| pod `vmalert` | `github.com`, `quay.io`, `1.1.1.1` | 200 |
| pod `vmalert` | ClusterIP de vmsingle :8428 | 200 |
| init `configure-gitea` de Forgejo | `auth.athanor.local` (→ `.241`) | `dial tcp 192.168.100.241:443: i/o timeout` |
| host | los mismos VIP | responden (404 por Host esperado) |

Y lo más importante: un `cilium-dbg monitor --type policy-verdict` con la probe
corriendo por delante **no muestra ningún flujo hacia `192.168.100.24x`**,
mientras sí muestra `action allow, remote ID world` para el `:443` de internet.
O sea: el SYN no llega a la evaluación de política; muere antes.

Consecuencia ya materializada: ese mismo timeout tumbó el pod nuevo de Forgejo
durante su upgrade (init container en crash-loop → 503 en
`forgejo.athanor.local` hasta que el rollout convergió).

## Specs

- **S1** Determinar en qué etapa muere el SYN. Check: una de estas tres queda probada con evidencia, no con hipótesis: (a) el paquete nunca sale del netns del pod — `cilium-dbg monitor --type trace` sobre el endpoint del pod; (b) sale sin SNAT y la respuesta no vuelve — `tcpdump` en `eth0` del nodo durante la probe (comando de host, gate humano); (c) lo descarta el host antes de Cilium — `ip rule`/`nft`/`rp_filter` según la escalera de `.agents/skills/cilium-datapath-debug/SKILL.md` (ese es el procedimiento dueño; no improvisar una escalera nueva).
- **S2** Veredicto de diseño: ¿los pods **deben** alcanzar la LAN? Check: el ODD cierra con una de dos salidas explícitas: **(A)** es un defecto del datapath → cambio de valores de Cilium propuesto con su blast radius y su gate humano; **(B)** es intencional → se documenta en `docs/conventions/` que un cliente in-cluster usa **ClusterIP**, nunca `*.athanor.local`, y se listan los consumidores que hoy violan esa regla (Forgejo OIDC es el caso vivo).
- **S3** Blast radius enumerado. Check: lista de manifiestos con `*.athanor.local` que se resuelven **desde dentro** del cluster, cada uno con su veredicto: funciona / roto / no aplica. Precedente medido a favor de (B): `apps/renovate/base/cronjob.yaml:59` ya usa `http://forgejo-forgejo-http.forgejo.svc.cluster.local:3000` como `RENOVATE_ENDPOINT`, y sus Jobs completan.
- **S4** Cero mutación no autorizada. Check: el diagnóstico es read-only; ningún cambio a valores de Cilium, CCNP ni prod desde este lane sin gate humano; si se reproduce en k3d, se coordina con la sesión que tenga ese lane (no dos clusters compitiendo).
- **S5** Arreglo del caso vivo de Forgejo. Check: el provider OIDC deja de depender de un destino inalcanzable desde el pod (URL in-cluster, o resolver el nombre a un destino alcanzable), y un rollout de Forgejo converge sin crash-loop del init.

## Tasks

- T1 [ ] S1 — Leer `.agents/skills/cilium-datapath-debug/SKILL.md` y correr su escalera contra el hallazgo, empezando por el rung que descarta pod-ns vs host. Route: live read-only.
- T2 [ ] S3 — Enumerar consumidores in-cluster de `*.athanor.local` y clasificarlos con medición. Route: inline.
- T3 [ ] S1-S2 — Veredicto (defecto vs diseño) con la evidencia del T1. Route: inline + decisión humana.
- T4 [ ] S2 — Entregable según el veredicto: propuesta de valores (A) o convención + lista (B). Route: docs/PR.
- T5 [ ] S5 — Arreglo del caso Forgejo OIDC. Route: PR separado, gate humano (toca el login).

## Prior art

- Medición completa y sus controles: `odd/tasks/fqdn-egress-observability.md` L19-L20.
- Estrategia de diagnóstico: `.agents/skills/cilium-datapath-debug/SKILL.md` (incluye el precedente 2026-11-06 `transparent-socket mark clobber`, que se manifestó como paquetes que no vuelven).
- Patrón ya establecido en el repo: `RENOVATE_ENDPOINT` usa ClusterIP (`apps/renovate/base/cronjob.yaml:59`).

## Log

- L1 (user, verbatim, 2026-11-13): "abri todos los que sean necesarios y elegí vos el orden, pero ejecuta de punt a punta para investigar todo lo posible, docuemtnarlo y fixear."
- L2 (evidence, 2026-11-13): matriz de la tabla de arriba, más tres sondas de política sin verdicto para la LAN y allow para internet desde el mismo endpoint. El canario del feature anterior fue retargetado a `quay.io` porque su target interno no podía ponerse verde (L20 de `fqdn-egress-observability.md`).
- L3 (decision, 2026-11-13): el mecanismo NO se concluye en este doc por analogía: la salida de S1 tiene que ser una medición de la escalera de `cilium-datapath-debug`. Se separa en ODD propio porque arreglarlo puede tocar valores de Cilium en prod, y eso no pertenece al feature de observabilidad.
