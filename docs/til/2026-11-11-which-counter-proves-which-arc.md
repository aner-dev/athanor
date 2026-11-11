# Qué contador de Envoy prueba qué arco falló

## Contexto

2026-11-11, ~12:20Z: `https://forgejo.athanor.local` devolvió `503` durante
cerca de un minuto, mientras un `git push` por `ssh://…:2222` funcionaba en el
mismo minuto. Sin cambios de manifiesto, sin restart, sin evento registrado.

El reflejo equivocado es leer el `503` y buscar culpables en dos direcciones
opuestas: "la app está devolviendo 5xx" (mirar logs de la app) o "el datapath
está roto" (mirar drops). Las dos cosas se midieron, y ninguna era cierta. Lo
que discriminó el arco fue el **par** app-log + contador de Envoy, no el `503`.

## La sorpresa

Un `503` de Gateway tiene tres orígenes posibles, cada uno con un dueño
distinto, y cada uno deja una firma de contador distinta en el cluster upstream
del `HTTPRoute`:

| Firma del contador | Modo | Arco que falló | Dueño de la siguiente medición |
|---|---|---|---|
| `cx_none_healthy` sube | EDS no tenía ningún host sano: **no se intentó ninguna conexión** | descubrimiento y readiness | kubelet + EDS de Cilium, no Envoy |
| `cx_connect_fail` sube | se intentó conectar y el handshake upstream no cerró | socket Envoy→pod | datapath (`cilium-datapath-debug`) |
| `rq_timeout` sube | la conexión se estableció y la respuesta no llegó a tiempo | request/reply | app o datapath, según el delta |
| `rq_timeout = 0` con `cx_none_healthy > 0` | no hubo timeout: no hubo intento | ninguno de los dos anteriores | — |

Medido ese día con `cilium-dbg envoy admin metrics` sobre
`kube-system/cilium-gateway-internal-gateway/forgejo_forgejo-forgejo-http_3000`:
`upstream_cx_none_healthy=12`, `upstream_cx_connect_fail=5`,
`upstream_rq_timeout=0`, `upstream_cx_total=102` (nombres del admin dump; en
VictoriaMetrics la misma serie se llama
`envoy_cluster_upstream_cx_none_healthy` — la trampa de nomenclatura está en
`docs/til/2026-11-02-envoy-metrics-colon-vs-underscore.md`, no se repite acá).

### Por qué `rq_timeout=0` es el dato que descarta el hairpin

La firma del arco pod→VIP (el pod que sale por la VIP y vuelve a entrar al
Gateway, ver `gateway-envoy-repair.md` L35/L46) es un **timeout determinista de
5.0 s** con `cx_connect_fail` subiendo uno por request. Un `rq_timeout` en cero
junto a `none_healthy` subiendo dice lo contrario de "se intentó y falló": dice
que **no se intentó**. Con `cx_none_healthy=12` y `rq_timeout=0` el hairpin no
es un candidato más débil: queda fuera de la lista.

### El par app-log + contador separa "la app devolvió 5xx" de "no había upstream"

Los logs de la app (`kubectl -n forgejo logs deploy/forgejo-forgejo --since=110m`)
dieron 11393 líneas, y en la ventana 12:18–12:32Z sólo `200` desde la
workstation `192.168.100.239` (`gt/0.2.0`; `GET /api/v1/users/forgejo_admin`
200 a las 12:19:38, `GET /user/events` 200 a las 12:25:05) y **cero líneas
5xx**. Es decir: la app no emitió el 503, y el `none_healthy` del contador
explica por qué — la request nunca llegó a la app.

Ninguno de los dos datos alcanza solo. El log sin el contador deja abierta la
hipótesis "la app está lenta pero sana"; el contador sin el log deja abierta
"la app devolvió 5xx inmediatos". Juntos cierran las dos.

La trampa que convierte este par en una conclusión falsa: el deployment se
llama `forgejo-forgejo`, no `forgejo`. Un `logs deploy/forgejo` devuelve
`NotFound` en una línea, y un `grep` sobre ese error lee como "cero requests".
**Un search vacío no es un search limpio**: primero se prueba que el buscador
matchea algo, después se concluye ausencia.

### Por qué un push SSH que funciona no dice nada del HTTP

`:2222` lo sirve un `TCPRoute` (`apps/forgejo/base/networking/route-tcp-ssh.yaml`),
que es balanceo puro por eBPF: `cilium-envoy` **nunca ve ese tráfico**. La
`HTTPRoute` de `websecure` sí: listener Envoy → cluster EDS → socket upstream
al pod `forgejo-forgejo-http:3000`. Son dos piernas distintas del mismo nodo.

Por eso "el push anduvo, entonces el server está sano" es una inferencia
inválida: mide una pierna que no pasa por el componente caído. Es el mismo
error de familia que validar por un bypass y creer que se validó el camino real.

### Por qué nadie se enteró: el contador existe, la serie no se scrapea

`infrastructure/controllers/core/networking/cilium/base/observability/scrapes/`
cubre agent, operator, hubble y hubble-relay — **no hay scrape de
`cilium-envoy`**, mientras `.../alerts-rules/cilium-rules.yaml` ya referencia
series `envoy_*` (`envoy_http_downstream_rq_xx`). Una regla sobre una serie que
nadie recolecta no puede dispararse: el contador que hubiera nombrado el modo
en un minuto estaba disponible en el pod y no en el plano de observabilidad.
La ventana se encontró porque un agente tropezó con ella, no porque un alert
la levantara.

Ese hueco se cerró el mismo día (PR #381) y quedó medido después del merge: el
scrape y la regla reconciliaron en 15 s, `count(envoy_cluster_upstream_cx_total)`
pasó de 0 a **25 series** en ~60 s, `up{job="cilium-envoy"}` = **1**, y vmalert
evalúa el grupo `cilium.envoy.upstream.rules` cada 30 s con 4 reglas en
`health: ok`. La lección se mantiene al revés: ahora una query `envoy_*` vacía
significa scrape roto, y hay un `CiliumEnvoyScrapeDown` que lo dice.

## Qué hacer la próxima vez

1. Ante un `503` de Gateway, leer primero los tres contadores del cluster
   upstream (`cilium-dbg envoy admin metrics`) **antes** de tocar la app o de
   razonar sobre el datapath: nombran el modo en un comando.
2. Tratar `rq_timeout = 0` como evidencia positiva, no como ausencia de dato:
   descarta explícitamente el arco de timeout determinista (5.0 s).
3. Leer siempre el par: logs de la app **y** contador de Envoy. Un `200` de la
   app durante el `503` es la prueba de que el 503 se acuñó antes de la app.
4. Antes de concluir "cero requests" desde un log, probar el buscador con un
   nombre que sí exista (acá: `forgejo-forgejo`). Un `NotFound` no es evidencia.
5. Antes de concluir "el server responde", verificar por qué pierna se probó:
   `TCPRoute` no pasa por Envoy; sólo la `HTTPRoute` mide la pierna del proxy.
6. Si el contador existe pero la serie no aparece en VictoriaMetrics, la
   pregunta no es de query sino de recolección: revisar `scrapes/` antes de
   creer que el gateway está sano porque no hay datos.
