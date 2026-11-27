# SOCKS ROI analysis — tor daemon, qué va por HTTP y qué por SOCKS, y por qué

Decisión bajo el threat model de `~/sysadmin/docs/conventions/anonymity-threat-model.md`
(linkability + identifiability, R1-R7, grados E0-E3, split L3 de ADR-014):
para metadata de hoy basta HTTP; para el intent long-term con Tor/VPN,
**SOCKS5 es quasi-requisito**. Recomendación: gost (HTTP+SOCKS) como egress
único en vez de tinyproxy solo.

## 1. ¿Levantar un tor daemon? Sí, pero como egress de compartimento, no como proxy genérico

El daemon (`SocksPort` default **9050**, `IsolateSOCKSAuth` **on** por
defecto, `SafeSocks`/`TestSocks` para fugas de DNS) es la única pieza que te
da R4 (flujo completo sobre red anónima) con aislamiento real: **un circuito
por identidad** vía auth SOCKS5 distinta por compartimento
(`IsolateDestAddr`, man page verificada). Sin daemon no hay R4 que correr.

Pero con tres límites que tu propio modelo te obliga a decir en voz alta:

- Tor **no transporta UDP** (torsocks lo bloquea). DHT de torrent, QUIC,
  VoIP: por Tor no van. Eso va por VPN (gluetun/Wireguard, L3) o directo.
- Un solo daemon compartido entre compartimentos los linkea por entry
  guard (tu threat ranking #1: separación de network path por
  compartimento). Un daemon por compartimento, o circuitos aislados con
  credenciales distintas y sin reuse — nunca un `9050` común para todo.
- El identity map (qué compartimento usa qué circuito) **no se commitea,
  no se espeja, no va a Engram** (ADR-014, L3 split). Este doc describe
  capability; el mapping vive en el store excluido.

## 2. Qué tráfico por dónde, y por qué

| Tráfico | Vía | Por qué |
|---|---|---|
| APIs HTTPS de metadata (lidarr `api.lidarr.audio`, beets `musicbrainz.org`) | HTTP proxy (CONNECT, tunela TLS) o SOCKS5h | Ambos bypassean el `toFQDNs` roto porque el DNS sale en el proxy; HTTP basta hoy |
| Todo lo que deba salir por Tor (R4, futures) | **SOCKS5h al tor daemon** (nunca HTTP-only) | Solo SOCKS habla con el daemon; `socks5h` manda el hostname para que lo resuelva adentro (sin `h` fugás DNS local = desanonimización, ver `SafeSocks`) |
| UDP/DHT, QUIC | VPN L3 o directo, jamás Tor | Tor no lo transporta; intentarlo es fuga o fallo silencioso |
| Browser por compartimento | Tor Browser o perfil dedicado con proxy del compartimento | Tu threat ranking #3: nada de extensiones/locale/ventana compartidos |
| Forgejo `socks5://egress-proxy...:9050` (string hoy colgado, sin manifests) | gost cubre socks5 + http en un pod | Es la razón para preferir multi-protocolo sobre tinyproxy-only |

`HTTP_PROXY` global en los arrs exige `NO_PROXY` con
`10.42.0.0/16,10.43.0.0/16,.svc,.local,127.0.0.1` o hasta qbit interno va
al proxy (Lidarr#5354: el bypass de UI es no-funcional en algunos builds).

## 3. Decisión revisada (corrige el scouting anterior)

El scouting previo eligió tinyproxy por minimalismo "para hoy". Bajo tu
intent long-term eso es miope: tinyproxy es HTTP-only y no sirve al daemon
Tor, así que habría que sumar un segundo pod SOCKS el día del R4.
**gost en un solo pod (listener auto-detect HTTP+SOCKS, ~14 MB, Nano)**
cubre metadata de hoy y Tor de mañana sin duplicar CNPs ni Services.
Tinyproxy queda como fallback si gost se vuelve inmantenible upstream.

## 4. Qué sigue (nada de esto corre en esta sesión)

1. ODD del egress (`odd/tasks/arr-forward-proxy.md`): Deployment gost +
   Service ClusterIP + CNP (pod→proxy `toEndpoints`, proxy→`world`
   :80/:443 + DNS de cluster, nunca `toFQDNs`).
2. Tor daemon por compartimento cuando abras R4, con `IsolateSOCKSAuth` y
   credencial distinta por identidad (ver Tor support: check-for-leaks,
   `TestSocks 1` + `SafeSocks 1`).
3. Audit con `anonymity-audit` cuando haya flujo real; veredictos a
   `privacy/<service>/verdict.yaml` (E0/E1 o `claimed`/`unknown`, nunca
   `pass` fabricado). Identity map al store excluido, jamás al repo.

SSOT: RFC 1928 (SOCKS5), RFC 1929 (auth), `support.torproject.org`
(little-t-tor, check-for-leaks), man `tor(1)` (Debian, `SocksPort`,
`IsolateSOCKSAuth`), guías curadas en
`docs/research/privacy-anonymity-guides-index.md`.
