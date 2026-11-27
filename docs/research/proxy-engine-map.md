# Mapa de engines de proxy: egress, exposición, filtrado y Tor

**Veredicto (2026-11-22): gost v2 es el engine de egress saliente para las apps del cluster, no "el mejor proxy del mercado" y no una fuente de anonimato.** La decisión correcta es por **dirección + capa + consecuencia en Cilium**, no por popularidad. Este documento es la SSOT terminológica: cuando un doc, ADR o manifiesto nombre un proxy, la palabra se usa con el sentido de acá.

## Quick path

1. Preguntá: ¿el tráfico **sale** del cluster o **entra** desde afuera?
2. Si sale: ¿el cliente habla HTTP `CONNECT`, SOCKS5, UDP o quiere anonimato?
3. Si entra: ¿es privado (tailnet), público estático, o un servicio detrás de NAT sin IP pública?
4. Elegí el engine de la tabla y verificá la consecuencia en el CNP: qué peer ve Cilium y quién tiene `world`.

## Registro de engines

| Engine | Dirección | Capa | Función real | Estado en el homelab |
|---|---|---|---|---|
| **gost** (v2 `ginuerzh/gost:2.12.0`; pin v3 `docker.io/gogost/gost:3.3.3` preparado en rama, sin apply) | forward | HTTP `CONNECT` + SOCKS5; chains; port forwarding | Salida compartida de APIs externas desde pods | **Desplegado** en `media`: `:8888` HTTP, `:1080` SOCKS5; este branch cambia solo repository/tag/digest en `apps/media/gost/base/helm-release.yaml:39-41` |
| **go-gost v3** (`go-gost/gost`) | forward + reverse + port forwarding | L4/L7, chains, routing, admission, Web API | Sucesor activo de v2 | Pin preparado en rama (sin rollout): la CLI `-L` se conserva para nuestros listeners; YAML es opcional; `Routes`/`ServeNodes` requieren conversión (`docs/research/gost-v3-migration.md`) |
| **tinyproxy** | forward | HTTP L7, HTTPS por `CONNECT` | Proxy HTTP liviano; sin listener SOCKS | Solo análisis; `socks5-forward-proxy-reference.md:54-56` quedó stale y se corrige acá |
| **privoxy** | forward + filtro | HTTP L7; SOCKS como *upstream* | Filtrado/rewriting, no servidor SOCKS | "Otra lane"; `docs/research/SOCKS-ROI-analysis.md:45-50` |
| **squid / mitmproxy** | forward | HTTP L7 (mitmproxyintercepta TLS) | Caching/ACL o debugging | No desplegados; no los necesita la lane de metadata |
| **HAProxy** | reverse / edge | L4 (`mode tcp`) o L7 | Balanceo, borde, TLS en el VPS | Planeado/parked para headscale `tcp :443 → :8443`, byte-transparente (`docs/guides/haproxy-vps-edge.md:23-53`) |
| **Cilium Envoy / Gateway API** | ingress / malla | L3/L4 + HTTP L7 | Rutas de entrada, policy L7 de plataforma | Plataforma; ADR-122 saca `rules.http` del scope de egress |
| **frp** | reverse tunnel | L4 + HTTP/HTTPS, P2P, plugins | Exponer servicios detrás de NAT vía `frps` público | No desplegado; pospuesto a escenario VPS (`odd/tasks/portfolio-site.md:493-495`) |
| **rathole** | reverse tunnel | L4 TCP/UDP | NAT traversal mínimo con token | No desplegado; NO-FIT hoy (servidor público + postura de mantenimiento) |
| **Tor daemon** | SOCKS5 local | Red Tor sobre SOCKS (`SocksPort` 9050) | Anonimato real | Workstation; **sin daemon ni Service en el cluster** (`rss-reader-selection.md:232`) |

## Reglas de decisión (en orden)

1. **¿Salir o exponer?** Salir = forward proxy. Exponer = reverse tunnel / gateway / borde. Mezclarlos es el error original de este analysis.
2. **Si sale y es HTTP(S) de app:** gost con `HTTP_PROXY`/`HTTPS_PROXY` hacia `gost.media.svc.cluster.local:8888`. Un solo peer interno; `world:80/443` vive solo en gost.
3. **Si el cliente quiere SOCKS5:** gost `:1080`. Si es UDP/DHT (Soulseek, torrent), no es HTTP proxy: va por la VPN/tunnel del torrent plane.
4. **Si quiere anonimato:** Tor daemon es la fuente. gost o Privoxy pueden ser un frente HTTP CONNECT para apps que no hablan SOCKS, con DNS remoto y fail-closed probados.
5. **Si entra y es privado:** Tailnet/Headscale, nunca ruta pública (`website-exposure.md:8-16`).
6. **Si entra y es público estático:** Cloudflare Tunnel + external gateway (postura actual).
7. **Si entra con VPS propio:** WireGuard/Tailscale + HAProxy/nginx en el VPS. frp/rathole son opcionales, no obligatorios.
8. **Si el problema es filtrado HTTP:** Privoxy en su propia lane; no reemplaza al engine de egress.

## Consecuencia en Cilium

| Workload | Lo que ve Cilium | Regla |
|---|---|---|
| Chaptarr | `toEndpoints { namespace: media, app.kubernetes.io/name: gost } :8888` | `apps/media/chaptarr/base/networking/cnp.yaml:91-101` |
| gost | `toEntities: world :80/:443` | `apps/media/gost/base/networking/cnp.yaml:34-41` |
| Ingress a Chaptarr | `fromEntities: [ingress]` (identidad reservada, no labels de Envoy) | `apps/media/chaptarr/base/networking/cnp.yaml:18-31` |

Darle `world` directo a cada cliente sería más ancho y menos auditable. Darle `toFQDNs` es aspiracional: ADR-122 decisión 1 lo prohíbe hasta que el canary de DNS-L7 esté verde — hoy está rojo. gost resuelve el nombre **fuera** del path FQDN de Cilium; por eso el proxy, no el CNP, es quien enumera el destino.

## Sucesión de versiones (corrección)

La dirección correcta es **v2 → v3**:

- `ginuerzh/gost` (v2) está en **mantenimiento** y su README dice que fue reemplazado por `go-gost/gost`.
- `go-gost/gost` (v3) es el proyecto con desarrollo activo; no está deprecado.
- Decisión actual: producción sigue en v2 pinneada para la lane probada de metadata; este branch prepara el pin exacto v3 (`docker.io/gogost/gost:3.3.3@sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67`) sin apply. El motivo no es un cambio de formato: para nuestro uso de `-L` la CLI se conserva y YAML es opcional (`docs/research/gost-v3-migration.md`); las features avanzadas (`Routes`/`ServeNodes`) sí requieren conversión. Rechazar v3 "porque está deprecated" sería falso; el rollout queda gateado a verificación independiente.

## Tor y SOCKS5: límites y estado

- Tor Browser trae su propio daemon; su `SocksPort` oficial es `9050` (Tor Browser usa `9150` por convención no verificada acá).
- Tres patrones distintos:
  1. **Tor sobre proxy**: el daemon Tor usa `HTTPSProxy`/`Socks5Proxy` como transporte. Tor sigue siendo la anonimato fuente.
  2. **Proxy sobre Tor**: gost/Privoxy delante del `SocksPort` para apps que solo hablan `HTTP_PROXY`.
  3. **gost directo**: egreso residencial normal, sin anonimato (`youtube-egress-privacy.md:11,14`).
- Apuntar Tor Browser a `gost:8888` en lugar del Tor integrado **pierde el circuito Tor**.
- Estado real: sin daemon ni Service SOCKS5 en el cluster; `PROXY_URL` de Forgejo apunta a `socks5://egress-proxy.privacy.svc.cluster.local:9050` y es NXDOMAIN (`rss-reader-selection.md:228`). Diseño futuro: sidecar Tor daemon + frente gost HTTP CONNECT, con fallback Tor+Privoxy; incógnitas abiertas: DNS remoto, fail-closed, `SocksPort` auth y mapeo de circuitos (`rss-reader-selection.md:234-247`).

## VPS, Cloudflare Tunnel y reverse tunnels

frp/rathole **no son unskippable**. Opciones válidas cuando haya VPS:

| Opción | Cuándo | Costo / consecuencia |
|---|---|---|
| Cloudflare Tunnel | Sitio público estático de solo lectura | Sin inbound; dependencia de CF |
| WireGuard/Tailscale + HAProxy/nginx en VPS | Servicios privados o TLS propio | Túnel cifrado; HAProxy `mode tcp` para headscale por TS2021 |
| frp / rathole | Publicar múltiples servicios detrás de NAT sin overlay | Plano de control + tokens; siguen necesitando IP pública |
| Port forwarding directo | Solo con IP pública real en casa | Hoy imposible por CGNAT (`portfolio-site.md:30-32`) |

Cualquier superficie pública nueva necesita decisión de DNS (grey vs proxied), dueño del TLS, autenticación, puertos permitidos y blast radius; la política actual exige ADR con threat sketch (`website-exposure.md:24-36`).

## Cómo extender esta SSOT

1. Agregar una fila al registro con: dirección, capa, función, estado y fuente upstream.
2. Escribir la consecuencia en Cilium: ¿qué peer ve el cliente y quién tiene `world`?
3. Nombrar el riesgo (mantenimiento, CVEs, superficie pública) y el criterio de salida.
4. Actualizar任何 doc que todavía nombre al engine con el sentido viejo.
5. No agregar un engine "porque hace lo mismo": si la dirección y la capa coinciden, se compara y se elige uno.

## Action backlog (derived, no ejecutado acá)

1. Fixtures de lane para `app-template` y gost, si se quiere W9 y P7 en disposable.
2. Diseño del sidecar Tor + HTTP CONNECT con gates de leak y fail-closed.
3. Reparación de `PROXY_URL` de Forgejo o decisión explícita de retirarlo.
4. v3 (`go-gost/gost`): pin exacto preparado en rama; rollout pendiente de verificación independiente y autorización humana.
5. Decisión de exposición pública/VPS antes de comprar o migrar fuera de Cloudflare Tunnel.
6. W3/W7/W8/W9: attestation humana en live; no se reemplaza con YAML.

## Fuentes

- Locales: `docs/adr/122-l7-dns-egress-standard.md`, `docs/guides/haproxy-vps-edge.md`, `docs/conventions/website-exposure.md`, `docs/research/rss-reader-selection.md`, `docs/research/youtube-egress-privacy.md`, `docs/research/SOCKS-ROI-analysis.md`, `apps/media/gost/base/`, `apps/media/chaptarr/base/networking/cnp.yaml`, `odd/tasks/portfolio-site.md`.
- Upstream: `https://github.com/ginuerzh/gost` (banner de mantenimiento), `https://github.com/go-gost/gost` (v3 activa), `https://github.com/fatedier/frp`, `https://github.com/rathole-org/rathole`, `https://www.privoxy.org/user-manual/`, `https://tinyproxy.github.io/`, `https://www.haproxy.com/blog/layer-4-and-layer-7-proxy-mode`, `https://www.envoyproxy.io/docs/envoy/latest/intro/what_is_envoy`, `https://www.torproject.org/docs/tor-manual.html.en`.

## Next step

Elegir una sola acción del backlog y convertirla en slice. El SSOT no autoriza implementación: cada engine nuevo vuelve a pasar por las reglas de decisión de arriba.
