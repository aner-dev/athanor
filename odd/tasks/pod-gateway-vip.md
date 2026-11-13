# pod-gateway-vip — el tráfico pod→VIP del gateway se cuelga en el Envoy

Explicar y decidir por qué un pod no puede hablar con un hostname
`*.athanor.local`: el tráfico al VIP del gateway se redirige al Envoy local
(`-> proxy port 18035`) y **no sale a la red**, mientras el mismo pod alcanza
el IP LAN del nodo, los ClusterIPs e internet. No es cosmético: tumbó el
rollout de Forgejo (su init crea el provider OIDC contra `auth.athanor.local`)
y dejó el canario de observabilidad FQDN en rojo estructural
(`odd/tasks/fqdn-egress-observability.md` L19-L20).

Status: Active. Date: 2026-11-13 (last Status Date).

Branch TBD (`wt switch -c <type>/<slug> --base forgejo/main`). Delivery:
`ask-on-risk`. Test runner: ninguno unitario — diagnóstico de datapath
read-only sobre el nodo vivo (escalera de `.agents/skills/cilium-datapath-debug/SKILL.md`),
y loop `k3d-local-dev` sólo si hace falta reproducir. Lane: `live-read-only`;
cualquier cambio de Gateway/Envoy es post-merge single-writer con gate humano.

## Problem

Medido 2026-11-13 sobre el live (`KubeProxyReplacement: True`, `Socket LB:
Enabled`, `Proxy Status: OK … 12 redirects active`, `routingMode: native`):

| Desde el pod `vmalert`, con captura `cilium-dbg monitor --type trace` | Traza |
|---|---|
| → `192.168.100.241:443` (VIP interno) | `<- endpoint 300 … SYN` luego `-> proxy port 18035 flow … state new`; **nunca** `-> network … ifindex eth0`. Cliente: timeout, status 000. |
| → `192.168.100.240:443` (VIP externo) | igual; `cilium-dbg service list` mapea `.240:443 => 127.0.0.1:10917` |
| → `192.168.100.239:10250` (IP LAN del **nodo**) | `-> stack, identity 125131->host` + `SYN, ACK` de vuelta → **conecta** |
| → `1.1.1.1:443` | `-> network … identity …->world` + `SYN, ACK` → 200 |
| → ClusterIP vmsingle `:8428` | 200 |

O sea: **la LAN no está rota**. Lo que cuelga es el VIP del gateway, y el
síntoma es "el proxy acepta y no hay upstream". Consecuencia ya materializada:
el init container de Forgejo (`configure-gitea`), que resuelve
`auth.athanor.local` → `.241`, muere con `dial tcp 192.168.100.241:443: i/o
timeout` y el rollout queda en 503 hasta converger.

Nota de método (L3): una primera medición mía afirmó "ningún pod alcanza
`192.168.100.0/24`" y era falsa — el probe usaba `wget` sin capturar status, así
que cualquier exit≠0 se leía como timeout. La captura de traza es la que zanjó
la diferencia entre "LAN rota" y "VIP colgado".

## Specs

- **S1** Caracterizar el cuelgue. Check: queda identificado **dónde** se pierde la conexión con evidencia del datapath: (a) el Envoy acepta el SYN y no tiene filter chain/upstream para ese tráfico (comparar el `CiliumEnvoyConfig`/listener del gateway con la request del pod), o (b) el upstream del Envoy se re-captura a sí mismo (hairpin), o (c) el SYN del pod se redirige en origen (socket LB) a un listener que no aplica. Cada hipótesis con su comando y su salida.
- **S2** Veredicto de diseño: ¿pod → VIP debe funcionar? Check: el ODD cierra con una salida explícita — **(A)** es defecto de configuración del Gateway/Envoy → cambio propuesto con blast radius y gate humano, o **(B)** es un límite conocido: se documenta en `docs/conventions/` que un cliente **in-cluster** usa ClusterIP y nunca `*.athanor.local`, con la lista de consumidores que hoy lo violan.
- **S3** Blast radius enumerado. Check: manifiestos con `*.athanor.local` que se resuelven desde dentro del cluster, cada uno con veredicto medido (funciona / roto / no aplica). Precedente a favor de (B): `apps/renovate/base/cronjob.yaml:59` ya usa `http://forgejo-forgejo-http.forgejo.svc.cluster.local:3000` como `RENOVATE_ENDPOINT` y sus Jobs completan.
- **S4** Caso vivo de Forgejo. Check: el provider OIDC deja de depender de un destino que cuelga desde el pod (URL in-cluster, o resolución del nombre a un destino alcanzable), y un rollout de Forgejo converge sin crash-loop del init.
- **S5** Cero mutaciones no supervisadas. Check: diagnóstico read-only; ningún cambio a Gateway, Envoy, CCNP ni configuración de login sin gate humano; si se reproduce en k3d, se coordina con la sesión dueña de ese lane.

## Tasks

- T1 [ ] S1 — Leer `.agents/skills/cilium-datapath-debug/SKILL.md` y correr la escalera sobre el cuelgue del VIP (empezando por el lado Envoy: listener/filter chains y el upstream del route). Route: live read-only.
- T2 [ ] S3 — Enumerar consumidores in-cluster de `*.athanor.local` y clasificarlos con medición. Route: inline.
- T3 [ ] S1-S2 — Veredicto (defecto vs límite documentado) con la evidencia de T1. Route: inline + decisión humana.
- T4 [ ] S2 — Entregable según veredicto: propuesta de Gateway/Envoy (A) o convención + lista (B). Route: docs/PR.
- T5 [ ] S4 — Arreglo del caso Forgejo OIDC. Route: PR separado, gate humano (toca login).

## Prior art

- Medición y controles completos: `odd/tasks/fqdn-egress-observability.md` L19-L20.
- Estrategia: `.agents/skills/cilium-datapath-debug/SKILL.md` y las skills de gateway (`gateway-upstream-triage`, `cilium-envoy-*`).
- Mapa de redirecciones medido: `cilium-dbg service list` → `192.168.100.240:{80,443} => 127.0.0.1:10917`, `192.168.100.241:{80,443} => 127.0.0.1:18035`, `10.43.249.204:{80,443} => 127.0.0.1:18035`.
- Patrón ya establecido en el repo: `RENOVATE_ENDPOINT` usa ClusterIP (`apps/renovate/base/cronjob.yaml:59`).

## Log

- L1 (user, verbatim, 2026-11-13): "abri todos los que sean necesarios y elegí vos el orden, pero ejecuta de punt a punta para investigar todo lo posible, docuemtnarlo y fixear."
- L2 (evidence, 2026-11-13): tabla de arriba, con capturas `monitor --type trace` para VIP interno, IP del nodo y control a internet; el canario fue retargetado a `quay.io` porque su target interno no podía ponerse verde (L20 de `fqdn-egress-observability.md`).
- L3 (correction, 2026-11-13): mi primera conclusión ("ningún pod alcanza la LAN") era un artefacto de probe: `wget` sin `-S`/status convierte cualquier exit≠0 en "timeout". La traza mostró `SYN, ACK` desde el IP del nodo y proyección a `proxy port 18035` para el VIP. Corregido acá y en los comentarios del canario y de su CNP antes de mergear el PR que los toca.
- L4 (decision, 2026-11-13): ODD propio porque el arreglo puede tocar Gateway/Envoy en prod y el caso de login de Forgejo merece su propio PR con gate humano.
