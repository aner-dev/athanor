# Postmortem — DNS del cluster: el grant que dependía de una traducción no declarada (2026-11-13 → 2026-11-14)

**Estado:** cerrado. Causa raíz medida, fix mergeado (`c5df5f20`) y verificado post-merge.
**Severidad:** latente, **sin outage**. El DNS del cluster —y el acceso de CoreDNS al
apiserver— descansaba al 100% en una propiedad del datapath que ninguna política declaraba:
si esa traducción se detenía, el grant de nombre-resolución de todo workload caía de una sola vez.
**Trackers canónicos:** `odd/tasks/k3d-dns-clusterip-parity.md` (medición, PR #454),
`odd/tasks/ccnp-dns-clusterip-lane.md` (decisión + L18–L19, PR #461 y #471),
TIL `docs/til/2026-11-13-clusterip-evaluated-as-world.md`.

---

## 1. Resumen para el que tiene 60 segundos

La baseline DNS del repo (`ccnp-global-dns-egress`, `endpointSelector: {}`) granteaba `:53`
a los pods de CoreDNS **por identidad**: `toEndpoints → k8s:k8s-app: kube-dns`. Pero el
resolver de un pod no habla con el pod de CoreDNS: habla con el **ClusterIP** del Service,
`10.43.0.10`. Ese ClusterIP no tiene entrada en ipcache, así que la regla sólo matchea si algo
reescribe el ClusterIP a la IP de un backend **antes** del chequeo L3 — socket-level load
balancing. Donde esa reescritura no ocurre, Cilium clasifica el flujo como identidad `world`
y no hay regla que matchee: `deny, match none`.

Medido en el lane descartable de k3d (Cilium 1.20.4 = pin de producción), mismas políticas,
mismo puerto: ClusterIP → `deny, remote ID world, match none` (`dns_rc=2`); IP del endpoint de
CoreDNS → `allow L3-L4` (`dns_rc=0`). Aislado a `ccnp-global-dns-egress` sola con una matriz de
cuatro combinaciones (ambos / sólo global / sólo coredns-server / ninguno).

Producción se comporta al revés: 115 s de `policy-verdict` read-only mostraron **0** flujos
destinados a cualquier ClusterIP `10.43.x` y **0** denies de `:53`, mientras sí aparecía
`allow L3-L4` contra la IP del pod de CoreDNS. Producción traduce antes del chequeo de
política. Por eso el DNS sano de producción **nunca fue evidencia de que la política fuera
correcta**.

El fix son lanes de dirección junto a las lanes de identidad, que quedan intactas:
`toCIDRSet 10.43.0.0/16` en 53 UDP/TCP y `toCIDRSet 10.43.0.1/32` en 443/6443 —la segunda
para el propio acceso de CoreDNS al apiserver, mismo defecto, misma clase—. Mergeado como
`c5df5f20`.

---

## 2. Impacto

| Plano | Estado |
|---|---|
| DNS de workloads en producción | Sano — y **contingente**: depende de una traducción no declarada |
| DNS en el lane k3d (mismas políticas) | **Roto** — `dns_rc=2`, `deny, world, match none` al ClusterIP |
| CoreDNS → apiserver (mismo ClusterIP, `10.43.0.1`) | Sano en producción, misma clase de defecto |
| HTTP/S, storage, runner, resto del cluster | Sin efecto |
| Outage en producción | **Ninguno** — producción tradujo durante toda la ventana |

El detalle incómodo: no hubo síntoma en producción. Lo que había era una **dependencia oculta
al 100%**: toda la resolución de nombres del cluster descansaba en un comportamiento del
nodo (la reescritura pre-política del ClusterIP) que ningún manifiesto del repo declaraba y
que ninguna alerta vigilaba. Una regresión de ese comportamiento no habría degradado el DNS:
lo habría apagado entero, DNS de workloads y acceso de CoreDNS al apiserver al mismo tiempo.

---

## 3. Línea de tiempo

| Cuándo | Qué | Evidencia |
|---|---|---|
| — | `ccnp-global-dns-egress` grantea `:53` por identidad de endpoint a `kube-dns`; el resolver apunta al ClusterIP | `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml` |
| 2026-11-13 | El feature `fqdn-egress-observability` falla en k3d: con los dos CCNP de DNS del repo, un pod no resuelve | ODD `k3d-dns-clusterip-parity` |
| 2026-11-13 | Primer verdicto medido: ClusterIP → `deny, world, match none`; IP del endpoint → `allow L3-L4` | idem, matriz de 4 combinaciones |
| 2026-11-13 | Descartados uno por uno: `routingMode: native` con valores de paridad del live, `bpf.tproxy`, `bpf.masquerade`, `hostLegacyRouting=false`, `bpf.lbExternalClusterIP`, y una política L7 `rules: dns` | el deny no se mueve |
| 2026-11-13 | Discriminador: TCP al ClusterIP también denegado (un socket conectado por construcción) ⇒ no es una rareza del resolver | idem |
| 2026-11-13 | El agente de k3d lo dice al arrancar: `Failed to setup socket load-balancing … no valid cgroup path provider found` | log del agente |
| 2026-11-13 | Producción, read-only: 115 s de `policy-verdict` ⇒ **0** flujos hacia `10.43.x`, **0** denies de `:53`, `allow L3-L4` contra la IP del pod de CoreDNS | cluster live |
| 2026-11-13 | Falso fix medido y rechazado: `toServices` compila al mismo selector `any:k8s-app: kube-dns`, no crea entrada ipcache del ClusterIP y deniega igual | ODD `ccnp-dns-clusterip-lane` L5 |
| 2026-11-13 | Fix: lanes de dirección (`10.43.0.0/16` :53 UDP/TCP; `10.43.0.1/32` :443/:6443) junto a las lanes de identidad intactas | PR #461, merge `c5df5f20` |
| 2026-11-13 | Post-merge: Flux tomó el SHA en ~40 s; `cilium-dbg preflight validate-cnp` verde; DNS respondió desde pods vivos; 0 errores de API de CoreDNS; 30 s de `policy-verdict` con **0** denies de `:53` y **0** destinos `10.43.x` (la lane está cargada y sin estrenar); el guard estático nuevo pasó de RED (`exit=1` contra el contenido pre-merge) a PASS sin tocarlo | ODD `ccnp-dns-clusterip-lane` L18, PR #471 |
| 2026-11-14 | Este postmortem | — |

---

## 4. Causa raíz

### 4.1 La forma del grant es una aserción, no un grant

`toEndpoints` nombra una **identidad de endpoint**. El resolver del pod nombra un **Service**.
Entre las dos cosas hay un paso —la traducción del ClusterIP a la IP del backend— que ocurre
antes del chequeo L3 y que la política no puede ver ni garantizar. Escribir un peer de
identidad para un destino que el pod alcanza por ClusterIP es, literalmente, afirmar
"en este nodo la traducción corre siempre, para todo socket, antes de la política".

Rara vez es falsa en producción, y ahí está la trampa: es verdadera *hoy*.

### 4.2 Por qué una identidad no puede matchear un ClusterIP

El ClusterIP `10.43.0.10` **no tiene entrada en ipcache** (`cilium-dbg ipcache list` no tiene
ninguna entrada `10.43.x`, ni en el lane ni en producción). Sin entrada, Cilium no tiene
identidad que asignarle: el paquete llega al chequeo de política con el ClusterIP en
`daddr`, se clasifica como identidad `world`, y ninguna de las reglas por identidad matchea.
El verdicto lo dice sin rodeos: `deny, match none`.

La traducción la hace socket-level load balancing —los hooks de cgroup `cil_sock4_connect` /
`cil_sock4_sendmsg`, con `kubeProxyReplacement: "true"`—. Cuando dispara, el chequeo ve la
identidad de CoreDNS y permite. Cuando no, ve `world`.

### 4.3 El nodo puede perder la capacidad sin que nadie toque YAML

En el nodo de k3d la jerarquía cgroup v2 no es descubrible como cgroup path de Cilium, así
que los hooks de socket quedan pineados pero nunca alcanzan los cgroups de los pods, y el
agente lo reporta en el arranque (`no valid cgroup path provider found`). Es una capacidad
del nodo, no un valor del install: alinear el lane a los valores de producción
(`routingMode: native`, `autoDirectNodeRoutes`, `devices`, CIDR nativo, pool de IPAM) no
movió el deny, y sumar `bpf.tproxy`, `bpf.masquerade`, `hostLegacyRouting=false`,
`bpf.lbExternalClusterIP` tampoco. Escribir esos flags como "el fix" habría escondido la
limitación real.

### 4.4 Producción traduce — y eso es lo que hacía invisible el defecto

En producción cada conexión pod→ClusterIP llega al chequeo de política ya traducida: 115 s de
`policy-verdict` sin un solo flujo hacia `10.43.x` y sin un solo deny de `:53`. El cluster
estaba sano porque la traducción corría, no porque la política fuera correcta. La política
era correcta **por contingencia**.

### 4.5 El falso fix que había que medir para descartar

`toServices` parece la respuesta obvia ("granteá el Service, no el pod"), y no lo es: compila
al mismo selector `any:k8s-app: kube-dns`, no crea entrada ipcache para el ClusterIP y
deniega idénticamente. El repo ya tenía ese negativo escrito en
`apps/headscale/base/networking/cnp.yaml:93` ("neither the reserved kube-apiserver entity nor
toServices matched live"). Sólo un peer de **dirección** matchea un ClusterIP pre-DNAT.

---

## GAP DE OBSERVABILIDAD

- **Nada alerta sobre un deny de política hacia el CIDR de servicios en `:53`.** Si la
  traducción pre-política se detiene en el nodo, todos los grants de DNS fallan a la vez y la
  única señal disponible hoy son los workloads fallando: no hay métrica, no hay alerta, no hay
  watcher. El cluster tiene vigilancia para el datapath del gateway y para martians de ruteo,
  y ninguna para el plano que resuelve nombres.
- **El lane descartable reportó un rojo de canario por una razón de entorno, y nada en el
  lane decía "este nodo no puede traducir ClusterIPs".** Sin esa frase, el verdicto del lane
  se leyó como verdicto de política durante días, y el defecto real quedó tapado por una
  fidelidad de entorno que nadie había nombrado. Un lane que no puede reproducir una
  capacidad del nodo debe decirlo al medir, no dejar que su silencio se interprete.

---

## DESCONOCIDOS DECLARADOS

1. **Qué componente de producción hace la traducción pre-política sigue sin aislarse, y la
   config cambió mientras este documento estaba en `main`.** Al escribir esto, producción
   corría `bpf-lb-sock: false` con `bpf-lb-sock-hostns-only: true`; desde `285afbb2`
   (`fix(cilium): let socket LB cover pods so gateway VIPs work in-cluster`, 2026-11-14
   18:30-18:37 UTC) la config efectiva es `bpf-lb-sock-hostns-only: **false**`, con el agent
   reiniciado a las 18:34:40 UTC. O sea: la premisa con la que se escribió este desconocido
   ya no describe el cluster.
   El dato que falta sigue siendo el mismo: una traza del **primer** paquete de un pod de
   workload hacia un ClusterIP. Y hay una medición posterior al cambio que **no** lo cierra
   pero lo acota: 30 s de `cilium-dbg monitor --type trace` a las 19:2x UTC dieron 1103
   líneas con `:53`, destino la IP del **pod** de CoreDNS (`10.42.243.226:53`), y **0**
   líneas con proxy port. Es decir, con `hostns-only: false` aplicado la traducción
   pre-política **sigue ocurriendo** y el DNS no se movió; lo que no se sabe es si ahora la
   hace el mismo componente o uno distinto que produce el mismo efecto observable. Hasta
   tener la traza, "producción traduce" es un hecho medido y "lo hace X" es hipótesis —
   con la variante nueva (socket LB cubriendo pods) como hipótesis principal.
   Si algún día aparecen destinos `10.43.x` en un `policy-verdict` de producción, es la
   señal de que la traducción dejó de ocurrir: ese es el disparador que este desconocido
   deja definido.
   **Reformulado el 2026-11-15:** la hipótesis "socket-LB cubriendo pods es lo que traduce"
   quedó **refutada** por
   [`postmortem-2026-11-15-datapath-handoff.md`](postmortem-2026-11-15-datapath-handoff.md)
   §5: con `Socket LB Coverage: Full` el SYN ya se redirige y el flujo muere igual, porque
   el hand-off al listener L7 es lo que está roto (`transparent=null`, sin socket
   `IP_TRANSPARENT`). Ese documento también prueba lo que este postmortem advirtió sin
   poder medir: enganchar el proxy DNS (`rules.dns`, PR #510) tumbó el DNS cluster-wide en
   menos de un minuto y se revirtió (#514). Lo que queda de este desconocido ya no es *quién
   traduce* sino **por qué el camino que funciona es el que no pasa por el proxy**:
   in-cluster por ClusterIP, que es exactamente lo que las lanes de dirección de `#461`
   dejan cubierto por política.
2. **Un `wget` desde un pod vivo a `10.43.0.10:9153` dio timeout sin verdicto de política y
   sin evento de drop.** Queda sin explicación y se registra como **no probado**, no como
   deny: un timeout sin verdicto no es evidencia de política (la evidencia válida es el mapa
   de política del endpoint, `cilium-dbg bpf policy get <id>`).

---

## 5. Acciones verificables

| # | Acción | Estado |
|---|---|---|
| 1 | Lanes de dirección en `ccnp-global-dns-egress` (`10.43.0.0/16` :53 UDP/TCP) y en `ccnp-coredns-server` (`10.43.0.1/32` :443/:6443), con las lanes de identidad intactas | **Hecho** — `c5df5f20` |
| 2 | Regla de forma de política en `.agents/skills/design-cilium-policy/SKILL.md`: un peer que nombra un Service o sus endpoints afirma que la traducción corre; sólo un peer de dirección cubre un ClusterIP pre-DNAT | **Hecho** — PR #461 |
| 3 | Guard estático `tests/scripts/test-ccnp-coredns-address-lanes.sh` (sin cluster): afirma las dos lanes de dirección con sus puertos, la presencia de las de identidad, que `toServices` no vuelva, y que las lanes CIDR del archivo sean exactamente 2 | **Hecho** — RED (`exit=1`) contra el contenido pre-merge, PASS sin tocarlo después |
| 4 | Registro post-merge en el ODD (`ccnp-dns-clusterip-lane` L18–L19) | **Hecho** — PR #471 |
| 5 | Alerta sobre flujos denegados hacia el CIDR de servicios en `:53` | **NO hecha** — recomendada, necesita su propio ODD; la mecánica la posee la skill `alerts-pipeline` |

---

## Mejoras de harness

1. **El guard de runtime bloquea `git push --force*` incluso con autorización humana explícita
   en la sesión, y no ofrece ninguna vía de rewrite autorizada.** El único recurso que le
   queda al agente es pushear la misma historia a una rama nueva, y eso deja un ref
   superseded atrás. Una vía de rewrite sancionada y auditada —o una regla permanente
   documentada— eliminaría ese debris.
2. **Una afirmación de sesión de "mergeado" no es evidencia.** El trabajo post-merge tiene que
   empezar probando que el merge existe (`git branch -r --contains <sha>`, estado del PR y el
   objeto vivo), porque en esta sesión la afirmación precedió al merge dos veces.
3. **`kubectl run -i` devuelve salida vacía de forma intermitente**, así que una sonda puede
   leerse como "sin resultado" en lugar de como resultado. Para evidencia, crear el Pod desde
   un manifiesto, esperar la fase y leer `kubectl logs` (ver
   `docs/conventions/netshoot-probe-standard.md`, "Probe reliability").
