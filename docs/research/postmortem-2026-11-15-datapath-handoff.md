# Postmortem — el hand-off pod→proxy L7: dos caídas de DNS, una del ingress, y tres experimentos que no eran el fix (2026-11-13 → 2026-11-15)

Documento de racionalización. No es un registro de lo que salió bien: es el
inventario de lo que se midió, lo que se falsificó, lo que costó, y el espacio de
soluciones con sus condiciones. Los datos viven en los ODDs
(`odd/tasks/pod-gateway-vip.md` L6-L13, `odd/tasks/fqdn-egress-recovery.md`
INCIDENT, `odd/tasks/forgejo-oidc-discovery.md`) y en los PRs citados acá.

## 1. Resumen para el que tiene 60 segundos

Un pod **no puede hablar con ningún servicio del gateway** (`*.athanor.local`).
El tráfico del pod llega a la redirección del kernel — se marca, la regla TPROXY
dispara, el listener de Envoy existe y escucha — y **muere ahí**: el flujo no
completa el hand-off (sin RST, sin `downstream_cx_total`, con la política
permitiendo). **La causa exacta está abierta**; ver §8: la atribución original a un
listener sin `IP_TRANSPARENT` quedó **refutada**.

Consecuencia que se descubrió por las malas: **cualquier cosa que enganche un
proxy L7 rompe el tráfico que antes funcionaba sin proxy**. El DNS funcionaba
justamente porque no estaba proxeado; al engancharle el proxy DNS
(`rules.dns`), el DNS se cayó cluster-wide en menos de un minuto.

Lo único que hoy funciona es **no pasar por el proxy**: clientes in-cluster usan
**ClusterIP**. Todo lo demás (OIDC nativo de Forgejo, `toFQDNs`, VIPs desde pods)
está bloqueado por el mismo defecto, sin valor de Cilium que lo arregle.

## 2. Impacto

| Momento | Qué se cayó | Duración aprox. | Cómo se restauró |
|---|---|---|---|
| `#510` (`rules.dns`) | **DNS de pods, cluster-wide** (`getent` rc=2 en 3 namespaces; el host seguía resolviendo) | ~5 min hasta la primera mitigación; volvió a caer por re-aplicación | CCNP re-aplicado desde `059f83f5^`; después revert `#514` |
| `#510` ciclo 2 | DNS otra vez, + **source de Flux Not Ready** (no resolvía `forgejo-forgejo-ssh.svc` ni `ghcr.io`) | ~10 min | suspender `layer-02`, arreglar el objeto vivo, esperar que el source avance, reanudar |
| `#505` (`enable-bpf-tproxy`) | **Ingress completo**: `forgejo`, `authelia`, `grafana` en `000`; DNS caído otra vez. **Atribución corregida el 2026-11-16: NO fue ese valor** — ver nota al pie del timeline | ~15 min | `rollout restart ds/cilium-envoy` + revert `#517` |
| Forgejo (concurrente) | `forgejo.athanor.local` **503**, HR `UpgradeFailed/Stalled`, sin rollback automático | ~2 h (con reintentos) | sacar el bloque `gitea.oauth` en vivo + `flux reconcile --reset`, después `#518` desde git |

## 3. Línea de tiempo (lo que cambió el rumbo)

1. **2026-11-13** — punto de partida: `cilium_fqdn_selectors=32` con
   `policy_l7_total{proxy_type="fqdn",rule="received"}=0`. El proxy FQDN no ve
   nada, con las políticas registradas. Se construyó observabilidad
   (`#439`) y el canario FQDN, apuntando a `forgejo.athanor.local`.
2. **2026-11-13 → 14** — el canario da timeout a 8 s mientras el host tarda
   **11 ms**. Primer hallazgo duro: no es el DNS ni la regla, es el **VIP**.
3. **#469** `socketLB.hostNamespaceOnly: false` → **no-op**: con
   `gatewayAPI.enabled: true` el chart hard-codea `bpf-lb-sock-hostns-only` y
   descarta el valor. (Y de paso corrompió el `extraConfig:` del archivo.)
4. **#487** la clave en `extraConfig` → **el release falla**: `mapping key
   already defined`. HR en upgrade fallido.
5. **#491** `postRenderers` → el ConfigMap sí cambia. Pero el agente
   **no reinicia**: el DaemonSet no tiene checksum del ConfigMap. Cuando se
   reinicia a mano: `Socket LB Coverage: Full`… y el síntoma **sigue**.
6. Medición decisiva: con la traza, el SYN del pod se decora `-> proxy port` y
   muere; los contadores del upstream de Envoy **no se mueven** (84→84).
7. `iptables -t mangle -L CILIUM_PRE_mangle -v`: la regla TPROXY **sí dispara**
   (delta 7 en la probe fallida, 0 con el control a `quay.io`).
8. `config_dump` del listener del gateway: `transparent=null`,
   `use_original_dst=null`. **Interpretación original, hoy refutada** (§8): esos
   campos los deja así todo listener generado por Cilium, y `IP_TRANSPARENT` lo
   aplica incondicionalmente el filtro `cilium.bpf_metadata` al crear el socket.
9. **#510** `rules.dns` en el CCNP de DNS → DNS caído cluster-wide en <1 min.
   `received` sigue en 0: el redirect existe y no entrega nada.
10. **#505** `enable-bpf-tproxy: true` — **atribución retirada el 2026-11-16**:
    ese PR (`aa57847b`) **sólo agregó un comentario**, no cambió ningún valor;
    `git diff --stat 0783341e..main -- helm-release.yaml` es **vacío** (main es
    byte a byte la base previa) y `bpf.tproxy: true` estaba **antes** del
    experimento. Verificado hoy: el ConfigMap vivo lleva `enable-bpf-tproxy:
    "true"`, el agente reporta `EnableBPFTProxy: true` (`cilium-dbg config --all`)
    y el ingress está **sano** (`forgejo` 200, `authelia` 200, `grafana` 200). O
    sea: **ese valor no tumba el ingress**, y la caída de esa ventana quedó sin
    causa atribuida — se correlacionó con el reconcile, no con la clave. Lección
    aplicada al revés de como la escribí: atribuir por correlación también me pasó
    a mí.
11. **#518** retira el bloque OIDC de Forgejo (tercera caída del forge por ese
    bloque) y el forge vuelve, ya desde git.

## 4. Causa raíz, en tres capas distintas

**(a) El defecto de fondo — pod→proxy L7 no completa.** Evidencia completa y
reproducible en `odd/tasks/pod-gateway-vip.md` L6-L12. Un pod llega hasta
`-> proxy port <n>`, la regla TPROXY lo captura, y el listener de Envoy — que
existe, escucha y responde a clientes del host — no tiene socket transparente.
**No es configuración nuestra**: los cuatro valores que se probaron (socket LB,
hostns-only, extraConfig, BPF TPROXY) mueven *cómo* se intenta el redirect, no
*si el listener acepta* el flujo. Está en el índice upstream como `#49962`, **cerrado como `not_planned`** el
2026-11-12 (un único comentario del bot por faltar la plantilla: sin diagnóstico de
maintainer y sin fix).

**(b) Una trampa de plataforma que hizo todo inmedible.** El DaemonSet de Cilium
**no lleva checksum del `cilium-config`**. Un cambio de config no reinicia el
agente: el proceso sigue con la config vieja y cualquier experimento parece "no
hacer nada". `kubectl rollout status` dice *successfully rolled out* aunque no
haya roleado nada. Dos de los tres intentos fueron invisibles por esto.

**(c) Un lazo de realimentación que convirtió un error en una caída larga.**
DNS roto ⇒ el source-controller de Flux no resuelve el ClusterIP del forge ni
`ghcr.io` ⇒ no puede fetchear main ⇒ re-aplica el **artefacto viejo**, que
contiene la política rota ⇒ DNS sigue roto. Se corta sólo suspendiendo la capa,
arreglando el objeto vivo, esperando que el **source** avance (necesita DNS) y
reanudando. Mismo lazo, otra cara: con Forgejo caído, su **frontend SSH** no
tiene backend, así que no se puede pushear el fix **ni** el source de Flux puede
clonar — huevo y gallina que sólo se rompe parcheando el HR en vivo primero.

## 5. Lo que se falsificó (no volver a intentarlo)

| Hipótesis | Cómo murió |
|---|---|
| "ningún pod alcanza `192.168.100.0/24`" | el IP LAN del nodo devuelve SYN-ACK desde un pod |
| "falta la entidad `ingress` en el CNP" | CNP temporal con `world`+`ingress`: el VIP sigue colgando |
| "el backend loopback es la causa" | el frontend `.241:2222` (backend **pod IP**) también cuelga; lo que cambia es qué frena: política, no datapath |
| "es un upstream stall de Envoy" | contadores del cluster de forgejo planos durante la probe |
| "el proxy FQDN no recibe por falta de `rules.dns`" | con `rules.dns` aplicado, `received` sigue en **0** y encima el DNS se cae |
| "`enable-bpf-tproxy` arregla el hand-off" | sigue roto con `EnableBPFTProxy: true` activo — **y el valor estaba activo desde antes**: no arregla ni rompe (corregido 2026-11-16) |
| "es la cobertura de socket LB" | con `Full`, el SYN ya se redirige… y muere igual |

## 6. Espacio de soluciones, con condiciones

Ordenadas por relación costo/beneficio. Ninguna es "otro valor".

**S1 — Convención: in-cluster usa ClusterIP, nunca un VIP.** Costo cero, efecto
inmediato, y es lo que el repo ya hace donde funciona (`RENOVATE_ENDPOINT`).
Riesgo: no resuelve `toFQDNs` ni el OIDC (no hay ClusterIP al que ir para
`auth.athanor.local` con TLS válido). Es la línea base, no la solución.

**S2 — Endpoint TLS in-cluster para el issuer.** La pieza que falta para OIDC:
un listener **dentro** del cluster que sirva `auth.athanor.local` con el
certificado wildcard (puede ser Authelia con TLS propio, o un proxy mínimo con
el cert), alcanzable por ClusterIP, y un `hostAlias` en el pod de Forgejo
apuntando al Service. Con eso el discovery y el token endpoint funcionan **con
el issuer correcto** y sin pasar por el VIP. Requiere: certificado (ya existe),
un Service in-cluster, lane de CNP forgejo→ese Service en 443, y probar el flujo
completo. **Es implementable por el operador, sin upstream.**

**S3 — Reporte upstream del hand-off.** Ya hay paquete verificado y parkeado
(`docs/research/cilium-gateway-l7-upstream-issue.draft.md`) y una fila en el
índice (`#49962`, cerrado `not_planned`). El defecto es de Cilium (el datapath
*intenta* redirigir y el flujo no completa), pero **la causa exacta sigue abierta**
(§8). Condición para desbloquear `toFQDNs` y los VIPs desde pods.

**S4 — Cerrar el gap del checksum del DaemonSet.** Antes de **cualquier** nuevo
experimento de config de Cilium: sin esto, todo es inmedible. Un postRenderer que
anote el hash del ConfigMap en el pod template.

**S5 — Regla de merge (ya adoptada).** Un cambio que engancha un proxy no se
mergea sin haber medido `received > 0` sobre ese proxy. Enganchar un hand-off
roto no "no arregla": rompe lo que funcionaba.

## 7. Criterios de verificación (lo que hay que ver, no lo que hay que creer)

Para **S2** (OIDC), en este orden y los cuatro desde el pod de Forgejo:
1. `curl -sk https://<service-clusterip>/.well-known/openid-configuration` → 200
   y `"issuer":"https://auth.athanor.local"` en el cuerpo.
2. `curl` al `token_endpoint` del documento → respuesta del endpoint (no 400, no
   timeout): es la prueba de que el flujo server-side completo pasa.
3. Un **login real** desde el navegador termina con sesión en Forgejo.
4. El init `configure-gitea` imprime la instalación del provider y el pod llega a
   `1/1 Ready` **con** el bloque `oauth` presente.

Para **S3** (upstream): un repro mínimo (un pod + un Gateway + un HTTPRoute)
donde el cliente del host recibe 200 y el cliente del pod recibe timeout, con el
contador TPROXY incrementando y `downstream_cx_total` plano. No usar
`transparent=null` como evidencia: es el valor normal de todo listener de Cilium.

## 8. Desconocidos declarados

- ~~Por qué Cilium genera el listener sin `transparent`~~ — **REFUTADO el
  2026-11-16** con evidencia de código y de nodo, por el lane del datapath
  (mediciones citadas literales, crédito suyo). Cilium **v1.20.4**, `cilium/proxy`
  según `go.mod:25`:
  - El listener del Gateway no declara transparencia: los literales están en
    `upstream:operator/pkg/model/translation/envoy_listener.go:309` (combinado) y
    `:438`/`:483`/`:515` (por puerto); el único socket option aplicado ahí es
    keepalive (`:244`). Los listeners L7 se construyen en
    `upstream:pkg/envoy/xds_server_ads.go:413` (`getListenerConf`) → `:440`
    (`GetListenerFilter`). `Listener.transparent` y `UseOriginalDst` no aparecen en
    ningún camino de código (0 matches en `pkg/envoy/**` y `operator/**` fuera del
    `listener.pb.go` generado). **`transparent=null` es la forma normal.**
  - `IP_TRANSPARENT` lo aplica **cilium-envoy, incondicionalmente**, vía el filtro
    `cilium.bpf_metadata`: `upstream:pkg/envoy/model.go:159-175`
    (`UseOriginalSourceAddress`), aplicado en
    `upstream:pkg/ciliumenvoyconfig/cec_resource_parser.go:520`/`:613`; del lado C++,
    `cilium/bpf_metadata.cc` ("Set the SO_MARK …, IP_TRANSPARENT & SO_REUSEADDR for
    the listen socket") + `socket_option_ip_transparent.cc:23-45` (`STATE_PREBIND`).
  - `external-envoy-proxy` **no participa**: única lectura en `upstream:pkg/envoy/cell.go:147`
    (`if !option.Config.ExternalEnvoyProxy { return &onDemandXdsStarter{...} }`), o
    sea sólo decide quién arranca Envoy. No aparece en `pkg/envoy/xds_server*.go`,
    `upstream:pkg/envoy/model.go`, `operator/pkg/model/translation/*` ni
    `pkg/ciliumenvoyconfig/*`.
  - En el nodo, `ss -lnptOe --inet-sockopt` (desde el agent hostNetwork) muestra
    **4 listeners de loopback con `transparent`**: `127.0.0.1:18962 fwmark:0xa00`,
    `:45447` (`cilium-agent`), `:12713`, `:12759` con `fwmark:0xb00`.
  - **Cadena cerrada el 2026-11-16, medido por las dos partes:** el listener del
    Gateway **es** `127.0.0.1:12759` — `cilium-dbg service list` mapea
    `192.168.100.241:443 → 127.0.0.1:12759` (y también
    `10.43.249.204:443 → 127.0.0.1:12759`) — y **ese socket** reporta
    `inet-sockopt: (is_icsk mc_loop transparent mc_all)` con `fwmark:0xb00`
    (`ss -lntOe --inet-sockopt` dentro del agent hostNetwork). El puerto **no** rota
    entre `18035` y `14596`: eso era otra ventana de lectura. Con esto la capa del
    listener queda **descartada para el flujo que falla**, no sólo "no probada": el
    socket transparente está, el redirect dispara, y el flujo no llega. Lo abierto
    es el **reply path** (marca / reverse NAT), con las trampas de medición anotadas:
    `packet_mark & rule_mask` contra el `fwmark` de la regla (`ip rule show`), nunca
    igualdades crudas entre marcas de distinto ancho, y el CT del par exacto
    (`cilium-dbg bpf ct list`).
- **Hipótesis líder hoy (misma familia que el mark clobber del 2026-11-06):**
  `net.ipv4.conf.all.src_valid_mark = 1` (lo pone Tailscale) y `rp_filter = 0`
  medidos en el nodo, con los listeners del proxy marcados con `fwmark`. El flujo
  moriría en la **validación de marca / ruta de respuesta**, no por un socket
  faltante. Ver `docs/til/2026-11-06-transparent-socket-mark-clobber.md`,
  `scripts/cilium-pre-mangle-guard.sh` y `tailscale/tailscale#19796` en el índice.
  **Contra-evidencia anotada el 2026-11-16 (sin descartar la hipótesis):** esa
  familia *ya fue corregida* en este cluster el 2026-11-06 — `ip rule` prioridad 9
  más el guard de pre-mangle, documentados en
  `docs/research/postmortem-2026-11-06-gateway-mark-clobber.md`. Si el hand-off
  fuera el mismo clobber, ya estaría arreglado: se midió roto el 13 y el 15 de
  noviembre, **después** del fix. **Medido el 2026-11-16: la regla del guard está
  puesta hoy** — primera del chain, `-A CILIUM_PRE_mangle -m mark --mark
  0xf00/0xf00 -j RETURN`. Eso **debilita** la hipótesis del clobber como causa única.
  **Y no está "presente" por inercia: está presente porque se repara.** Medido en
  el nodo (este host): `/etc/cron.d/cilium-pre-mangle-guard` (5-11) +
  `/usr/local/sbin/cilium-pre-mangle-guard` con **sha256 idéntico** al del repo
  (`583bed786102b6e8`), `last-outcome: ok`, y **`repaired-total: 226` en 9 días** —
  el chain lo reconstruye el agente y el cron lo vuelve a poner, ~una vez por hora
  de media. Eso prueba que la corrección es **necesaria de forma continua**, no que
  esté garantizada.
  El mecanismo **sí está gobernado**: ADR-110 (estado de datapath a nivel host
  fuera de GitOps) con su enmienda 2026-11-06 que cubre exactamente este guard y su
  crontab. Lo que falta no es el registro, es la **observabilidad de su salud**: no
  hay check ni gate que lea `repaired-total` o la edad de `last-outcome`, así que si
  el cron dejara de correr el Gateway se degradaría sin que nada del repo lo note.
  Criterio para el ODD que corresponde (propio, no adhesivo a este): la vigencia
  **observable desde fuera del host** — una serie temporal o un watcher que alerte
  cuando `last-outcome` envejece o las reparaciones se detienen.
- Los constantes BPF por endpoint no se pudieron muestrear (el buffer del log
  rotó); su universalidad está argumentada estructuralmente, no medida.
- El "éxito intermitente" de Forgejo visto el 13-11 no quedó explicado: el host
  sí llega al VIP; el pod no. La intermitencia observada era del **rollout**, no
  del datapath (el path del host no está afectado).

## 9. Mejoras de harness que salieron de esto

- **Un probe se lee con status y tiempo, nunca por exit code.** Tres veces en
  esta sesión un `wget`/`python` sin captura convirtió un fallo en "timeout" o en
  "sin hallazgos", y produjo dos afirmaciones falsas.
- **Un valor de chart no está probado hasta que aparece en el ConfigMap
  renderizado y el agente reinició.** Los gates de schema no ven ninguna de las
  dos cosas.
- **`flux reconcile` cuelga** cuando la cadena de dependencias está atascada: para
  verificar, `flux get` con `timeout` y leer revisiones, no reconciliar.
- **Antes de mergear un cambio de plataforma, escribir el falsificador.** Los tres
  intentos sin falsificador fueron los que costaron caídas; el que tuvo
  predicción explícita (`#505`) se pudo declarar fallido en 15 minutos.
