# pod-gateway-vip — el tráfico pod→VIP del gateway se cuelga en el Envoy

Explicar y decidir por qué un pod no puede hablar con un hostname
`*.athanor.local`: el tráfico al VIP del gateway se redirige al Envoy local
(`-> proxy port 18035`) y **no sale a la red**, mientras el mismo pod alcanza
el IP LAN del nodo, los ClusterIPs e internet. No es cosmético: tumbó el
rollout de Forgejo (su init crea el provider OIDC contra `auth.athanor.local`)
y dejó el canario de observabilidad FQDN en rojo estructural
(`odd/tasks/fqdn-egress-observability.md` L19-L20).

Status: Active — **mecanismo medido y fix propuesto** (PR que toca valores de Cilium: requiere ventana humana). Date: 2026-11-13 (last Status Date).

Branch TBD (`wt switch -c <type>/<slug> --base forgejo/main`). Delivery:
`ask-on-risk`. Test runner: ninguno unitario — diagnóstico de datapath
read-only sobre el nodo vivo (escalera de `.agents/skills/cilium-datapath-debug/SKILL.md`),
y loop `k3d-local-dev` sólo si hace falta reproducir. Lane: `live-read-only`;
cualquier cambio de Gateway/Envoy es post-merge single-writer con gate humano.

## Problem

Medido 2026-11-13 sobre el live (`KubeProxyReplacement: True`, `Socket LB:
Enabled`, `Proxy Status: OK … 12 redirects active`, `routingMode: native`).

**Lo que está probado (tres corridas reproducibles, curl con status explícito
desde pods con egress `world`):**

| Probe desde un pod | Resultado |
|---|---|
| `https://forgejo.athanor.local/api/healthz` (VIP interno, SNI correcto) | `status=000` a los 6.0s |
| `https://192.168.100.241/` (VIP por IP) | `curl: (28)` timeout |
| `https://quay.io/` (control internet) | `status=200` en 0.76s |
| `https://192.168.100.239:10250` (IP LAN del nodo) | traza `-> stack, identity host` + `SYN, ACK` → conecta |
| ClusterIP vmsingle `:8428` | 200 |

Traza (`cilium-dbg monitor --type trace`) del flujo al VIP: el SYN entra como
`<- endpoint 300 … -> 192.168.100.241:443` y va a `-> proxy port 18035`; **nunca**
aparece `-> network ifindex eth0`, y se repiten retransmisiones con flow-ids
distintos. `cilium-dbg service list` mapea `.241:{80,443} => 127.0.0.1:18035` y
`.240:{80,443} => 127.0.0.1:10917`.

**Lo que quedó refutado (no repetir):**

1. "Ningún pod alcanza `192.168.100.0/24`" — falso: el IP LAN del nodo responde con SYN-ACK. El primer probe usaba `wget` sin captura de status y leía cualquier exit≠0 como timeout.
2. "Falta la entidad `ingress` en el CNP" — refutado: con una CNP temporal que admitía `toEntities: [world, ingress]` sobre `:443` (creada, probada y borrada en el mismo minuto) el VIP **siguió** colgando con `status 000`.

**Y es intermitente, no determinista:** Forgejo está arriba y su init container
sólo pasa si el fetch de discovery a `auth.athanor.local` (el mismo VIP) tuvo
exito; hoy falló en un rollout y volvió a pasar minutos después, mientras mis
cinco probes posteriores seguían colgando. Eso lo pone en la clase de incidente
de datapath ya documentada en el repo (2026-11-04 proxy-return, 2026-11-06
mark clobber), no en la de "política mal escrita".

## Specs

- **S1** Caracterizar el cuelgue intermitente, con la escalera de `.agents/skills/cilium-datapath-debug/SKILL.md` como procedimiento dueño. Check: la causa queda identificada con una medición que distinga: (a) Envoy acepta y no responde porque no hay filter chain / upstream sano para ese listener — `cilium-envoy` admin `stats` y `config_dump` del listener del gateway interno; (b) el upstream del Envoy se re-captura (hairpin) — `cx_connect_fail`/`upstream_rq_timeout` por cluster en las mismas stats; (c) el redirect en origen (socket LB) apunta a un listener que no responde — comparar `127.0.0.1:18035` contra el estado del pod de Envoy. Se espera que la respuesta esté en (a)/(b): los contadores de Envoy son la única capa que no se miró todavía.
- **S2** Veredicto de diseño: ¿pod → VIP debe funcionar? Check: el ODD cierra con una salida explícita — **(A)** es defecto de configuración del Gateway/Envoy → cambio propuesto con blast radius y gate humano, o **(B)** es un límite conocido: se documenta en `docs/conventions/` que un cliente **in-cluster** usa ClusterIP y nunca `*.athanor.local`, con la lista de consumidores que hoy lo violan.
- **S3** Blast radius enumerado. Check: manifiestos con `*.athanor.local` que se resuelven desde dentro del cluster, cada uno con veredicto medido (funciona / roto / no aplica). Precedente a favor de (B): `apps/renovate/base/cronjob.yaml:59` ya usa `http://forgejo-forgejo-http.forgejo.svc.cluster.local:3000` como `RENOVATE_ENDPOINT` y sus Jobs completan.
- **S4** Caso vivo de Forgejo. Check: el provider OIDC deja de depender de un destino que cuelga desde el pod (URL in-cluster, o resolución del nombre a un destino alcanzable), y un rollout de Forgejo converge sin crash-loop del init.
- **S5** Cero mutaciones no supervisadas. Check: diagnóstico read-only; ningún cambio a Gateway, Envoy, CCNP ni configuración de login sin gate humano; si se reproduce en k3d, se coordina con la sesión dueña de ese lane.

## Tasks

- T1 [x] S1 — Leer `.agents/skills/cilium-datapath-debug/SKILL.md` y correr la escalera sobre el cuelgue del VIP. Route: live read-only. Evidencia en L6/L7: el paquete muere antes de Envoy.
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
- L5 (correction, 2026-11-13): dos hipótesis mías murieron con medición antes de proponer arreglo: "la LAN es inalcanzable" (falso: el IP del nodo da SYN-ACK) y "falta la entidad `ingress`" (falso: con `world`+`ingress` admitidos el VIP sigue colgando). La que sobrevive es "el redirect al Envoy local no completa", y el carácter **intermitente** (Forgejo pasó, mis probes no) la alinea con la clase de incidente de datapath que la skill ya documenta. Regla de método que costó tres iteraciones: un probe cuyo resultado se lee por exit code sin capturar status convierte cualquier fallo en "timeout" y me hizo afirmar dos cosas falsas; desde acá se mide siempre con status + tiempo explícitos.
- L6 (note, 2026-11-13): el probe de `ingress` se hizo con una CNP temporal `probe-ingress-entity-test` en `victoriametrics` (aditiva, no puede quitar lanes) y se borró en el mismo minuto; verificado que el namespace quedó con sus tres CNP originales.
- L6 (evidence, 2026-11-13): rung de Envoy ejecutado sin mutar el pod de plataforma. `kubectl debug` sí corrió (exitCode 0, logs en `-c debugger-4bwqv`) y confirmó admin en **9901** (200), 9902 cerrado. Un pod **hostNetwork** efímero (creado en `kube-system`, borrado al terminar) leyó las stats: `cluster.kube-system/cilium-gateway-internal-gateway/forgejo_forgejo-forgejo-http_3000.upstream_cx_connect_fail: 84` y `...upstream_cx_none_healthy: 4`. **Durante una probe desde un pod que dio timeout a 8 s esos contadores no se movieron (84→84)**, y en la misma ventana el host tardó **11 ms** en dar 200. Conclusión: la request del pod **nunca llega a Envoy**; el upstream del gateway no tiene nada que ver con este cuelgue (los 84 fallos son históricos, de las caídas del forge).
- L7 (mechanism + fix, 2026-11-13): el live corre con `Socket LB Coverage: **Hostns-only**` (`cilium-dbg status --verbose`), el agente recibe sólo `--config-dir=/tmp/cilium/config-map`, y `cilium-config` **no** tiene claves `socket-lb` ⇒ es el default del chart 1.20.4. Los frontends del gateway son loopback (`192.168.100.241:{80,443} => 127.0.0.1:18035`), así que sin traducción en el pod el SYN se reescribe a `127.0.0.1` **dentro del netns del propio pod** y desaparece: por eso no hay paquetes en `eth0`/`lo`, no hay verdicto y Envoy no ve nada. Contrasta con pod→**ClusterIP**, que sí funciona (path BPF LB). Fix propuesto: `socketLB.hostNamespaceOnly: false` (una línea en los valores de Cilium). **No validable en k3d**: ahí socket-LB no setupea por cgroups (límite documentado en #454). Validación = ventana en vivo con rollback = volver el valor a `true`.
- L8 (post-merge test, 2026-11-14): **#469 fue un no-op** y el test post-merge lo cazó: el HelmRelease subió a v199 con `socketLB.hostNamespaceOnly: false`, pero `cilium-config` siguió con `bpf-lb-sock-hostns-only: "true"` y el pod al VIP siguió en timeout (host 200 en 10 ms, mismo minuto). Causa, con evidencia del chart: con `gatewayAPI.enabled: true` (`base/helm-release.yaml:113-114`) el template de Cilium 1.20 **hard-codea** `bpf-lb-sock-hostns-only: "true"` y descarta el valor de `socketLB` (verificado también en el tag 1.20.1: no es regresión de v199). Además `bpf-lb-sock: false` es inerte porque con KPR el agente fuerza socket LB. Fix efectivo: la clave va en el `extraConfig` que **ya existía** en el archivo (se renderiza último y gana). Lección: un valor de chart no está probado hasta verlo en el ConfigMap renderizado; el gate de schema no lo detecta.
- L9 (risk noted, 2026-11-14): dos mediciones previas del repo sugieren que socket LB puede **no alcanzar**: `docs/research/cilium-dbg-debugging-atlas.draft.md:305-312` y `odd/tasks/gateway-envoy-repair.md:148` vieron pod→Gateway-L7 fallar incluso con `bpf-lb-sock=true` y `hostns-only=false` en k3d, y pod socket-LB necesita un cgroup path provider (que en k3d falta, #454). Por eso el paso siguiente es medir en vivo, no dar por cerrado el tema.
- L10 (third attempt, 2026-11-14): #487 tampoco sirvió, y peor: `extraConfig` **rompe el release** ("mapping key bpf-lb-sock-hostns-only already defined at line 184" → render falla, el HR queda en upgrade fallido y Cilium sigue en la revisión anterior). Lección de chart: un valor de `values` no puede sobrescribir una clave que el template ya emite, y `extraConfig` no es una excepción. El único lugar que queda es `postRenderers` (kustomize sobre el manifiesto ya renderizado), que el repo ya usa en forgejo (ADR-022). Estado al escribir esto: **cilium-hr en failed** por #487; el fix está en PR y desbloquea el drift.
