# Postmortem — Gateway API global: el reply que se iba de paseo (2026-11-02 → 2026-11-04)

**Estado:** cerrado. Causa raíz confirmada, fix aplicado y verificado, persistencia instalada.
**Severidad:** la totalidad del ingreso HTTPS del homelab (`*.athanor.local`) devolvía 503.
**Trackers canónicos:** `odd/tasks/cilium-gateway-upstream.md` (L1–L19),
`odd/tasks/gateway-envoy-deep-fix.md` (track paralelo), upstream
[`cilium/cilium#49784`](https://github.com/cilium/cilium/issues/49784) y
[`#46422`](https://github.com/cilium/cilium/issues/46422).

---

## 1. Resumen para el que tiene 60 segundos

Cada request a `https://<algo>.athanor.local` moría a los **5.0 segundos exactos** con
`503 upstream connect error ... connection timeout`. El SYN de Envoy llegaba al pod, el pod
respondía con SYN-ACK, Cilium entregaba ese SYN-ACK al stack del host — y ahí se esfumaba.
No era el listener, no era TLS, no era el pod, no era política, no era el kernel.

`cilium-envoy` marca sus sockets de salida con `fwmark 0x80b00` (magic de *egress-proxy* +
identidad `ingress`). Cilium instala la `ip rule` que corresponde a ese magic **solo si hay
IPsec o WireGuard habilitado**. Sin cifrado esa regla no existe, así que el reply —marcado
`0xa00`— caía en la regla genérica hacia la tabla 2005, cuya única ruta es
`default via <cilium_host> dev cilium_host`: el paquete se **reenviaba** en vez de entregarse
al socket que esperaba. El socket quedaba en `SYN-SENT` y Envoy abortaba a los 5s.

El fix es una línea: `ip rule add priority 9 fwmark 0x0a00/0xfff000 lookup local`.

---

## 2. Impacto

| Plano | Estado durante el incidente |
|---|---|
| Ingreso HTTPS (`:443`, todos los hostnames) | **Caído** — 503 en 5.0s |
| Forgejo UI / API / PRs | Caído por gateway (la app estaba sana) |
| GitHub/Forgejo Actions visible | Caído (la API no respondía) |
| SSH de Forgejo (`:2222`) | Sano |
| Pod→pod y ClusterIP | Sano |
| Direct-to-pod (probes, port-forward) | Sano |
| Runner tomando jobs | Sano |

El detalle cruel: **casi todo estaba sano**. Eso es lo que hizo el incidente tan caro —
cada verificación devolvía verde y el síntoma seguía ahí.

Lane degradada que mantuvo el trabajo en marcha: `kubectl port-forward` a
`127.0.0.1:18080` para la UI/API de Forgejo y PRs por túnel; push por SSH `:2222`.

---

## 3. Línea de tiempo

| Cuándo | Qué | Evidencia |
|---|---|---|
| 2026-09-04 … 11-01 | El gateway sirve normalmente con Cilium 1.20.x | `Gateway` 80d, CNP de forgejo 50d; kernel sin cambios desde 10-05 |
| **2026-11-02** | **Reboot del nodo.** Desde acá, gateway roto | reporte humano; `pacman.log` sin cambio de kernel ni de Cilium en la ventana |
| 11-02 | Primer diagnóstico: SYNs apilados, CT con `Tx 0`, sospecha de proxy L7/CNP | `docs/til/2026-11-02-cilium-l7-proxy-outage.md` |
| 11-02/03 | Bisección **1.20.2 negativa** (mismo fallo) ⇒ no es regresión de un patch | L8 del tracker |
| 11-03/04 | Se descarta que dependa de la CNP (falla con L4 y con L7) | L9–L10 |
| 11-04 15:30Z | El síntoma *parece* cambiar a `000000` (falla rápida) | reporte humano |
| 11-04 | Se verifica que el listener **está vivo** (404 sin SNI en ~2ms) | L11 |
| 11-04 | Discriminador A1 (contadores de mangle): **incrementan** ⇒ H1 refutada como causa única | L12 |
| 11-04 | Tres knobs probados y descartados en vivo (BBR-scope, hostLegacyRouting, tproxy) | L12–L17 |
| 11-04 | Barrido de `SO_MARK`: `0x80000` funciona, `0x200` da `ENETUNREACH` | L16 |
| 11-04 | `ss -tnpe` muestra el socket real: **`fwmark:0x80b00`**, dueño `cilium-envoy` | L16 |
| 11-04 | Se encuentra el bug conocido `#46422` con la misma marca y la misma firma | L17 |
| 11-04 | Fix aplicado: `ip rule priority 9 fwmark 0x0a00/0xfff000 lookup local` | L18 |
| 11-04 | Verde: forgejo 200 en 3.5ms (conexión upstream nueva), grafana 200, runner OK | L18 |
| 11-04 | Persistencia `/etc/local.d/cilium-proxy-return-rule.start` + `scripts/cilium-proxy-return-rule.sh` | L19 |

---

## 4. Causa raíz

### 4.1 El sistema de marcas, que es el nudo

Cilium no decide política ni ruteo con iptables: usa un entero de 32 bits que viaja en cada
paquete (`skb->mark`), partido en campos:

```
0x80b00  =  0x8 0000  |  0b00
             ─────┬────    ──┬─
          identidad 8    magic del proxy
          (reserved:      (rol del paquete)
           ingress)
```

- **Identidad** (16 bits altos): quién es el par en el modelo de política. `8` =
  `reserved:ingress`, "esto viene del proxy de ingreso".
- **Magic** (4 bits): qué rol cumple. `0x0200` proxy-ingress, `0x0a00` proxy-egress,
  `0x0b00` = egress + "llevo identidad".

Para cada magic Cilium instala una `ip rule`: "si el paquete lleva esta marca, buscá su ruta
en esta tabla, no en la normal".

### 4.2 Los dos defectos que se combinan

**Defecto A — el listener no se declara ingress.** Envoy decide qué magic ponerle al socket
upstream mirando una bandera interna (`is_ingress`) del listener. El listener del
Ingress/Gateway —un balanceador L7 norte-sur— **no la tiene puesta**, así que Envoy pone
`0x0b00` (egress) donde correspondería el magic de ingress. Es el mecanismo descripto en
`#46422`.

**Defecto B — Cilium no instala la ruta para una marca que su propio proxy emite.**
`requireFromProxyRoutes()` en `upstream:pkg/proxy/routes.go` instala la regla del magic de egress
**solo cuando hay IPsec o WireGuard**. Es decir: una condición de *feature* usada como si
fuera un invariante. Si el proxy puede emitir la marca, la ruta debe existir, con o sin
cifrado.

### 4.3 El viaje del paquete, dirección por dirección

**Ida (Envoy → pod): funcionaba.** La marca `0x80b00` no matchea las reglas 9 ni 10, cae en
la tabla `main` — que en este nodo **sí** tiene la ruta a pods
(`10.42.0.0/16 via 10.42.61.59 dev cilium_host`). El SYN llegaba.

**Vuelta (pod → Envoy): moría.** Cilium marca el reply como proxy-return (`0xa00`). Sin la
regla específica, cae en `10: from all fwmark 0xa00/0xf00 lookup 2005`, y la tabla 2005 tiene
una sola ruta:

```
default via 10.42.61.59 dev cilium_host
```

Destino `10.42.61.59`, ruta que dice "salí por `cilium_host` hacia `10.42.61.59`" ⇒ el paquete
se **reenvía** en lugar de entregarse localmente. Verificado de forma independiente:

```
ip route get 10.42.61.59 mark 0x0      -> local 10.42.61.59 dev lo table local
ip route get 10.42.61.59 mark 0x80000  -> local ... dev lo table local
ip route get 10.42.61.59 mark 0x80b00  -> local ... dev lo table local
ip route get 10.42.61.59 mark 0xa00    -> 10.42.61.59 dev cilium_host table 2005   ← acá muere
```

### 4.4 Por qué no aparecía en ninguna parte

Ésta es la parte que hay que memorizar. El paquete **no fue dropeado por nadie**: se lo llevó
el ruteo. Por lo tanto no hay evento que emitir.

| Fuente | Lo que decía |
|---|---|
| `cilium-dbg monitor --type drop` | Nada. Cero drops para el flujo. |
| `iptables -t filter`, `-t mangle` INPUT/FORWARD | Vacías, sin reglas de drop |
| `nftables`/contadores netfilter | Sin movimiento atribuible |
| Contadores TCP del kernel (`InErrs`, `InCsumErrors`, `AttemptFails`, `ListenDrops`) | `+0` en ventanas de 6s comparadas contra baseline idle |
| `cilium-dbg monitor` (flujos) | `-> stack` — **y era verdad**: Cilium entregó el paquete al stack |
| Envoy | Único indicador: `upstream_cx_connect_fail == upstream_cx_total`, +1 por request |

Un paquete que muere en policy routing es **invisible por diseño** para las tres capas que uno
usaría para diagnosticar. Esa es la lección de observabilidad del incidente, y está desarrollada
en `docs/research/tetragon-roi-deployment.md`.

---

## 5. Por qué "se rompió de la nada"

No se rompió la configuración. Se rompió un **orden**.

Las `ip rule` son estado de runtime, no config declarativa. En cada boot, Cilium, Tailscale y
el resto las instalan en un orden y con una presencia que dependen de qué arrancó primero. El
agujero (falta la regla del egress-proxy) **estuvo siempre ahí**; el reboot del 2 de noviembre
cambió el conjunto/orden y lo hizo activo.

**Lo que sigue sin explicación, y se declara como tal:** no hay captura de `ip rule show`
previa al incidente, así que no se puede probar cuál era la diferencia exacta. La hipótesis
más fuerte es el orden de instalación entre `cilium` y `tailscaled`. Lo que sí está probado:
el estado actual está corregido, es idempotente y sobrevive al boot.

---

## 6. Pistas falsas (y por qué eran razonables)

| Hipótesis | Cómo murió |
|---|---|
| Regresión de Cilium 1.20.3 | Bisección a **1.20.2**: mismo fallo |
| Falta la CNP / la CNP está en L7 | Falla igual con CNP L4 y con L7; falla incluso para grafana, fuera de esa CNP |
| El listener `:443` está caído | VIP sin SNI responde 404 en ~2ms, TLS termina |
| Congestión (BBR en pods) | `bbrHostNamespaceOnly: true` aplicado, reconciliado y verificado: 503 igual |
| Reply-path demux vía BPF host routing | `hostLegacyRouting: true` con `Routing: Host: Legacy` confirmado: 503 igual |
| BPF TPROXY mal marcando | `tproxy: false` confirmado en vivo: 503 igual |
| Marca de identidad `ingress` | Socket propio con `SO_MARK 0x80000` conecta y recibe 200 |
| El pod está mal | Probes de kubelet 1/1 sin restarts; direct-to-pod 200 en 0.8ms |
| Downgrade a 1.19.1 lo arregla | El bug atraviesa 1.17.6 → 1.20 (`#44529`, `#46422`, `#47940`) |

El costo de estas pistas fue alto porque cada una exigía un ciclo
merge → reconcile → verificar en el cluster vivo. Tres knobs, tres ciclos.

---

## 7. Fix

```sh
ip rule add priority 9 fwmark 0x0a00/0xfff000 lookup local
```

`priority 9` gana sobre la regla 10 de Cilium y manda el proxy-return a la **tabla local**,
donde está esperando el socket. Es exactamente la regla que Cilium instalaría si tuviera
encriptación habilitada.

**Codificado** en `scripts/cilium-proxy-return-rule.sh` (`status` / `add` / `remove`,
idempotente), y **persistido** con `/etc/local.d/cilium-proxy-return-rule.start` (OpenRC
`local` service, ya habilitado).

**Riesgo evaluado antes de aplicarlo:** el cluster tiene **cero** políticas L7 de egress, que
son las únicas que usan legítimamente la tabla 2005. Nada dependía de ese salto.

**Rollback:** `ip rule del priority 9` (o `scripts/cilium-proxy-return-rule.sh remove`).

---

## 8. Verificación

| Criterio | Resultado |
|---|---|
| gateway → forgejo | `200` en 3.5 ms, con conexión upstream **nueva** (`upstream_cx_total` 12→13) |
| gateway → grafana | `200` en 3.9 ms |
| blocky / ntfy / rustfs / flux / headplane | `200` / `200` / `403` / `404` / `404` (todo sano) |
| Runner toma un job | Sí — tasks 4552, 4553, 4554 |
| SSH `:2222` | Conecta |
| Direct-to-pod | `200` en 0.8 ms |
| Persistencia | `/etc/local.d/cilium-proxy-return-rule.start` root:root 0755, `sh -n` OK |

Método: se verificó con conexiones upstream nuevas, no con conexiones ya establecidas —
Envoy reusa conexiones y un `200` podía ser caché de un upstream que sobrevivió.

---

## 9. Hallazgos laterales (fuera de este incidente)

- **`hubble-ui`**: 503 por `Policy denied` — su CNP no incluye `identity ingress`.
  `cilium-dbg monitor --type drop` lo muestra explícitamente. Falla de policy, no de datapath.
- **`longhorn-ui` y `openbao`**: sus `Service` no existen; los HTTPRoute apuntan a nombres
  muertos.
- **`SO_MARK 0x200` en un socket de host** ⇒ `ENETUNREACH`. La regla `9: 0x200/0xf00 → tabla
  2004` manda el tráfico a una tabla que solo tiene `local default dev lo`, inservible para
  OUTPUT. Bug latente independiente; no está en el camino del gateway.

---

## 10. Lecciones

1. **Telemetría vacía no es evidencia de normalidad.** Tres sistemas dijeron "todo bien"
   mientras el tráfico moría. Si el síntoma es "no pasa nada", hay que buscar *fuera* de los
   planos instrumentados — y el primer lugar a mirar es el ruteo por marca.
2. **El tracepoint `skb:kfree_skb` es el ariete correcto** para "¿dónde murió este paquete?"
   (muestra `location` y `reason`). No se usó al principio; habría ahorrado los tres knobs.
3. **`ss -tnpe` es la medición más rentable** en un fallo de conexión de un proceso ajeno:
   da dueño, pid, cgroup y `fwmark` en una línea.
4. **`ip route get <destino> mark <M>`** traduce una marca a su consecuencia de ruteo en
   milisegundos. Sin `doas`, sin capturas.
5. **"El pod está sano" no implica "el camino está sano".** Probes, pod→pod y ClusterIP
   funcionaban y no decían nada sobre la pierna host-netns → pod.
6. **No confundir un defecto del proxy con un defecto de la red.** La firma
   `cx_connect_fail == cx_total` + timeout determinístico de 5s apunta al socket upstream,
   no a L3.
7. **Una condición de feature no es un invariante.** Si el componente emite una marca, la ruta
   debe existir siempre. Atarla a "¿tiene cifrado?" fue el error de diseño.

---

## 11. Qué quedó abierto

| Ítem | Estado |
|---|---|
| Fix upstream (que Cilium instale la regla sin exigir cifrado) | `#49784` y `#46422` abiertos; evidencia completa cargada |
| Por qué empezó exactamente el 2026-11-02 | **Desconocido** — hipótesis: orden de `ip rule` al boot; sin captura previa no se puede probar |
| Persistencia ante reboot | Cerrada — `local.d` instalado, falta confirmarlo en el próximo boot real |
| Observabilidad de drops de ruteo | Abierta — ver `docs/research/tetragon-roi-deployment.md` |
| F1/F2 (`hubble` policy, `longhorn`/`openbao` services) | Registrados en el tracker, corresponden a otras ramas |

---

## Véase también

- `docs/adr/110-host-level-datapath-state-outside-gitops.md` — el `ip rule`
  de la sección 7 como primera instancia de una clase: estado de datapath a
  nivel de host que GitOps no posee; cómo se declara, se verifica tras cada
  reboot y se retira cuando upstream instale la regla sin exigir cifrado.
- `.agents/skills/cilium-datapath-debug/SKILL.md` — el ladder de evidencia
  (8 escalones), los fingerprints por familia de fallo y los anti-patrones
  que dejó este incidente, como skill de diagnóstico read-only.
- `docs/til/2026-10-17-cilium-gateway-l7-unreachable-from-node-host-netns.md`
  — el vecindario host-netns↔Gateway L7: un modo de fallo DIFERENTE (alcance
  desde el host, ya corregido el 2026-10-17) que no debe confundirse con el
  retorno de proxy roto de este postmortem.
