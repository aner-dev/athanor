# arr-forward-proxy — egress HTTP+SOCKS para los arrs sin toFQDNs

Darle a lidarr/beets (y futuro prowlarr) salida a internet vía forward proxy
en-cluster (gost, HTTP+SOCKS auto-detect), bypasseando el proxy FQDN de
Cilium que está mudo (`received=0`, caché vacía). El plano torrent
(gluetun+AirVPN L3) no se toca.

Status: Active. Date: 2026-11-16 (last Status Date).

Branch: `feat/arr-forward-proxy` (`wt switch -c feat/arr-forward-proxy --base forgejo/main`).
Delivery: `ask-on-risk`. Test runner: kubeconform + `preflight validate-cnp` +
prueba por efecto (lookup 200 desde el pod vía proxy). Lane: slice en `media`.

## Problem

`toFQDNs` no aprende IPs porque el proxy FQDN no recibe (`received=0`):
`lidarr → api.lidarr.audio:443` y `beets → musicbrainz.org:443` mueren con
`EHOSTUNREACH 113`/503 mientras el DNS resuelve. Las descargas (qbit/DHT por
lane `world` vía gluetun+AirVPN) no están afectadas; lo degradado es metadata
y descubrimiento. El `egress-proxy.privacy.svc:9050` citado en Forgejo no
existe (sin manifests ni namespace): no es un bypass disponible.

## Specs

- **S1** Egress HTTP+SOCKS para lidarr/beets sin `toFQDNs`. Check: `curl`
  desde el pod a `musicbrainz.org:443` y `api.lidarr.audio` devuelve 200
  vía el proxy; el DNS del pod sigue por la lane de cluster.
- **S2** Sin privilegio nuevo. Check: Deployment Nano (50m/64Mi) vía
  app-template (ADR-113), sin hostPath/hostNetwork, sin secretos salvo
  auth básica opcional del proxy en ESO; CNP del proxy a `world` :80/:443
  + DNS de cluster, nunca `toFQDNs`.
- **S3** El plano torrent no se toca. Check: qbit/gluetun intactos;
  `HTTP_PROXY` global con `NO_PROXY` incluyendo
  `10.42.0.0/16,10.43.0.0/16,.svc,.local,127.0.0.1` (Lidarr#5354: el bypass
  de UI es no-funcional en algunos builds).
- **S4** Motor: gost (HTTP+SOCKS auto-detect, ~14 MB) en vez de tinyproxy
  solo-HTTP. Check: un solo pod cubre metadata TCP de hoy y el SOCKS5
  futuro (Tor por compartimento, string `socks5://` de Forgejo); queda
  documentado por qué no Traefik/Caddy (reverse) ni Blocky (DNS-only) ni
  gluetun embebido (atado al VPN en `replicas: 0`). Decoupled de
  `feat/zeroclaw-mobile-agent` (ellos inbound tailnet→cluster, nosotros
  outbound pods→internet; confirmado por esa lane).

## Tasks

- T1 [x] S1-S4 — ODD como commit 1. Route: inline.
- T2 [x] S1-S2 — Slice gost en `media`: Deployment+Service+CNP (app-template, Nano). Route: inline (molde slskd); commit `8c20de2f`; kustomize build ok (base 2 recursos, production ok); digest `ginuerzh/gost:2.12.0` verificado por regctl.
- T3 [x] S1-S3 — Lanes lidarr/beets: env `HTTP_PROXY/HTTPS_PROXY` + `NO_PROXY` + egress `toEndpoints` al proxy. Route: inline; commit `07090851`; kustomize build ok en ambas bases + production.
- T4 [ ] S1 — Gates + PR. Part A (static, done): `scripts/validate-changed.sh forgejo/main` → 12/12 overlays PASS, 73 recursos, 0 invalid; `mise run testing:contract` → INCOMPLETE (2 PASS / 5 SKIP, P3-P7 need a cluster, `CONFORMANCE_CLUSTER=none`). Part B (cluster half, blocked): `preflight validate-cnp` needs the k3d lane, and `k3d:up` fail-fastea en este shell (`/sys/fs/cgroup` read-only → sin delegación cgroup); el desbloqueo es el socket rootful de ADR-099, arranque humano (`rc-service podman-rootful-k3d start`). Pendiente tras eso: preflight, prueba por efecto (lookup 200 vía proxy desde pod), `testing:contract` con `CONFORMANCE_CLUSTER=k3d`, `k3d:down`. Rollback = quitar envs. Route: gate humano.

## Log

- L1 (user, verbatim, 2026-11-16): "entonces, como proseguimos con esto de gost?"
- L2 (user, verbatim, 2026-11-16): "si, autorizado todo"
- L3 (decision, 2026-11-16): rama `feat/arr-forward-proxy` sobre `forgejo/main`, ODD como commit 1; motor gost por intent long-term Tor/VPN (SOCKS5 quasi-requisito), decoupled de zeroclaw confirmado por esa lane.

- L4 (evidence, 2026-11-16): T4 Part A medido. `scripts/validate-changed.sh
  forgejo/main` → "Scoped L2+L3 PASS", 12/12 overlays, 73 recursos válidos,
  0 invalid, 0 build-skip. `mise run testing:contract` → verdict INCOMPLETE
  (PASS 2 / SKIP 5 / FAIL 0): P3-P7 requieren cluster y el probe declarado es
  `CONFORMANCE_CLUSTER=none`; la mitad estática de P4 (cnp-connectivity) ya
  pasa. Fail-closed por diseño: ningún veredicto pre-PR es PASS sin la mitad
  de cluster.
- L5 (blocker, 2026-11-16): la mitad de cluster no es alcanzable desde este
  shell. `mise run k3d:up` corta en Stage 1/6: `/sys/fs/cgroup` es
  read-only (uid 1000, cgroup `/4`, sin delegación), y el probe estático de
  `k3d:up` solo es válido para daemon rootless — está bien que falle. La vía
  del repo es el socket rootful persistente de ADR-099
  (`/run/podman-rootful/podman.sock`, único step humano:
  `rc-service podman-rootful-k3d start`; hoy el servicio existe y está
  `stopped`, el socket no existe). `cilium-dbg` tampoco está en PATH del
  host (no hay pin en mise), así que el gate real se corre in-pod:
  `kubectl -n kube-system exec ds/cilium -- cilium-dbg preflight validate-cnp`.
