# T2 — FQDN redirect repro en K3D descartable (evidencia cruda)

- **Rama**: `pilot/fqdn-redirect-repro` · **Cluster**: `pilot-fqdn-redirect-repro` (nombre = slug de la rama)
- **Lane**: `k3d-disposable-scoped` (S1/S2/L2): repro sintético, **Flux bootstrap salteado a propósito**
  (isolation model + teardown agent-owned según `.agents/skills/k3d-local-dev/SKILL.md` §6).
- **Cubre**: S1 — "crear un DNS rule de test y replicar el issue para ver si el caché se llena o no".
- **No toca**: clúster vivo, task doc, `odd/pilot-fqdn-redirect-repro/` afuera.
- **Kubeconfig dedicado**: `.k3d-pilot-fqdn-redirect-repro.kubeconfig` (guard en cada script: aborta si
  `KUBECONFIG` no contiene `pilot-fqdn-redirect-repro`; nunca el contexto por defecto).

## 1. Paridad verificada antes de instalar

| pin | valor | fuente |
| --- | --- | --- |
| Cilium (prod) | `1.20.4` | `infrastructure/controllers/core/networking/cilium/base/repository-oci.yaml` → `spec.ref.tag: "1.20.4"` |
| Cilium (lane) | `1.20.4` | `mise/tasks/k3d/up` (`CILIUM_VERSION="1.20.4"`), confirmado por `cilium-dbg version` (Client/Daemon `1.20.4 beb276d2`) y por `cilium status` "Helm chart version: 1.20.4" |
| k3s | `v1.34.5+k3s1` | `rancher/k3s:v1.34.5-k3s1` (pin del skill) |
| cilium-cli / k3d / flux | `0.19.7` / `5.9.0` / `2.9.5` | `mise run k3d:up` |
| runtime | podman **rootful** `unix:///run/podman-rootful/podman.sock` | socket levantado por el humano (S2) |

`flux check --pre` (con el kubeconfig del lane, paso 1 del skill): `✔ Kubernetes 1.34.5+k3s1 >=1.33.0-0`,
`✔ prerequisites checks passed` (el aviso `flux 2.9.5 <2.10.1` es de versión de CLI, no de prerequisitos).

## 2. Qué se aplicó (manifiestos en `manifests/`)

| archivo | contenido |
| --- | --- |
| `00-namespace.yaml` | ns `fqdn-repro` |
| `10-probe-clusterip-dns.yaml` | probe `curlimages/curl:8.11.0`, resolver = kube-dns **ClusterIP** (camino stock) |
| `20-probe-endpoint-dns.yaml` | mismo probe, `dnsPolicy: None` + `dnsConfig.nameservers: [<CoreDNS pod IP>]` (la forma que el skill exige para reglas con peer ClusterIP) |
| `30-cnp-with-dns-rules.yaml` | **A (fix candidate)**: `toFQDNs: example.com, example.org` en `:443` **+** `:53` hacia kube-dns **con `rules.dns: matchPattern "*"`** |
| `40-cnp-without-dns-rules.yaml` | **B (control)**: idéntico **sin** bloque `rules` (DNS plano L3/L4) |

Ejecutores: `measure-stage.sh <label> <with|without|none> <clusterip|endpoint>` (cada escenario limpia
CNPs + probes + `cilium-dbg fqdn cache clean`, aplica, espera, mide) y los diagnósticos
`diagnose-handoff.sh`, `diagnose-trace.sh`, `experiment-handoff-ab.sh`.

## 3. Tabla de mediciones

Contadores: `cilium-dbg metrics list | grep cilium_policy_l7_total` (`proxy_type="fqdn"`,
`rule=received/forwarded`, acumulativos del agente). Caché: `cilium-dbg fqdn cache list`.
Las filas 6/8/9 se corrieron con `net.ipv4.conf.all.src_valid_mark` cambiado en el netns del nodo
(ver §4); el resto con el valor que el nodo trae de fábrica en este lane (`1`).

| # | `rules.dns` | DNS del probe | `src_valid_mark` | `received`/`forwarded` (Δ en el escenario) | `fqdn cache list` | veredicto del flujo DNS | `getent hosts example.com` | `curl -4 https://example.com` |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | sin CNP | ClusterIP | 1 | 0 / 0 | vacío | (sin política) | resuelve | **200** |
| 2 | A **con** | ClusterIP | 1 | 0 / 0 | vacío | `deny … world, match none` (10.43.0.10:53 udp) | falla (exit 2) | `000` — *artefacto de lane* |
| 3 | A **con** | endpoint | 1 | 0 / 0 | **vacío** | `action redirect, match L3-L4` (10.0.0.64:53 udp) | **falla (exit 2, ~4.76 s)** | `000` (no resuelve) |
| 4 | B **sin** | ClusterIP | 1 | 0 / 0 | vacío | `deny … world, match none` | falla (exit 2) | `000` — *artefacto de lane* |
| 5 | B **sin** | endpoint | 1 | 0 / 0 | **vacío** | DNS `allow L3-L4`; SYN a :443 `deny … world, match none` | **resuelve** | **timeout 10 s (000)** ← *firma de prod* |
| 6 | A **con** | endpoint | **0** | **+14 / +14** (abs 20/20) | **LLENO**: `example.com.`, `example.org.`, `example.net.` + IPs | `redirect` → query servida | resuelve | **200** |
| 8 | B **sin** | endpoint | **0** | 0 / 0 | vacío | DNS allow; SYN a :443 `deny` | resuelve | timeout 10 s (`000`, deny) |
| 9 | A **con** | endpoint | 1 (vuelta) | 0 / 0 | vacío | `redirect` | falla (exit 2) | `000` |

Filas 2 y 4 = lo que el skill ya documenta: en el nodo k3d un flujo a **ClusterIP** se evalúa como
`world, match none`, así que cualquier conclusión sobre una regla con peer ClusterIP es inválida acá.
Por eso las filas honestas son las de `dns=endpoint` (3, 5, 6, 8, 9).

## 4. ¿El redirect llena el caché o muere en el hand-off?

**Con `rules.dns` (el "fix" que la doctrina pide) y el nodo como viene (`src_valid_mark=1`): muere en el
hand-off.** Todo lo de arriba del hand-off está sano y medido:

- `cilium-dbg bpf policy get <epid>` → entrada `Allow Egress … 53/UDP`, columna **`PROXY PORT 37591`**
  (también en `53/TCP`), y `cilium-dbg policy get <epid>` muestra la regla DNS con `matchPattern: "*"`.
- `cilium-dbg status --verbose` → `Proxy Status: OK, ip 10.0.0.113, 2 redirects active on ports 10000-20000`
  + tabla `cilium-dns-egress  <epid>:egress:UDP:53 -> 37591`.
- `cilium_policy_missing_proxy_redirects = 0`.
- El agente sí tiene el proxy escuchando: `ss -lntup` en el netns del nodo →
  `udp 127.0.0.1:37591 cilium-agent` y `tcp 127.0.0.1:37591`, con la cadena mangle
  `-p udp -m mark --mark 0xd7920200 -j TPROXY --on-port 37591 --on-ip 127.0.0.1 --tproxy-mark 0x200`.
- El veredicto del datapath es `action redirect, match L3-L4` — el paquete **se va** al proxy.
- Y sin embargo: `policy_l7_total{proxy_type="fqdn",rule=received}=0`, `fqdn cache list` vacío, y el
  cliente **ni siquiera resuelve** (timeout ~4.76 s). No hay drops de Cilium (`cilium_drop_count_total`
  no se mueve para ese flujo) ni eventos en `monitor --type trace` para el flujo redirigido: la pérdida
  es silenciosa, entre el redirect y el socket del proxy.

**El trigger queda aislado por A/B de una sola variable, en las dos direcciones**
(nodo descartable, netns del nodo, `experiment-handoff-ab.sh` + filas 3/6/9):

| `net.ipv4.conf.all.src_valid_mark` | `rules.dns` | resultado |
| --- | --- | --- |
| `1` (valor del nodo en este lane) | sí | DNS muerto, `received=0`, caché vacío |
| `0` | sí | **caché lleno, `received/forwarded` suben, `curl` 200** |
| `1` (vuelta) | sí | DNS muerto otra vez, `received=0` |

Con `rules.dns` **y** `src_valid_mark=0` el caché se llena con las IPs reales
(`example.com. → 104.20.23.154,172.66.147.243`) y la conexión `:443` pasa (HTTP 200), es decir: el
`toFQDNs` funciona de punta a punta en este Cilium 1.20.4 cuando el hand-off sobrevive.

Nota de etiqueta del contador (importa para la alerta de prod): el contador que se mueve es
`cilium_policy_l7_total{proxy_type="fqdn", rule="received"}` — no existe un `proxy_type="dns"` en esta
versión. Es decir, la lectura de prod (`selectors=32, received=0`) **sí** es la señal correcta de
"el proxy no vio nada"; no es un contador mal etiquetado.

### Lo que NO queda probado

- **El sitio exacto del drop.** El A/B prueba que el `sysctl` es el interruptor, no que el mecanismo sea
  `fib_validate_source` → martian: `in_martian_src` (`/proc/net/stat/rt_cache`) **no se movió** en
  ninguna de las dos patas (0x194 antes y después, con y sin el cambio). La atribución al mecanismo del
  TIL `docs/til/2026-11-06-transparent-socket-mark-clobber.md` es inferencia, **no medición** de este repro.
- **El valor de `src_valid_mark` en prod.** No se tocó el clúster vivo (fuera de scope, prohibido). El
  host de este workstation sí lo tiene en `1` (`/proc/sys/net/ipv4/conf/all/src_valid_mark=1`,
  `tailscaled` contiene el string), que es el mismo escritor documentado en el TIL, pero eso **no** es
  una medición del nodo de prod.
- **La guarda estrecha que arreglaría el camino DNS.** Se probó la guarda del TIL para el caso Gateway
  (`iptables -t mangle -I CILIUM_PRE_mangle 1 -m mark --mark 0x0f00/0x0f00 -j RETURN`): **no** arregla
  este flujo, consistente con que el mark del redirect DNS es `0xd7920200` (`& 0xf00 = 0x200`), no un
  mark de identidad. Para este camino hace falta diseñar/medir otra guarda (T3), no reusar esa.
- El A/B de `sysctl` **no se pudo hacer desde el pod del agente** (`/proc/sys` es read-only ahí:
  `sysctl: setting key …, ignoring: Read-only file system`); se hizo con `kubectl debug node/…`
  (`alpine` + `--profile=sysadmin`), y el valor se **restauró a `1`** al terminar (verificado).

## 5. Límites del lane (lo que este repro no puede afirmar)

- **Egress externo SÍ funciona en este lane**: sin CNP, `curl https://example.com` = 200 y
  `example.net` = 200. El blackhole de las filas 5/8 es política, no conectividad.
- **IPv6**: `curl -6` no tiene ruta/resolver en el lane (single-node k3d, sin IPv6 de mundo) — `000`,
  `Could not resolve host` o `exit 6` en todas las filas. No aporta señal.
- **ClusterIP**: ver filas 2/4 (artefacto conocido, `world/match none`).
- **Residuo de `ipcache` entre escenarios**: `cilium-dbg fqdn cache clean` vacía el caché pero la
  identidad `fqdn:*` sigue mapeada en `ipcache` (`cilium_fqdn_gc_deletions_total=0`). La fila 7 de la
  primera pasada dio `allow` + 200 con el caché vacío por esa razón y fue **descartada**; la fila 8 es
  la misma prueba hecha con el agente reiniciado (`rollout restart ds/cilium`) y es la válida.
- `cilium status --brief` no existe en cilium-cli 0.19.7 (`unknown flag: --brief`); se usó
  `cilium-dbg status` dentro del agente.
- No se corrió `cilium connectivity test` ni `cilium-dbg preflight validate-cnp` (el lane es repro
  sintético, no validación de slice; y el binary `cilium-dbg` no tiene pin de mise).

## 6. Respuesta corta a S1

> "ver si el caché se fixea o no se llena"

- **Sólo agregando `rules.dns`: NO se llena** en este lane con el nodo como viene. El redirect queda
  programado y el proxy escuchando, pero el query **muere en el hand-off** (recibidos = 0, caché vacío)
  y encima se lleva puesta la resolución DNS completa del workload (peor que el control sin `rules.dns`).
- **El caché sí se llena** cuando además `net.ipv4.conf.all.src_valid_mark = 0`: `received/forwarded`
  suben, el caché queda con `example.com./example.org.` + IPs, y el `curl :443` devuelve 200.
- Sin `rules.dns` el caché nunca se llena (selectores cargados, `world` en `:443` denegado ⇒ timeout):
  la firma exacta de prod (`DNS resuelve, la conexión se cae`).

## 7. Índice de evidencia cruda (`raw/`)

| archivo | qué contiene |
| --- | --- |
| `1-baseline-no-cnp-clusterip.log` | baseline sin CNP (todo permitido, caché vacío, `selectors=0`) |
| `2-with-dns-rules-clusterip.log`, `4-without-dns-rules-clusterip.log` | artefacto ClusterIP (`deny world, match none`) |
| `3-with-dns-rules-endpoint.log` | **A** con nodo de fábrica (`sVM=1`): redirect + `received=0` + caché vacío + DNS muerto |
| `5-without-dns-rules-endpoint.log` | **B** con `sVM=1`: firma de prod (resuelve, SYN denegado, timeout 10 s) |
| `6-with-dns-rules-endpoint-svm0.log` | **A** con `sVM=0`: caché lleno, `+14/+14`, curl 200 |
| `8-without-dns-rules-endpoint-svm0-clean.log` | **B** con `sVM=0` y agente reiniciado: sigue denegado (`rules.dns` es necesario) |
| `9-with-dns-rules-endpoint-svm1-reverse.log` | vuelta a `sVM=1`: vuelve a morir (causalidad, no orden) |
| `diag-handoff.log` | `status --verbose` (redirects activos), `bpf policy get` (PROXY PORT 37591), `ss -lntup` (127.0.0.1:37591), `policy get`, métricas de proxy, `monitor --type drop` |
| `diag-trace.log` | `monitor --type trace` del flujo redirigido (sin eventos de drop) + contadores de drop |
| `experiment-handoff-ab.log` | A/B/guarda intentados; `sysctl` read-only desde el pod del agente |
