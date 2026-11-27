# SOCKS5 reference — concepto, handshake y ROI vs HTTP proxy en este homelab

SSOT: RFC 1928 (SOCKS5), RFC 1929 (username/password auth). Lectura primaria:
`https://www.rfc-editor.org/rfc/rfc1928.txt`. Esto es referencia, no diseño.

## Qué es (una frase)

SOCKS5 es un protocolo de **sesión** (capa 5, entre transporte y aplicación)
que le dice a un proxy "abríme un socket TCP hacia este destino (o asociame
un relay UDP) y de ahí en más solo reenviá bytes". No entiende HTTP, no ve
URLs, no filtra bodies: transporta.

## Handshake (lo mínimo que hay que saber de memoria)

1. Saludo: cliente ofrece métodos de auth (`0x00` no-auth, `0x02` user/pass).
2. Servidor elige uno. Si es user/pass (RFC 1929), segundo intercambio.
3. Request: `CMD` (CONNECT `0x01`, BIND, UDP ASSOCIATE) + `ATYP` (IPv4, IPv6,
   **DOMAINNAME**) + destino + puerto.
4. Servidor responde con código (`0x00` granted) y **resuelve el dominio él
   mismo cuando `ATYP=DOMAINNAME`** — este es el punto que nos importa: con
   `socks5h://` el DNS sale en el proxy, nunca en el pod.

## SOCKS5 vs HTTP proxy (tabla de decisión)

| | HTTP proxy (tinyproxy) | SOCKS5 (dante, gost) |
|---|---|---|
| Entiende | HTTP + CONNECT (tunela TLS sin ver adentro) | Nada de L7: bytes TCP + UDP ASSOCIATE |
| DNS | El cliente suele resolver antes (salvo proxied-DNS) | Con `socks5h` resuelve el proxy |
| UDP | No | Sí (UDP ASSOCIATE: VoIP, QUIC, DHT) |
| Clientes | `HTTP_PROXY` universal | Necesita soporte (`requests` + PySocks, `socks5h://`) |
| TLS | Tunela (no termina) | Tunela (no termina) |

Regla: si todo tu tráfico es HTTPS a APIs, HTTP proxy alcanza y es más
simple. SOCKS5 paga cuando hay **UDP** (DHT de torrent, QUIC) o **DNS que
debe salir del pod** (exacto nuestro caso `toFQDNs`).

## Por qué no Traefik/Caddy ni Blocky

Traefik/Caddy son reverse proxies: escuchan afuera, reparten adentro. Acá
necesitás lo inverso. Blocky es DNS-only (puerto 53 + API 4000 de métricas):
resuelve nombres, no abre sockets TCP por vos.

## ROI en este homelab

- Hoy: `apps/forgejo/base/helm-release.yaml:408` pide
  `socks5://egress-proxy.privacy.svc.cluster.local:9050`, pero ese Service
  **no existe** (sin manifests ni namespace). String colgado, NXDOMAIN.
- `lidarr` acepta `http|socks4|socks5`; `beets` (`requests`) prefiere
  `HTTP_PROXY`. HTTP-only (tinyproxy) cubre los dos sin dependencia extra.
- SOCKS5 se vuelve super-ROI si: (a) querés un solo pod para HTTP+SOCKS
  (gost, listener auto-detect) cubriendo el futuro Forgejo-socks5 real, o
  (b) UDP/DHT de los arrs debe salir por el proxy. Ninguna de las dos es
  cierta hoy: el VPN de gluetun está en `replicas: 0` y metadata es TCP/443.
- Decisión vigente (corregida 2026-11-22): gost v2 en `media` (`:8888` HTTP
  CONNECT + `:1080` SOCKS5) es el engine de egress desplegado; tinyproxy queda
  como fallback HTTP-only documentado, no como decisión actual. SSOT:
  `docs/research/proxy-engine-map.md`. Marco: `docs/research/l7-state-roi.md`.
