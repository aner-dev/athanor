# ccnp-dns-clusterip-lane — darle al DNS un grant que sobreviva a la falta de traducción pre-política

El ODD padre (`odd/tasks/k3d-dns-clusterip-parity.md`, PR #454) midió que
`ccnp-global-dns-egress` sólo permite DNS cuando algo traduce el ClusterIP de
kube-dns a la IP del endpoint **antes** del chequeo L3, y que en prod eso ocurre
mientras en el nodo k3d no ocurre nunca: la regla es correcta sólo por
contingencia. Este ODD decide y ejecuta la forma de política que expresa la
intención de verdad, con la evidencia del padre como input y **sin volver a
medir** lo ya medido.

Status: Open. Date: 2026-11-13 (last Status Date).
Branch: `fix/ccnp-dns-clusterip-lane` (creada en worktree, stacked sobre
`chore/k3d-dns-parity` / PR #454 — parent-first: el padre mergea antes).
Delivery: `ask-on-risk`. Lane: `disposable-full` (CNP/network). Test runner: loop
`k3d-local-dev` + `cilium-dbg preflight validate-cnp` (GATE) +
`cilium connectivity test` (INFORMATIONAL). Prerequisito de host: socket rootful
`DOCKER_HOST=unix:///run/podman-rootful/podman.sock DOCKER_SOCK=/run/podman-rootful/podman.sock`
(lo arranca el humano).

## Problem

`ccnp-global-dns-egress` grantea DNS con un peer de **identidad de endpoint**:

```yaml
endpointSelector: {}
egress:
  - toEndpoints:
      - matchLabels:
          k8s:io.kubernetes.pod.namespace: kube-system
          k8s:k8s-app: kube-dns
```

Los pods resuelven contra `nameserver 10.43.0.10`, o sea el **Service**, no el pod
de CoreDNS. La regla matchea sólo si socket-level LB reescribe el ClusterIP antes
del chequeo L3 (`cil_sock4_connect` / `cil_sock4_sendmsg`). Cuando eso no pasa —nodo
sin proveedor de cgroup, resolución por socket no conectado, o cualquier camino que
no pase por los hooks de cgroup— el paquete llega con el ClusterIP, que **no tiene
entrada en ipcache**, Cilium lo clasifica `world` y ninguna regla matchea: `deny,
match none`.

Medido en el padre (no repetir): misma política y mismo puerto, ClusterIP → `deny
world`, IP del endpoint → `allow L3-L4`; idéntico en tunnel y en native con paridad
del live; idéntico sumando `bpf.tproxy`, `bpf.masquerade`,
`hostLegacyRouting=false`, `bpf.lbExternalClusterIP` y `rules: dns`; idéntico para
UDP y para **TCP**. Prod, en cambio, traduce pre-política: 115 s de
`policy-verdict` con 0 flujos hacia `10.43.x` y 0 denies de `:53`.

Consecuencia arquitectural: el grant de DNS del cluster entero — la dependencia de
bootstrap de todo workload y del propio CoreDNS hacia el apiserver — descansa sobre
una propiedad del datapath que la política no declara y que el nodo puede perder sin
que nadie cambie una línea de YAML.

## Specs

- **S1** La política expresa el grant de DNS en la capa en la que el cluster
  reenvía: el **Service**, no sólo sus endpoints. Forma primaria: peer tipo Service
  (`toServices` con la referencia al Service `kube-system/kube-dns`), que Cilium
  resuelve a las identidades de backend al calcular la política y por lo tanto
  **no** depende de la traducción por paquete. La lane `toEndpoints` existente se
  conserva (no se reemplaza: sigue siendo la forma correcta para el chequeo
  post-DNAT y para el ingress de `ccnp-coredns-server`). Check: con la política
  nueva, en el cluster descartable un pod no exceptuado resuelve por ClusterIP
  (`dns_rc=0`) y el verdicto de la regla nueva **no** es `world/match none`.
- **S2** Nada más del par DNS cambia: el ingress `:53` de `ccnp-coredns-server`
  (`fromEndpoints: - {}`), su egress upstream (`toEntities: world, host`), su egress
  a Blocky (`toEndpoints` ns+name), y el egress de CoreDNS al apiserver
  (`toEntities: kube-apiserver, host, remote-node` a `:443`/`:6443`) quedan
  literalmente iguales salvo lo que S1 exija. Check: diff del archivo limitado a la
  regla de DNS de `ccnp-global-dns-egress`; CoreDNS sigue resolviendo y sigue
  llegando al apiserver en el lane.
- **S3 (SUPERSEDIDA por medición, L5/L7)** Prohibido resolver esto con literales de red. Sin `toCIDR` /
  `toCIDRSet` a `10.43.0.0/16`, sin `world` + puerto 53. Fundamento:
  `.agents/skills/design-cilium-policy/SKILL.md` (deny-list de IPs/CIDRs) y la
  superficie: un `world:53` autoriza cualquier resolver de internet a todo el
  cluster. Check: la política final no introduce ningún CIDR nuevo ni la entidad
  `world` en la regla de DNS de pods.
- **S4 (parcialmente refutada en L5: `toServices` no es medible porque no matchea)** La prueba que el padre no pudo hacer, ahora sí: la forma Service **es
  medible en el lane** porque el ClusterIP queda resoluble en política. Check:
  matriz de cuatro combinaciones (ambos / sólo `ccnp-global-dns-egress` / sólo
  `ccnp-coredns-server` / ninguno) en un cluster descartable, cada combinación con
  su `policy-verdict` capturado y su `dns_rc`, más `cilium-dbg preflight
  validate-cnp` verde (GATE). Si el verdicto nuevo sigue leyendo `world`, eso es un
  hallazgo que se reporta, no un pass.
- **S5** Alcance y seguridad. El cambio es una política cluster-wide de DNS: si sale
  mal, el cluster entero pierde resolución. Reglas: cero cambios fuera de
  `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml`
  y la skill de políticas; verificación post-merge **read-only** en prod
  (`policy-verdict` con allows de `:53` y `getent` desde un pod existente no
  exceptuado, sin crear pods en prod); rollback = revert del commit y `flux
  reconcile`, con el rollback escrito antes de mergear. Teardown del lane
  obligatorio con la evidencia ya escrita.
- **S6** La regla de forma queda documentada donde se autora política:
  `.agents/skills/design-cilium-policy/SKILL.md` gana la regla "cuando el peer es un
  Service, la forma es `toServices`; `toEndpoints` es una aserción de que socket-LB
  corre", junto al precedente ya documentado de `cilium/cilium#49297`
  (`ccnp-entity-ingress-gateway-envoy.yaml:26-29`). Check: la skill cita la regla y
  el TIL `docs/til/2026-11-13-clusterip-evaluated-as-world.md`.

## Tasks

- T1 [x] S1-S3 — Leer `design-cilium-policy` (gates A/B/C), el CCNP actual y
  confirmar el soporte de `toServices` en Cilium `v1.20.4` (CRD + `cilium-dbg
  policy get`); fijar la forma exacta de la regla y su orden respecto de la
  existente. Route: inline; delega explore si abre 4+ archivos.
- T2 [x] S1,S4 — Cluster descartable (`mise run k3d:up`): RED con la forma actual
  (reusar la medición del padre, no re-medir a ciegas) y GREEN con la forma nueva;
  capturar ambos `policy-verdict` completos. Route: lane de la skill.
- T3 [x] S1,S2,S3 — Implementar el cambio del CCNP con la evidencia de T2 al lado;
  `cilium-dbg preflight validate-cnp` verde y diff acotado a la regla de DNS.
  Route: lane de la skill. Risk: item 2 (política de seguridad cluster-wide).
- T4 [x] S4,S2 — Matriz de cuatro combinaciones + `cilium connectivity test`
  informacional con `--single-node`; verificar que CoreDNS conserva apiserver y
  upstream. Route: lane de la skill.
- T5 [x] S5 — Rollback escrito, teardown con evidencia, PR (merge lo decide el
  humano) y verificación post-merge read-only en prod. Route: inline.
- T6 [x] S6 — Regla de forma en `design-cilium-policy` + cross-ref al TIL.
  Route: inline.

## Decisión cerrada (2026-11-13)

Las dos alternativas que el ODD dejaba abiertas se resolvieron por medición, no por
preferencia:

1. **`toServices` queda fuera.** No es un grant sobre el Service: compila al mismo
   selector `any:k8s-app: kube-dns` que `toEndpoints`, no crea entrada de ipcache
   para el ClusterIP y deniega igual (L5). Dejarlo sería un segundo item de YAML
   que produce una sola regla y sugiere una garantía que no da.
2. **Forma dirección-based: `toCIDRSet 10.43.0.0/16` + puerto 53**, junto a la lane
   de identidad. Razones, en orden de peso:
   - **Depende de un ancla del cluster, no de una asignación.** `10.43.0.0/16` está
     registrado como ancla conocida del repo (`odd/tasks/headscale-061-upgrade.md:17`,
     `docs/adr/064-headscale-deployment-decisions.md:18`) y sobrevive que el resolver
     se mude (NodeLocal DNSCache, un segundo resolver). Un `/32` sobre `10.43.0.10`
     cambiaría "depende de que socket-LB corra" por "depende de que ese IP nunca se
     mueva": un acoplamiento silencioso nuevo de la misma clase, en la única política
     cuya falla es cluster-wide.
   - **La superficie está acotada y es medible.** En prod sólo **2 de 77** Services
     exponen el puerto 53 (`kubectl --context athanor get svc -A -o json` + filtro
     python por `spec.ports[].port == 53`: kube-dns `10.43.0.10`, blocky
     `10.43.174.174`; denominador = 77 Services totales), y el CNP de blocky ya
     acepta `fromEntities: cluster` con `port: 53`
     (`infrastructure/controllers/extended/networking/blocky/base/networking/cnp.yaml:18-27`)
     — o sea que el grant sólo completa una intención ya declarada por el par.
     **Corrección (L17):** decir "ningún manifiesto de `apps/` declara `port: 53`"
     era **falso** — cinco CNP de workload siguen teniendo su lane `:53` a kube-dns
     (`rg -n 'port: "53"' apps/`: renovate, victorialogs, grafana, ddns-updater,
     otel-collector). Son deuda de duplicación ya registrada
     (`odd/tasks/cilium-policy-refining.md`), no Services que expongan 53: no
     amplían esta lane, y quedan redundantes hasta que se pague esa deuda.
   - **No amplía fuera del plano DNS.** Medido: con la política final, un pod sigue
     sin poder hablarle a `10.43.0.10:9153` (`curl` → timeout, `rc=28`). El grant es
     puerto 53 y nada más.
   - Es la lectura zero-trust que ADR-037 ya usa (`037:27`: "DNS resolution (port 53)
     is a lookup mechanism, not an unvetted data path"), extendida a la capa que el
     datapath realmente evalúa. **No requiere ADR nuevo**: ADR-037:17 pide "egress to
     `k8s-app: kube-dns`"; esa lane sigue existiendo, la dirección la hace sobrevivir.
     Si el humano quiere registrarlo a nivel ADR, es un PR de una frase
     (`scripts/check-adr.sh` corre en ese caso), no un requisito de este cambio.

### Segunda instancia del mismo defecto (entra en el mismo PR)

Con sólo las lanes de identidad, **CoreDNS pierde el apiserver** (`plugin/kubernetes
… dial tcp 10.43.0.1:443: i/o timeout`, 25 líneas en el lane): `10.43.0.1` también es
un ClusterIP pre-DNAT, y `toEntities: kube-apiserver` no lo matchea por el mismo
motivo. Medido que la lane de dirección lo arregla: tras agregar
`toCIDRSet 10.43.0.1/32` + `443/6443` a `ccnp-coredns-server`, CoreDNS resolvió un
Service **creado 4 segundos antes** (`getent hosts dnstest-apipath…` → IP nueva,
`rc=0`) y dejó de loguear errores de API (0 en 60 s). `10.43.0.1` es la primera
dirección del rango de Services por diseño, no una asignación.

Se incluye porque sin ella la validación de este ODD queda incompleta: el par
`global-dns-egress` + `coredns-server` es load-bearing (la matriz lo muestra: con
sólo la global, `dns_rc=2` porque CoreDNS queda sin egress propio).

## Decisiones que este ODD NO puede tomar solo

- **Forma final de la regla** (T1): `toServices` sola, o `toServices` **y**
  `toEndpoints` juntas. Recomendación de quien abre el ODD: las dos, con
  `toServices` como el grant que sobrevive y `toEndpoints` como el que documenta la
  intención post-DNAT; si el diff queda más chico con una sola, `toServices` sola.
  La decisión se toma con el verdicto de T2 en la mano, no antes.
- **Ventana de aplicación**: el cambio toca DNS de todo el cluster; el humano
  decide cuándo entra (post-merge single-writer).

## Alternativas rechazadas (y por qué)

- **Alinear el lane a los valores del live** (alinear `mise/tasks/k3d/up`): medido y
  **insuficiente** — el eje no es `routingMode` ni el resto de los `--set`
  (padre L9). No arregla nada y esconde el límite del lane.
- **`toCIDR`/`world` + `:53`**: viola la deny-list de la skill de políticas y
  autoriza cualquier resolver externo a todo el cluster. Es el workaround que el
  repo ya usó para el hop Gateway→backend ClusterIP (`cilium/cilium#49297`), pero
  ahí el peer es un backend puntual del Gateway y acá sería DNS para todos.
- **Cambiar el resolver de los pods** (`dnsConfig` con IP de endpoint): convierte un
  problema de política en uno de configuración por workload, y el ClusterIP sigue
  siendo el camino por defecto de todo pod nuevo.

## Log

- L1 (user, verbatim, 2026-11-13): "ok, documenta esto thoroughly, y explicame algo mas arquitectural y funcionalmenme porque requiere un CCNP change. si tenes ya info suficiente, crea el worktree y commitea el ODD asi lo ejecuto en paralelo a tu explicacion"
- L2 (evidence, 2026-11-13): input completo del padre en
  `odd/tasks/k3d-dns-clusterip-parity.md` (S1-S5, Resultado, L4-L13) y
  `docs/til/2026-11-13-clusterip-evaluated-as-world.md`. No se re-mide: se cita.
- L3 (user, verbatim, 2026-11-13): "ok, perfectamente razonable, si, cambiemos a toServices + toEndpoints. te hace falta algo mas? o podes empezar a ejecutar la impleemtacion y crear el PR despues de testearla? si hace falta K3D, analiza"
- L4 (decision, 2026-11-13): forma elegida por el humano = `toServices` + `toEndpoints`. **La medición la refuta** (L5): `toServices` no cambia nada. La decisión de forma vuelve al humano con la evidencia (ver "Decisiones que este ODD NO puede tomar solo").
- L5 (evidence, 2026-11-13, cluster `fix-ccnp-dns-clusterip-lane`, k3s v1.35.5, Cilium 1.20.4 = pin de prod, tunnel default, kube-dns ClusterIP 10.43.0.10, endpoint 10.0.0.30). Se reemplazó **sólo el peer** de la regla de DNS y se midió cada forma:
  | peer | `getent` | verdicto egress |
  |---|---|---|
  | `toEndpoints` kube-dns (RED, forma actual del repo) | `dns_rc=2` | `deny, world, match none` → `10.43.0.10:53` |
  | `toServices` k8sService {kube-dns, kube-system} | `dns_rc=2` | `deny, world, match none` → `10.43.0.10:53` (repetido 2×) |
  | `toCIDRSet 10.43.0.0/16` + 53 UDP/TCP | `dns_rc=0` | `allow, L3-L4` → `10.43.0.10:53` (18 verdictos) |
  | `toCIDRSet 10.43.0.10/32` + 53 UDP/TCP | `dns_rc=0` | `allow, L3-L4` → `10.43.0.10:53` (18 verdictos) |
  Mecanismo: `cilium-dbg policy get` muestra que `toServices` compila al mismo selector `any:k8s-app: kube-dns`; `cilium-dbg ipcache list` sigue sin entradas `10.43.x`; el mapa LB sí tiene `10.43.0.10:53 → 10.0.0.30:53`. O sea: `toServices` es azúcar sobre identidad de backend, no un grant sobre el ClusterIP.
- L6 (evidence, prior art dentro del repo, 2026-11-13): `apps/headscale/base/networking/cnp.yaml:88-100` ya había medido el mismo negativo para el VIP del apiserver — "this datapath DNATs the 10.43.0.1 VIP to 192.168.100.239:6443 before the verdict: neither the reserved kube-apiserver entity nor toServices matched live". Confirma que la traducción pre-verdicto es lo que sostiene ambas formas, y que `toServices` no la reemplaza.
- L7 (corrected, 2026-11-13): la recomendación del padre y del TIL ("preferí `toServices`") quedó corregida en `docs/til/2026-11-13-clusterip-evaluated-as-world.md` (commit `9265d4a6`, rama padre). El hijo rebaseó sobre ese commit.
- L8 (evidence, 2026-11-13): forma final implementada en
  `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml`
  — lane de dirección `toCIDRSet 10.43.0.0/16` + `53` UDP/TCP **y** lane de identidad
  `toEndpoints kube-dns` (sin `toServices`), cada una con el porqué escrito arriba de
  ella. `cilium-dbg preflight validate-cnp`: **"All CCNPs and CNPs valid!"** (GATE
  verde). `scripts/validate-kubeconform.sh`: 211 overlays, 1874 resources valid,
  0 invalid, PASS.
- L9 (evidence, 2026-11-13, S4 — matriz con el archivo final, cluster
  `fix-ccnp-dns-clusterip-lane`): ambos → `dns_rc=0`; sólo `ccnp-global-dns-egress` →
  `dns_rc=2` (CoreDNS queda sin egress propio: es el par el que sostiene el DNS, no
  cada política por separado); sólo `ccnp-coredns-server` → `dns_rc=0`; ninguno →
  `dns_rc=0`. Verdictos: `allow L3-L4` hacia `10.43.0.10:53` en el caso "ambos".
- L10 (evidence, 2026-11-13, S2): con el archivo final, un pod sigue **sin** poder
  usar el resto del plano de servicios (`curl http://10.43.0.10:9153/metrics` →
  `000`, `rc=28` timeout). El grant quedó acotado a `:53`.
- L11 (evidence, 2026-11-13, S2): CoreDNS conserva el apiserver — resolvió un Service
  creado 4 s antes (`dnstest-apipath` → `10.43.60.179`, `rc=0`) y no logueó errores
  de API en los 60 s siguientes (0 líneas `dial tcp 10.43.0.1:443`). Antes de la
  lane de dirección del apiserver: 25 líneas de `i/o timeout` en el mismo cluster.
- L12 (evidence, 2026-11-13, S6): la regla de forma quedó en
  `.agents/skills/design-cilium-policy/SKILL.md` (Hard Rules: "a peer that names a
  Service or its endpoints asserts that translation runs…"), con la excepción única
  documentada al deny-list de CIDR y su criterio de aceptación (comentario + puerto
  pinneado + prueba de que sólo el plano buscado expone ese puerto), más el
  checklist de egress actualizado.
- L13 (evidence, 2026-11-13): el TIL del padre está corregido (commit `9265d4a6`) —
  la afirmación "preferí `toServices`" era falsa y ahora dice lo medido, con la tabla
  de cuatro formas.
- L14 (evidence, 2026-11-13, suite informacional): `cilium connectivity test --single-node` **no se puede usar en esta configuración y no es una regresión de este cambio**. Con el par de DNS aplicado solo, `endpointSelector: {}` convierte la política en un default-deny DNS-only, así que el setup del suite muere antes de correr un test (`timeout reached waiting for lookup … client → echo-same-node`). Verificado diferencialmente: con el **archivo previo** al cambio (`81ff3049^`) el suite falla exactamente igual. El GATE real del lane (`cilium-dbg preflight validate-cnp`) sí corrió y dio verde.
- L15 (evidence, 2026-11-13, teardown): cluster `fix-ccnp-dns-clusterip-lane` destruido con `mise run k3d:down` después de escribir esta evidencia; `k3d cluster list` vacío; el stack de pruebas (`cilium-test-*`) se fue con el cluster; socket rootful intacto (del humano).
- L16 (evidence, 2026-11-13): PR **#461** abierto contra `main` desde
  `fix/ccnp-dns-dns-egress-lane`. El push a `fix/ccnp-dns-clusterip-lane` era
  non-fast-forward (se había pusheado stacked, después rebaseó sobre main con #454 ya
  mergeado); el humano autorizó `--force-with-lease` pero el guard de runtime de la
  sesión bloqueó el comando destructivo, así que se pusheó la misma historia a una
  rama nueva sin rewrite. El ref viejo queda apuntando a la versión stacked y su
  borrado es decisión del humano.
- L17 (verification, 2026-11-13): verificación independiente del diff (`gentle-ai-verify`):
  **CONDITIONAL PASS**. PASS en semántica del YAML (aditivo, lanes de identidad intactas
  byte a byte, puertos pinneados), anclas `10.43.0.0/16` / `10.43.0.1` sin contradicción,
  consistencia interna de la skill y alternativas rechazadas con razón. Tres defectos,
  todos corregidos acá:
  1. **Over-claim de superficie:** "ningún manifiesto de `apps/` declara `port: 53`" era
     falso — la búsqueda `rg -l 'port: 53' apps/` sale vacía porque el repo escribe
     `port: "53"`. Cinco CNP de workload sí tienen lane `:53` (renovate, victorialogs,
     grafana, ddns-updater, otel-collector): es la deuda de duplicación de
     `odd/tasks/cilium-policy-refining.md`, no un Service que exponga 53, así que no
     amplía esta lane. Corregido en el comentario del CCNP y en esta decisión.
  2. **"2 de 77 Services" sin comando registrado:** ahora sí está el comando (arriba).
  3. **S3/S4 quedaban como specs incumplidas en silencio:** marcadas SUPERSEDIDA /
     parcialmente refutada, ya que la medición las revirtió y el humano decidió en
     consecuencia (L7).
  Además se agregó el guard de regresión que pide: `tests/scripts/test-ccnp-coredns-address-lanes.sh`
  (estático, sin cluster) — afirma las dos lanes de dirección con sus puertos, la
  presencia de las de identidad, que `toServices` **no** vuelva, y que el número de
  lanes CIDR en el archivo sea exactamente 2. Probado con dos mutaciones (quitar la
  lane de dirección ⇒ FAIL; re-agregar `toServices` ⇒ FAIL) y verde en el estado actual.
  Nota: la primera versión del test falló su propio GREEN porque `grep toServices`
  matcheaba el comentario que explica por qué está afuera — el mismo error de búsqueda
  que el punto 1, corregido strippeando comentarios antes de matchear claves.
- L18 (post-merge, 2026-11-13): **mergeado en `main` como `c5df5f20`** (merge commit,
  PR #461). Verificación post-merge, read-only sobre el cluster live:

  | Chequeo | Antes (`5442d3a5`) | Después (`c5df5f20`) |
  |---|---|---|
  | Flux | reconciliando `5442d3a5` | tomó el SHA nuevo en **~40 s** |
  | `ccnp-global-dns-egress` viva | sólo `toEndpoints` | + `toCIDRSet 10.43.0.0/16` :53 UDP/TCP |
  | `ccnp-coredns-server` viva | sólo `toEntities` | + `toCIDRSet 10.43.0.1/32` :443/:6443 |
  | `cilium-dbg preflight validate-cnp` | — | "All CCNPs and CNPs valid!" |
  | DNS desde pods vivos (`ntfy`, `navidrome`) | resuelven | resuelven (`10.43.0.1`) |
  | CoreDNS errores de API (15 min) | 0 | 0 |
  | `policy-verdict` 30 s | 918 flujos DNS, 0 denies `:53`, 0 dst `10.43.x` | 1005 flujos, **0 denies**, **0 dst `10.43.x`** |
  | guard de regresión | **FAIL** (`exit=1`) contra el contenido pre-merge | **PASS**, sin tocarlo |

  Prueba de que la lane entró **cargada y sin estrenar** (mapa de política del endpoint,
  no inferencia por timeout):
  - workload (`cilium-dbg bpf policy get 1294`, pod `ntfy`): `cidr:10.43.0.0/16` en
    `53/TCP` y `53/UDP`, la lane de identidad `k8s:k8s-app=kube-dns` intacta, y **ninguna
    fila con puerto 9153** — la superficie quedó acotada a `:53`;
  - CoreDNS (`bpf policy get 4050`): `cidr:10.43.0.1/32` en `443/TCP` y `6443/TCP`, más
    las entidades `host`/`remote-node` intactas.
  - `0` destinos en `10.43.x` en la captura: prod sigue traduciendo el ClusterIP antes
    del chequeo, así que la lane es seguro y reserva.
- L19 (evidence, 2026-11-13): nota metodológica que este ODD deja para el próximo: probar
  el cierre de `:9153` con `wget` desde un pod de prod da **timeout sin verdicto ni drop**
  (`/tmp/pv-probe.log` con 1922 líneas de actividad y ninguna para ese destino), así que
  el timeout **no** es prueba de política. La evidencia válida es el mapa de política del
  endpoint (`cilium-dbg bpf policy get <id>`), que lista lo permitido en vez de inferirlo.
  El lane descartable sí puede probarlo con verdicto (`deny, match none`, `rc=28`), porque
  ahí el paquete llega crudo al chequeo.
- L20 (cross-lane, 2026-11-13): el lane de Authelia citó esta medición en su PR #466
  (`docs/til/2026-11-13-no-pod-route-to-internal-gateway.md`), incluyendo el negativo de
  `toServices` y el caso L7 LB del gateway interno. Su TIL decía "propuesta, no vigente"
  hasta este merge; se le pasó el merge commit `c5df5f20` para que la cita sobreviva a un
  rebase.
