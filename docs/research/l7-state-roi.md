# L7 state ROI — qué anda, qué está bloqueado y por qué upstream sigue necesario

Fecha: 2026-11-16. Estado: datapath **not fixed, required upstream issue**;
login OIDC **fixed por workaround S2**. Este documento es el informe de
costo/beneficio del estado actual para decidir qué se hace y qué no.

## Lo que anda (advantages del estado actual)

- Browser→Gateway, host→VIP (200 en ~11 ms), pod→ClusterIP L4, pod→pod-IP.
- OIDC completo vía terminador in-cluster (`authelia-in-cluster-issuer`
  `10.43.250.10:443`, cert dedicado `auth.athanor.local`, `hostAliases` en
  Forgejo). El `iss` sigue `https://auth.athanor.local`; el browser no nota.
- Renovate por ClusterIP, DNS interno por lanes de dirección, qBittorrent
  peers/DHT por lane `world` (el torrenting en sí no está tocado).
- Guard del pre-mangle convergiendo (`repaired-total: 233`, sha idéntico al
  repo) + observabilidad nueva en este worktree: textfile
  `cilium_pre_mangle_guard_*` vía node-exporter + 2 alertas (NotOk, Stale),
  tests 10/10, `check-vmrules` 0 NEW.
- Tráfico interno por ClusterIP: un hop menos, sin Envoy en el medio, sin
  timeout determinista. Ver TIL `2026-11-16-clusterip-internal-upgrade.md`:
  no es downgrade, es la arquitectura correcta para este cluster.

## Lo bloqueado (disadvantages del not-fixed)

| Bloqueo | Firma | Costo concreto |
|---|---|---|
| Pod→VIP L7 (`*.athanor.local` desde pods) | SYN a `proxy port`, sin SYN-ACK/RST/contadores | Ningún cliente in-cluster usa el nombre público; convención ClusterIP permanente + auditoría por workload nuevo |
| `toFQDNs` / proxy FQDN (`received=0`, caché vacía) | `lidarr`/`prowlarr` 503, `beets` `EHOSTUNREACH 113` | Metadata y descubrimiento degradados (agregar artistas, autotaggeo, búsqueda de indexers); descargas existentes intactas |
| Futuro L7 pod-originado vía Gateway | ExternalAuth, token endpoints por VIP, mTLS pod→Gateway | Todo lo nuevo se diseña ClusterIP-first; el VIP no es bus interno |
| Mantenimiento S2 | nginx extra + cert dedicado + `hostAliases` + CNP dual | Dos PKI que rotar, bypass de filtros del Gateway, logs partidos, IP pinneada |

## Por qué upstream sigue necesario (y qué lo desbloquea)

Cuatro valores agotados con falsador (`#469` no-op, `#487` rompe release,
`#491` Full sin efecto, `#505` síntoma idéntico); causa `transparent=null`
refutada por fuente + medición; hipótesis viva en validación de marca/ruta
del reply. Upstream `#49962` CLOSED `not_planned` (bot, sin diagnóstico).
Reabrir exige issue humano con repro mínimo: pod+Gateway+HTTPRoute donde el
host da 200 y el pod timeout, TPROXY contando, `downstream_cx_total` plano.
Sin eso, `toFQDNs` y pod→VIP quedan degradados permanentes y cada workaround
nuevo (como un forward-proxy para los arrs) suma deuda en vez de curar.

## Decisión económica

- Hacer ahora: mergear observabilidad del guard + guía OIDC + convención
  ClusterIP (repo-only, verificado, reversible).
- Hacer con ventana humana: trials `toFQDNs` (`accept_local`, `rules.dns`)
  solo en sesión fresca con rollback a mano; ya volteó el DNS cluster-wide
  una vez (`#510`).
- No hacer: k3d para este eje (sin Gateway, Socket-LB roto por cgroup:
  probaría otro datapath), ni `toCIDRSet` con IPs de indexers (quebradizo),
  ni Traefik/Caddy para los arrs (son reverse-proxies; acá haría falta un
  forward-proxy y hoy no existe ninguno en el repo: el `egress-proxy`
  citado en Forgejo no tiene manifests ni namespace).
