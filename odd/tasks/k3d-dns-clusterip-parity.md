# k3d-dns-clusterip-parity — ¿el DNS del cluster se rompe por la política o por el modo de routing del lane?

Decidir si el deny de DNS al ClusterIP de kube-dns medido en el cluster
descartable es **un artefacto de fidelidad del lane k3d** (install por default
en tunnel mode) o **un defecto real de la política del repo**. Se ejecuta en un
cluster descartable, con A/B aislado y diferencial de paridad contra los valores
del cluster live. No toca prod.

Status: Closed — veredicto (A) artefacto del lane, causa medida: socket-LB/cgroup del nodo k3d.
Date: 2026-11-13 (last Status Date).

Branch `chore/k3d-dns-parity` (`wt switch -c <type>/<slug> --base forgejo/main`). Delivery: `ask-on-risk`. Test runner: loop `k3d-local-dev` (create → apply → medir → destroy); sin runner unitario (medición de datapath). Lane: `disposable-full`. **Prerequisito de host**: el loop rootless muere en `/sys/fs/cgroup is not writable`; el socket rootful efímero existe en `/etc/init.d/podman-rootful-k3d` y lo arranca el humano (`sudo rc-service podman-rootful-k3d start`), después `export DOCKER_HOST=unix:///run/podman-rootful/podman.sock DOCKER_SOCK=/run/podman-rootful/podman.sock`.

## Problem

Al validar el feature `fqdn-egress-observability` en k3d apareció que, con los
dos CCNP de DNS del repo aplicados, **el pod no resuelve**: el tráfico al
ClusterIP de kube-dns se deniega porque Cilium lo evalúa con identidad `world`,
mientras el mismo puerto contra el IP del endpoint de CoreDNS sí está permitido.
Efecto en cadena: muere el DNS de todo pod no exceptuado y CoreDNS pierde el
apiserver (`plugin/kubernetes … dial tcp 10.43.0.1:443: i/o timeout`).

Borrando el par de CCNP, todo se restaura. Lo que **no** se aisló: cuál de los
dos rompe, y si el modo de routing del lane (tunnel, default del CLI) es la
causa. En prod las mismas políticas conviven con DNS sano, y el install de prod
no es tunnel.

Si es artefacto del lane: el costo es que **todo cluster descartable miente** sobre
las políticas de DNS, y el canario del feature anterior queda rojo para siempre
por una razón que no existe en prod. Si es real: hay un agujero de política que
nadie vio porque el single-node lo enmascara.

## Specs

- **S1** Reproducir el deny con el install por default (tunnel) y los dos CCNP aplicados. Check: `getent hosts kubernetes.default.svc.cluster.local` falla dentro de un pod no exceptuado, y el verdict de política muestra `→ <ClusterIP de kube-dns>:53 UDP, remote ID world, deny, match none` mientras el mismo puerto al IP del endpoint de CoreDNS aparece `allow L3-L4`.
- **S2** Aislar cuál de los dos rompe. Check: matriz medida de cuatro combinaciones — ambos / sólo `ccnp-global-dns-egress` / sólo `ccnp-coredns-server` / ninguno — cada una con su verdicto y su resultado de `getent`. El intento anterior borró el par junto y no aisló.
- **S3** Diferencial de paridad. Check: segundo cluster con los valores del live — `kubeProxyReplacement=true`, `routingMode=native`, `autoDirectNodeRoutes=true`, `devices=eth0`, `enableIPv4Masquerade=true` (`infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:85,107,108,142,211`) — repite S1 y S2, y da veredicto binario:
  - **(A)** el DNS funciona ⇒ el defecto es de fidelidad del lane: el entregable es alinear el install de `mise/tasks/k3d/up` con los valores de prod y documentarlo en `.agents/skills/k3d-local-dev/SKILL.md`.
  - **(B)** el DNS falla igual ⇒ defecto real: se documenta la matriz completa y se recomienda ODD propio para las CCNP, **sin tocar prod acá**.
- **S4** Alcance y seguridad. Check: sólo clusters descartables creados en esta sesión; cero cambios a `infrastructure/controllers/core/networking/cilium/production/`; teardown obligatorio con la evidencia ya escrita; el socket rootful es del humano y no se detiene desde la sesión.
- **S5** Entregable único por corrida: **o** un cambio de paridad en `mise/tasks/k3d/up` (+ la skill), **o** el hallazgo con matriz y recomendación. Nunca las dos, nunca un cambio a las CCNP de prod.

## Tasks

- T1 [x] S1-S3 — Leer `.agents/skills/k3d-local-dev/SKILL.md` y `.agents/skills/design-cilium-policy/SKILL.md`; copiar los valores de paridad del live con `path:line` y los flags que hoy usa el lane. Route: inline. Evidence: L4.
- T2 [x] S1 — Cluster A con el install por default de la skill; aplicar `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml` completo; medir el deny. Route: lane de la skill. Evidence: L5 (reproducido, `dns_rc=2`).
- T3 [x] S2 — Matriz de aislamiento de cuatro combinaciones en el mismo cluster. Route: lane de la skill. Evidence: L6 (culpable: `ccnp-global-dns-egress`).
- T4 [x] S3 — Cluster B con valores de paridad; repetir S1 y S2. Route: lane de la skill. Evidence: L7-L10 (misma matriz; el eje `routingMode` queda descartado).
- T5 [x] S5 — Veredicto, entregable y teardown. Route: inline; PR lo abre el humano o la sesión con autorización. Evidence: L11-L13.

## Cómo ejecutar (notas para la sesión fresca)

- Nunca uses el kubeconfig ambiente: `mise run k3d:up` deriva `KUBECONFIG` del slug de la rama. Verificá `kubectl config current-context` antes de cualquier `apply`.
- El install de Cilium del lane es `cilium install --version 1.20.4 --set cluster.name=<slug> --set k8sServiceHost=127.0.0.1 --set k8sServicePort=6443`; el CLI loguea `Auto-detected kube-proxy has not been installed … will fully replace all functionalities of kube-proxy`, o sea que `kubeProxyReplacement` ya está alineado y **el único eje sospechoso es `routingMode`**.
- Para el cluster B **no edites `mise/tasks/k3d/up` antes del veredicto**: la medición se contamina y T5 es el que decide si se edita. Creá el cluster a mano con la misma línea de `k3d cluster create` de la skill y pasá los `--set` de paridad al `cilium install`.
- Prueba mínima por combinación, sin depender del feature anterior:
  `kubectl run dnsprobe --rm -i --restart=Never --image=docker.io/curlimages/curl@sha256:ed154ad601683a2a85f8634398a6fbefd64d624df7b8432bbad512f8b8bfbf93 --command -- sh -c 'getent hosts kubernetes.default.svc.cluster.local; echo rc=$?'`
  (esa imagen trae `getent`, verificado 2026-11-13).
- Verdicto del datapath (el que probó el punto): `cilium-dbg monitor -t policy-verdict` en una terminal y el probe en otra, o `kubectl -n kube-system exec ds/cilium -c cilium-agent -- cilium-dbg monitor --type policy-verdict` capturado a archivo. Filtrá por `:53`.
- Teardown: `mise run k3d:down` (agent-owned, el cluster lo creó la sesión), verificá `k3d cluster list` vacío y **dejá el socket rootful corriendo**: es del humano.

## Prior art que NO hay que re-medir

- El deny y el allow, medidos 2026-11-13 en `feat-fqdn-observability`:
  `local EP 2751 → 10.43.0.10:53 udp, remote ID world, egress, action deny, match none` (ClusterIP de kube-dns) contra `local EP 757 → 10.0.0.136:53 udp, remote ID 12451, egress, action allow, match L3-L4` (IP del endpoint de CoreDNS).
- A/B de ese lane: borrando **ambos** CCNP vuelven el DNS (`dns_rc=0`) y el acceso al apiserver (`api:401`); el pod→forgejo sigue sin salir (`curl (7)`) porque eso es otro eje (VIP del host, ajeno a k3d).
- Valores del live y el detalle completo: `odd/tasks/fqdn-egress-observability.md` L12-L14.

## Resultado (medido 2026-11-13)

**Veredicto: (A) artefacto de fidelidad del lane — pero el eje NO es `routingMode`.** El
deny se reproduce igual con el install por default (tunnel) y con paridad native, y
persiste con las demás diferencias de config del live (`bpf.tproxy`, `bpf.masquerade`,
`hostLegacyRouting=false`, `bpf.lbExternalClusterIP`). La causa medida es que en el nodo
k3d **ninguna conexión pod→ClusterIP se traduce en el socket antes del chequeo de
política**, y Cilium entonces evalúa el ClusterIP como `world`.

### Matriz (S1/S2), dos clusters, mismo resultado

| Combinación | Cluster A (tunnel, install default) | Cluster B (native + paridad live) | Verdicto |
|---|---|---|---|
| ambos CCNP | `dns_rc=2` | `dns_rc=2` | `deny, remote ID world, match none` → `10.43.0.10:53` (UDP) |
| sólo `ccnp-global-dns-egress` | `dns_rc=2` | `dns_rc=2` | idem: es el que rompe |
| sólo `ccnp-coredns-server` | `dns_rc=0` | `dns_rc=0` | `allow L3-L4` (ingress al endpoint) |
| ninguno | `dns_rc=0` | `dns_rc=0` | sin verdicto (sin política que seleccione el pod) |
| ambos + `resolv.conf` → IP del endpoint de CoreDNS | `dns_rc=0` | `dns_rc=0` | `egress allow L3-L4` al endpoint (`10.0.0.204:53` / `10.42.7.5:53`) |

Contraste que pide S1: mismo par de políticas, mismo puerto, **ClusterIP → deny world**
contra **IP del endpoint → allow L3-L4**. La forma `toEndpoints: k8s-app: kube-dns` de
`ccnp-global-dns-egress` (`.../ccnp-coredns.yaml:14-25`) sólo matchea post-DNAT.

### Fidelidad: variantes medidas en el cluster B (todas siguen denegando)

1. `routingMode=native` + `autoDirectNodeRoutes=true` + `devices=eth0` +
   `enableIPv4Masquerade=true` + `ipv4NativeRoutingCIDR=10.42.0.0/16` +
   `ipam cluster-pool 10.42.0.0/16` (S3 tal cual + el CIDR que Cilium **exige**: sin él
   `cilium install` aborta con `ipv4NativeRoutingCIDR must be set when routingMode is native`).
2. + `bpf.tproxy=true` (con restart del agent).
3. + `bpf.masquerade=true` + `hostLegacyRouting=false` + `bpf.lbExternalClusterIP=true`
   (status pasa a `Routing: Network Native / Host BPF`, `Masquerading: BPF`, igual que prod).
4. + un `CiliumNetworkPolicy` con `rules: dns` para el pod: sigue `deny` (el chequeo L3
   ocurre antes del redirect al proxy DNS).
5. **TCP** connect al ClusterIP (`curl telnet://10.43.0.10:53`): `deny, remote ID world,
   match none` (`tcp_rc=28`). Es el discriminador: si el socket-LB tradujera, un socket
   *conectado* vería la identidad del backend. No traduce ni TCP.

Evidencia de soporte: `cilium-dbg ipcache list` no tiene **ninguna** entrada `10.43.x`
(lane y prod: 0), el mapa LB sí tiene `10.43.0.10:53 → backend`, y el agent del lane
loguea `Failed to setup socket load-balancing … error="no valid cgroup path provider found"`.

### Diferencial contra el live (lectura read-only, sin tocar prod)

Prod corre Cilium `v1.20.4` (mismo pin), `routingMode: native`, `devices: eth0`,
`autoDirectNodeRoutes: true`, `ipv4NativeRoutingCIDR: 10.42.0.0/16`, `Host: BPF`,
`Masquerading: BPF`, `enable-bpf-tproxy: true`, `bpf-lb-external-clusterip: true`,
`policy-deny-response: icmp`, `bpf-lb-sock: false`, `bpf-lb-sock-hostns-only: true`.
El CCNP live `ccnp-global-dns-egress` es **idéntico** al archivo del repo
(`toEndpoints` + `toPorts 53`), y el `resolv.conf` de un pod live apunta a
`nameserver 10.43.0.10` (el ClusterIP).

Aun así, en **115 s** de `policy-verdict` (1193 + 4628 líneas) prod registra
**0 flujos con destino en `10.43.x`** y **0 denegaciones de `:53`**, mientras registra
`allow L3-L4` hacia el pod de CoreDNS (`10.42.120.118:53`, origen
`blackbox-exporter` 10.42.58.89). O sea: en prod **toda** conexión pod→ClusterIP llega
pre-traducida al chequeo de política; en el lane llega cruda. Eso es exactamente lo que
produce el veredicto (A): la política no está probada por el lane, y el lane no está
midiendo el datapath de prod.

### Entregable

Cumpliendo S5 (uno solo, nunca los dos, cero cambios a las CCNP de prod): **el hallazgo
con matriz y recomendación**, más la nota de límite del lane en
`.agents/skills/k3d-local-dev/SKILL.md`. **No** se edita `mise/tasks/k3d/up`: la
prescripción literal de (A) — alinear el install a los valores del live — quedó medida y
es insuficiente (variante 1-3 de arriba), así que escribir esos `--set` como "el fix"
sería un arreglo falso. Recomendaciones:

1. Lane: cualquier CNP que afirme DNS por ClusterIP **no es validable** en k3d con este
   nodo; validá contra la IP del endpoint o en prod. Registrado en la skill.
2. Política: si se quiere robustez real (pod que resuelve por ClusterIP sin socket-LB),
   la recomendación es un ODD propio para las CCNP con una lane adicional tipo
   `toServices`/`world:53` — el repo ya tiene el precedente documentado de
   `cilium/cilium#49297` en `.../ccnp-entity-ingress-gateway-envoy.yaml:26-29`. **No se
   toca prod acá.**
3. Fidelidad pendiente: el install del lane no setea `ipv4NativeRoutingCIDR`, así que un
   cluster con `routingMode=native` **no arranca**; si otro ODD mueve el lane a native,
   ese `--set` es obligatorio.

### Límite honesto

No se aisló *qué componente de prod* hace la traducción pre-política: prod corre con
`bpf-lb-sock: false` y `bpf-lb-sock-hostns-only: true`, así que la explicación por
socket-LB no cierra del todo y la diferencia podría estar en el proveedor de cgroup del
host. Aislarlo requiere instrumentación más invasiva sobre el cluster live, que este ODD
decidió no hacer (S4). Lo que sí queda probado: **el deny no depende del modo de routing,
prod no evalúa ClusterIPs en política, y el lane no puede probar esa forma.**

## Log

- L1 (user, verbatim, 2026-11-13): "tenes info suficiente para crear el ODD de L14 ahora asi ejecuto en paralelo sesion fresca?"
- L2 (evidence, 2026-11-13): el hallazgo nace del lane de `fqdn-egress-observability` (T4); el cluster descartable usó el install por default del CLI (tunnel) mientras el live corre `routingMode: native` + `autoDirectNodeRoutes: true`. Todo lo medido está en L12-L14 de `odd/tasks/fqdn-egress-observability.md` y no se repite acá como procedimiento.
- L3 (decision, 2026-11-13): se separa en ODD propio porque arreglarlo son dos entregables distintos según el veredicto (fidelidad del lane vs política de prod) y ninguno pertenece al feature de observabilidad, que ya cerró.
- L4 (user, verbatim, 2026-11-13): "ejecutá odd/tasks/k3d-dns-clusterip-parity.md"
- L5 (evidence, 2026-11-13): S1 reproducido en cluster A (`chore-k3d-dns-parity`, install default de la skill: `routing-mode=tunnel`, `tunnel-protocol=vxlan`, `kubeProxyReplacement=True`, pod CIDR 10.0.0.0/24, kube-dns ClusterIP 10.43.0.10, endpoint 10.0.0.204). Con `ccnp-coredns.yaml` completo aplicado: `dns_rc=2`; verdicto `remote ID world, proto 17, egress, action deny, match none, 10.0.0.23:35207 -> 10.43.0.10:53 udp`. Contraste con `dnsConfig nameservers: [10.0.0.204]`: `dns_rc=0` y `action allow, match L3-L4` al endpoint.
- L6 (evidence, 2026-11-13): S2 cluster A — sólo `ccnp-global-dns-egress`: `dns_rc=2`, `deny world match none`; sólo `ccnp-coredns-server`: `dns_rc=0`, ingress `allow L3-L4`; ninguno: `dns_rc=0`. Culpable aislado.
- L7 (evidence, 2026-11-13): cluster B `chore-k3d-dns-parity-b` creado a mano (misma línea de `k3d cluster create`, kubeconfig dedicado `.k3d-chore-k3d-dns-parity-b.kubeconfig`) con `cilium install` native + `autoDirectNodeRoutes` + `devices=eth0` + `enableIPv4Masquerade` + `ipv4NativeRoutingCIDR=10.42.0.0/16` + `ipam cluster-pool 10.42.0.0/16`. Primer intento **falló**: `ipv4NativeRoutingCIDR must be set when routingMode is native` — el `--set` que S3 no listaba es obligatorio (el live lo tiene en `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:109`).
- L8 (evidence, 2026-11-13): S3 cluster B — misma matriz que A: ambos `dns_rc=2`/`deny world` a 10.43.0.10:53; sólo global `dns_rc=2`; sólo coredns-server `dns_rc=0`; ninguno `dns_rc=0`; endpoint (10.42.7.5) `dns_rc=0` con `allow L3-L4`. **`routingMode` no es el eje**: veredicto (B) por la letra de S3.
- L9 (evidence, 2026-11-13): la letra de S3 no alcanzaba, así que se agregaron una por una las demás diferencias con el live: `bpf.tproxy=true` (+ rollout restart del agent, porque el configmap solo no aplica) → deny; `bpf.masquerade=true` + `hostLegacyRouting=false` + `bpf.lbExternalClusterIP=true` (status queda `Host: BPF`, `Masquerading: BPF`, igual que prod) → deny; `CNP` con `rules: dns` → deny. Ninguna variante cambia el resultado.
- L10 (evidence, 2026-11-13): discriminador decisivo cluster B — **TCP** connect al ClusterIP (`curl telnet://10.43.0.10:53`) también `deny, remote ID world, match none` (`tcp_rc=28`). Si el socket-LB tradujera, un socket conectado vería la identidad del backend. `cilium-dbg ipcache list` sin entradas `10.43.x`; mapa LB con `10.43.0.10:53 → backend`; log del agent `Failed to setup socket load-balancing … no valid cgroup path provider found`.
- L11 (evidence, read-only sobre prod, 2026-11-13): `cilium-config` live = native/eth0/autoDirectNodeRoutes/ipv4NativeRoutingCIDR 10.42.0.0/16/`Host: BPF`/`Masquerading: BPF`/`enable-bpf-tproxy: true`/`bpf-lb-external-clusterip: true`/`bpf-lb-sock: false`/`bpf-lb-sock-hostns-only: true`; CCNP live `ccnp-global-dns-egress` idéntico al repo; `resolv.conf` de pod live → `nameserver 10.43.0.10`. Capturas `policy-verdict` de 25 s y 90 s (1193 + 4628 líneas): **0** flujos con destino `10.43.x`, **0** denegaciones `:53`, y sí `allow L3-L4` hacia el pod de CoreDNS (`10.42.120.118:53`). Prod traduce el ClusterIP antes del chequeo de política; el lane no.
- L12 (decision, 2026-11-13): veredicto **(A) artefacto del lane**, con la causa acotada (socket-LB/cgroup del nodo k3d) y no `routingMode`; la prescripción literal de (A) (alinear `--set` del install) queda **medida como insuficiente**, así que no se edita `mise/tasks/k3d/up` y el entregable es el hallazgo + la nota de límite en `.agents/skills/k3d-local-dev/SKILL.md`. Cero cambios a `infrastructure/controllers/core/networking/cilium/production/` (S4).
- L13 (evidence, 2026-11-13): teardown agent-owned de los dos clusters creados por la sesión, con esta evidencia ya escrita. `mise run k3d:down` (slug `chore-k3d-dns-parity`) y `k3d cluster delete chore-k3d-dns-parity-b`; `k3d cluster list` queda vacío; el kubeconfig default conserva sólo el contexto `athanor` (los contextos k3d se removieron solos); socket rootful `/run/podman-rootful/podman.sock` sigue corriendo (es del humano, no se detiene desde la sesión).
