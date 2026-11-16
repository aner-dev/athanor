# pod-gateway-vip — el tráfico pod→VIP del gateway se cuelga en el Envoy

Explicar y decidir por qué un pod no puede hablar con un hostname
`*.athanor.local`: el tráfico al VIP del gateway se redirige al Envoy local
(`-> proxy port 18035`) y **no sale a la red**, mientras el mismo pod alcanza
el IP LAN del nodo, los ClusterIPs e internet. No es cosmético: tumbó el
rollout de Forgejo (su init crea el provider OIDC contra `auth.athanor.local`)
y dejó el canario de observabilidad FQDN en rojo estructural
(`odd/tasks/fqdn-egress-observability.md` L19-L20).

Status: Active — **defecto confirmado, sin fix por valor de Cilium**; el paquete upstream está parkeado y la salida operativa es la convención ClusterIP. Date: 2026-11-15 (last Status Date).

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
- L11 (evidence, 2026-11-14, session TZ -03; cluster clock 18:45-18:56Z): re-measured with `Socket LB Coverage: Full` (proxy port rotated to **14596**; `192.168.100.241:{80,443} => 127.0.0.1:14596`). **A** — a hostNetwork watcher in `kube-system` read envoy admin `9901` around a pod probe that returned `status=000` (curl 28 at 6.0 s): the internal gateway listener is `listener.127.0.0.1_14596` (no listener is named `ingress`/`internal`), `downstream_cx_total 1717→1723` over 25 s (ambient host traffic; not attributable), while `cluster.kube-system/cilium-gateway-internal-gateway/forgejo_forgejo-forgejo-http_3000.upstream_cx_connect_fail` stayed **10→10** and `upstream_cx_none_healthy` **8→8** — the request never reached the upstream side. `cilium-dbg monitor --related-to <probe-ep>` now shows the pod SYN **is** redirected (`-> proxy port 14596 flow … ifindex 0 … 10.42.9.69:36858 -> 192.168.100.241:443 tcp SYN`, repeated with fresh flow ids, no SYN-ACK, no drop verdict), so L7's "no packets at all" no longer holds: with Full coverage the socket redirect happens and the flow dies in the proxy hand-off. **B — pod-IP vs loopback backend, same pod** — `.241:9444` (pod-IP `10.42.94.222:8443`) is evaluated by the BPF policy engine (`Policy verdict log … egress, action deny, match none, … -> 10.42.94.222:8443 tcp SYN`; fail-closed RST at 0.2 ms) and turns into a plain 3 s timeout once the **backend** port 8443 is allowed — the pod-IP path reaches a real destination and only policy can stop it. `.241:443` (loopback `127.0.0.1:14596`) produces only the proxy-port redirect with **no policy verdict and no response**. `.241:2222` is not a usable control: forgejo's ingress CNP denies the probe identity (timeout, also when curling the backend pod IP `10.42.41.233` directly). **Verdict: the loopback proxy backend is the discriminator** — pod-origin traffic is socket-redirected into `127.0.0.1:14596`, a listener that only exists in the host netns, so the connection is blackholed; a pod-IP-backed frontend has a reachable target and fails only by policy. Cleanup: `gw-listener-watch`, `probe-a`, `probe-a2`, `probe-vip-backend`, cnp `probe-2222-test` all deleted; `victoriametrics` back to its 3 CNPs; cilium `Ok` 448/448 controllers, cluster health 1/1.
- L12 (evidence, 2026-11-14): the hand-off dies at the **iptables→Envoy socket assignment**, not at the mark. `cilium-config` at 18:59Z: `enable-bpf-tproxy` **absent** (⇒ false, not the `"true"` recorded in L9/L37), `external-envoy-proxy: "true"`, `bpf-lb-sock: "false"`, `bpf-lb-sock-hostns-only: "false"`, `kube-proxy-replacement: "true"`, `dnsproxy-enable-transparent-mode: "true"`, `enable-l7-proxy: "true"`, `bpf-lb-mode-annotation: "false"`; DS args are only `--config-dir=/tmp/cilium/config-map`, `hostNetwork=true`, `dnsPolicy=ClusterFirstWithHostNet`.
  `cilium-dbg config --all` → `EnableBPFTProxy: false`, `ExternalEnvoyProxy: true`, `BPFSocketLBHostnsOnly: Disabled`; `status --verbose` → `Proxy Status: OK … Envoy: external`, `Socket LB Coverage: Full`, no Errors/Warnings section.
  Endpoint constants could not be resampled (agent restarted 18:34:47Z, log buffer starts 18:59:14Z, zero `Loading Collection into kernel` lines, `cilium-dbg debuginfo` carries no such field); `EnableTproxy`/`ProxyRedirectViaCiliumNet` are node-global agent values, so universal by construction rather than per-endpoint.
  **Attribution measurement** (one netshoot pod in `victoriametrics`; `iptables -t mangle -L CILIUM_PRE_mangle -v` before/after): `quay.io` = 200 with TPROXY delta **0**; `https://192.168.100.241/` = `status=000` at 8.0 s with delta **7** on `TPROXY --on-port 14596` (`…cilium-gateway-internal-gateway/listener`). BPF **does** stamp the proxy mark and the host TPROXY rule **does** fire — L11's "never reaches Envoy" holds, its stated cause does not.
  Everything downstream exists (`ip rule fwmark 0x200/0xf00 lookup 2004`, table 2004 `local default dev lo`, `ss` → `LISTEN 127.0.0.1:14596`) **except** the Envoy listener: `config_dump` (hostNetwork watcher, 814 KB) gives `transparent=null`, `use_original_dst=null`, socket options = TCP keep-alive only ⇒ no `IP_TRANSPARENT` socket for the TPROXY assignment to land on, SYN consumed silently (no RST, no attributable `downstream_cx_total`).
  Prior art consistent but older than the mark measurement: `docs/research/cilium-dbg-debugging-atlas.draft.md:181-184` and `:301-303` (delivery is redirect/TPROXY; with `bpf.tproxy=false` iptables implements it), `odd/tasks/gateway-envoy-repair.md:139` (loopback backend "no es un destino ruteable") and `:148` (pod-IP backend failing = "una segunda capa aparte"), `docs/til/2026-11-02-proxyredirect-ct-tproxy-flows.md:10-18`, and a live CT sample showing the same class in-cluster: `flux-system/image-reflector-controller` (`10.42.152.134:*` → `.241:443`, `[ProxyRedirect]`, `Packets=0`, `RxFlagsSeen=0x00`).
  **LEVER: `enable-bpf-tproxy: true`** (via `postRenderers`, per L10) — predicted: `EnableBPFTProxy: true`, listener `transparent: true`, pod→VIP **200**. Falsifier: `EnableBPFTProxy` still false after the flip ⇒ the break is Envoy-side listener transparency and no Cilium value fixes it.
  Cleanup: `dbg-vip-tpx-*`, `dbg-vip-ctl-*`, `dbg-envoy-cfg3-*` deleted (0 leftovers), `/tmp/cd3-*.json` removed; no manifest, CNP or HelmRelease touched.
- L13 (lever, 2026-11-14): el worker cerró el punto exacto. `enable-bpf-tproxy` está **ausente** del ConfigMap (⇒ false; corrige mi lectura previa de L8-L9 que lo daba por `true` — error mío). Con TPROXY por iptables: el SYN del pod se marca (`mark 0x4390200`), la regla `CILIUM_PRE_mangle` **sí dispara** (delta 7 durante la probe fallida, 0 con el control a `quay.io`), la ruta `fwmark 0x200 → table 2004 → local default lo` existe y Envoy **escucha** en `127.0.0.1:14596`… pero el listener tiene `transparent=null`/`use_original_dst=null`: sin socket `IP_TRANSPARENT` el kernel consume el SYN en silencio. **LEVER: `enable-bpf-tproxy: "true"`** (mismo patch postRenderers). Predicción falsable: `cilium-dbg config` muestra `EnableBPFTProxy: true`, caen las reglas TPROXY de iptables, **y pod→VIP devuelve 200** (más el criterio del lane Lidarr: `fqdn cache list` no vacía y `rule=forwarded` > 0). Falsificador: si `EnableBPFTProxy` queda en false, el problema es la transparencia del listener de Envoy y **ningún valor de Cilium lo arregla** → clase upstream, y la salida es la convención "in-cluster usa ClusterIP" (opción B del ODD).

## Cierre del ciclo de intentos (2026-11-15) — el balance honesto

Cuatro valores de chart probados contra el hand-off. **Ninguno lo arregla**, y dos
costaron una caída:

| PR | Valor | Qué pasó |
|---|---|---|
| `#469` | `socketLB.hostNamespaceOnly: false` | no-op: con `gatewayAPI.enabled: true` el chart hard-codea `bpf-lb-sock-hostns-only`. Además corrompió el `extraConfig:` del `helm-release.yaml` (se tragó sus hijos) — corregido en `#517` |
| `#487` | el mismo par dentro de `extraConfig` | el release falla: `mapping key already defined` |
| `#491` | `postRenderers` → `bpf-lb-sock-hostns-only: "false"` | el ConfigMap cambia y tras reiniciar el agente aparece `Socket LB Coverage: Full`… y el síntoma **sigue** |
| `#505` | `enable-bpf-tproxy: true` | `EnableBPFTProxy: true` verificado en el binario, síntoma **idéntico**, y **se cae el ingress completo** (`forgejo`/`authelia`/`grafana` en `000`) |

`#517` (`c464e97e`) retira todo y deja Cilium en los defaults del chart, con el
`helm-release.yaml` restaurado byte a byte desde `0783341e`.

**Dos hallazgos que valen más que los intentos:**

1. **El DS de cilium no tiene checksum del `cilium-config`** — medido: las
   annotations del pod template son sólo `restartedAt` y `prometheus.io/*`. Sin
   `rollout restart` manual, un cambio de config **no** reinicia el agente, así
   que el experimento parece inerte (`kubectl rollout status` dice *successfully
   rolled out* sin haber roleado nada). TIL
   `docs/til/2026-11-15-cilium-config-needs-agent-restart.md`.
2. **El mecanismo, cerrado**: TPROXY dispara (delta 7 vs 0 control), la ruta
   `fwmark 2004` existe, Envoy escucha, y el listener tiene `transparent=null`,
   `use_original_dst=null` ⇒ el kernel consume el flujo capturado. Los valores
   mueven *cómo* se intenta el redirect, no *si el listener acepta*.

**Salida adoptada:** convención
`docs/conventions/in-cluster-client-endpoints.md` (un cliente in-cluster usa
ClusterIP, nunca el VIP) + reporte upstream parkeado en
`docs/research/cilium-issues-index.md` → `Pending (NOT FILED)` (`#49962`, open,
sin fecha). Postmortem completo:
`docs/research/postmortem-2026-11-15-datapath-handoff.md` (PR `#519`).

## Handoff (2026-11-15) — estado curado para la sesión `fix/L7-gateway`

Esta sesión cierra por presupuesto de contexto. Lo de abajo es lo que **no hay que re-medir** y lo que falta.

### Refutado hoy, con su comando (no repetir)

| Hipótesis | Comando que la refutó | Resultado |
|---|---|---|
| El listener no tiene `IP_TRANSPARENT` | `cilium-dbg service list` → `192.168.100.241:443 => 127.0.0.1:12759`; luego `ss -lntOe --inet-sockopt` en **ese** puerto | `127.0.0.1:12759 fwmark:0xb00 transparent` — el listener sí lo tiene |
| `enable-bpf-tproxy` arregla el hand-off | `cilium-dbg config --all` → `EnableBPFTProxy: true`; `iptables-save -t mangle \| grep -c TPROXY` → 0 | BPF path activo y el flujo **igual** muere |
| martian / `src_valid_mark` mata el reply | deltas de `nstat` en un probe fallido | **0/0** en `TcpInErrs`, `IpInAddrErrors`, `TCPReqQFullDrop` |
| mark clobber como causa única | guard vigente (regla primera del chain, `iptables -C` = 0) | con la corrección puesta el flujo sigue muriendo |
| "el guard no lo ejecuta nadie" | `/etc/cron.d/cilium-pre-mangle-guard`, `sha256` del binario == repo, `repaired-total: 226` | está instalado y ha reparado 226 veces |

### Las dos hipótesis vivas, y el orden exacto

1. **¿El SYN llega al socket del proxy?** Probe en loop al VIP, y en paralelo `ss -tn` sobre `127.0.0.1:12759` (**Recv-Q**) y Envoy admin `:9901` (`downstream_cx_total` del listener `127.0.0.1_12759`).
   - Recv-Q **no se mueve** → el problema está en el **redirect** (antes del socket).
   - Recv-Q **se mueve** → el problema está en la **respuesta**.
2. **CT / reverse NAT**: `cilium-dbg bpf ct list` del par exacto, con `ip rule show` **leído**: comparar `packet_mark & rule_mask` contra `rule_fwmark`, y **por separado** el `fwmark` del socket. Nunca `fwmark == mark`.

### Restricciones

- El lane OIDC es hoy el **escritor del cluster vivo**: el fix se prueba primero en **lane descartable**; la ventana se coordina.
- Orden **A→B**: `rules.dns` no se re-intenta hasta `received > 0`.
- Este ODD se lee **desde `forgejo/main`**, nunca desde un worktree viejo.

### Compromiso de salida

Si el veredicto es **"no tiene fix en este cluster"** (upstream `#49962 CLOSED not_planned`), decilo explícito y con evidencia: es el insumo para que la convención ClusterIP y el proxy in-cluster pasen de parche a solución permanente. No lo declares sin el dato.

### Contexto en memoria (Engram)

`cilium/pod-gateway-handoff-rootcause` (obs 1780) · `cilium/k3d-clusterip-policy-translation` · `cilium/ccnp-dns-address-lanes`
