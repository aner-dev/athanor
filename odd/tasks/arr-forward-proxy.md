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

- **S5** Radarr entra al plano de metadata (extensión, 2026-11-16): mismo
  molde que lidarr, porque su CNP enumera `toFQDNs` (`api.radarr.video`,
  `api.themoviedb.org`, `radarr.servarr.com`, `releases.servarr.com`) y el
  path sigue mudo. Check: un lookup de película desde el pod de radarr
  devuelve 200 y el log de gost muestra la conexión a `api.radarr.video:443`
  / `api.themoviedb.org:443` saliendo por `:8888`; `HTTP(S)_PROXY` +
  `NO_PROXY` con los mismos cinco tokens que lidarr; lane `toEndpoints`
  gost :8888 en el CNP de radarr; la regla `toFQDNs` existente NO se toca
  (queda como el día que el datapath se arregle). Prowlarr queda fuera:
  su política vive en `apps/media/base/networking/cnp.yaml` y no hay
  medición que lo muestre degradado igual.

## Tasks

- T1 [x] S1-S4 — ODD como commit 1. Route: inline.
- T2 [x] S1-S2 — Slice gost en `media`: Deployment+Service+CNP (app-template, Nano). Route: inline (molde slskd); commit `8c20de2f`; kustomize build ok (base 2 recursos, production ok); digest `ginuerzh/gost:2.12.0` verificado por regctl.
- T3 [x] S1-S3 — Lanes lidarr/beets: env `HTTP_PROXY/HTTPS_PROXY` + `NO_PROXY` + egress `toEndpoints` al proxy. Route: inline; commit `07090851`; kustomize build ok en ambas bases + production.
- T4 [x] S1 — Gates + PR. Static: `scripts/validate-changed.sh forgejo/main` → 12/12 overlays PASS, 73 recursos, 0 invalid. `mise run testing:contract` → INCOMPLETE en las dos declaraciones (`none` y `k3d`): las mitades comportamentales del contrato no están cableadas (`behavioural halves NOT WIRED`), así que su veredicto no puede ser PASS por más que la lane exista — lo que sí es un gap del slice es lo ya medido abajo. Cluster half (k3d, Cilium 1.20.4 + k3s v1.34.5-k3s1 sobre el socket rootful de ADR-099): `cilium-dbg preflight validate-cnp` → "All CCNPs and CNPs valid!" (gost/lidarr/beets Validation OK); prueba por efecto → HTTP CONNECT `200` en `musicbrainz.org/ws/2` y SOCKS5 `404` de `api.lidarr.audio` (túnel OK, el endpoint pide API key); denegación cruzada `timeout` con egress concedido. CNP de gost sin schema local (documentado; el gate real es el preflight). Rollback = quitar los envs de lidarr/beets (el proxy queda inerte sin clientes). Route: gate humano. Evidencia: L4-L6.


- T5 [ ] S5 — Radarr al proxy: envs `HTTP_PROXY`/`HTTPS_PROXY`/`NO_PROXY`
  en el HelmRelease + lane `toEndpoints` gost :8888 en su CNP. Route:
  writer delegado (`gentle-ai-worker`), gates inline. Gate: `validate-changed.sh`
  + `preflight validate-cnp` en lane k3d + lookup 200 desde el pod. Rollback:
  quitar las envs.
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
- L6 (evidence, 2026-11-16): T4 Part B medido en la lane k3d (cluster efímero
  `feat-arr-forward-proxy`, Cilium 1.20.4 pin-parity + k3s v1.34.5-k3s1, sobre
  el socket rootful de ADR-099 que arrancó el operador). Objetos del slice
  aplicados tal cual (`gost`, `lidarr`, `beets` CNP + namespace `media`) más
  los CCNP que la lane necesita para ser fiel (`ccnp-global-dns-egress`,
  `ccnp-coredns-server`, `ccnp-global-zero-trust-baseline`):
  - Gate estático: `kubectl apply --dry-run=server` → created (server dry run)
    para los tres; `kubectl -n kube-system exec ds/cilium -- cilium-dbg
    preflight validate-cnp` → `Validation OK!` ×3 y `All CCNPs and CNPs
    valid!`.
  - S1 efecto (HTTP CONNECT): pod con label `app.kubernetes.io/name=lidarr` en
    `media` → `curl -x http://<gostPodIP>:8888 https://musicbrainz.org/ws/2/
    artist?...` → `code=200`.
  - S4 SOCKS5: con el egress a `:1080` concedido, `curl --socks5-hostname
    <gostPodIP>:1080 https://api.lidarr.audio/...` → `code=404` (el túnel
    forwardea; el endpoint responde 404 sin API key). Sin ese grant, el pod
    `lidarr` choca con su propio CNP (`:8888` only) → timeout: el scope
    cliente-side es el declarado.
  - Denegación cruzada aislada: pod en `default` con un CNP scratch que le
    concede egress a `gost:8888` → `curl -m 8` → timeout. El egress no es el
    bloqueo: lo deniega el ingress de `gost` (media-only). Los CNP scratch
    viven sólo en el cluster efímero, nunca en el repo.
  - Caveat de lane respetada: todas las pruebas de política fueron al **pod
    IP**, nunca al Service ClusterIP (`k3d-dns-clusterip-parity`: el veredicto
    de política sobre ClusterIP no es confiable en k3d).
  - `CONFORMANCE_CLUSTER=k3d mise run testing:contract` → mismo INCOMPLETE:
    `behavioural half NOT WIRED in this slice`. Es un límite del contrato, no
    de este slice: la mitad comportamental se ejecutó a mano arriba.
  - Teardown: `mise run k3d:down` → cluster borrado, `k3d cluster list` vacío.
    El socket rootful sigue arriba: su stop es del operador (ADR-099).
- L7 (delivery, 2026-11-16): PR #541 (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/541) con body final que incluye la evidencia de lane; los 11 checks del PR Gate en verde (10 success + L2+L3 render 42s; base integrity 15s; media contract y las 4 señales verdes). Auto-merge NO armado: queda en manos del operador, y el review de sesión fresca es previo al merge.
- L8 (verify, 2026-11-16): verificación independiente del slice mergeado (`bc6f5383`), read-only. S1 PASS, S3 PASS, S4 PASS (pin re-verificado: `regctl image digest docker.io/ginuerzh/gost:2.12.0` = `sha256:d4506de1...07fcc4`, igual al manifest), S2 FAIL por un defecto real: la HelmRelease no declaraba `resources:` y S2 pide clase Nano. Arreglado en el follow-up: `requests 50m/64Mi`, `limits 100m/128Mi` (`docs/conventions/hardware-limits.md`:43). Advisories cerrados: A2 (asimetría de caja en las envs — Lidarr .NET lee las mayúsculas, beets Python necesita ambas) documentada en el comentario del HelmRelease de lidarr; A1 (no hay evidencia en-repo de que el proceso de Lidarr honre `HTTP_PROXY` — lo probado fue `curl -x`) queda como único ítem no probado y se cierra post-merge con un lookup real de SkyHook tras el reconcile.
- L9 (user, verbatim, 2026-11-16): "si"
- L10 (decision, 2026-11-16): el slice se extiende a radarr con el molde de
  lidarr (S5/T5). Evidencia que lo dispara: `deployment.apps/radarr` corre
  desde #540 sin ninguna env de proxy, su CNP enumera `toFQDNs`
  (`apps/media/radarr/base/networking/cnp.yaml`:114-117) y sus logs ya
  muestran `SocketException (113): Host is unreachable` /
  `(101): Network unreachable`. Prowlarr queda explícitamente fuera de este
  slice.
- L11 (evidence, 2026-11-16): T5 medido. `kustomize build apps/media/radarr/base` → OK; `scripts/validate-changed.sh forgejo/main` → `Scoped L2+L3 PASS` (4 overlays, 12 recursos, 0 invalid). Lane k3d (Cilium 1.20.4 + k3s v1.34.5-k3s1, socket rootful ADR-099): `radarr-cnp` aplicado → `cilium-dbg preflight validate-cnp` in-pod → `Validation OK!` para `media/radarr-cnp` y `All CCNPs and CNPs valid!`. Cluster bajado (`k3d cluster list` vacío). Queda para post-merge: el lookup 200 desde el pod de radarr en producción, con el log de gost mostrando `api.radarr.video:443` — la prueba en vivo del plano, igual que se hizo con lidarr.
- L12 (evidence, live, 2026-11-16): S5 probado en producción tras el merge de #556 (`b96ea492`). Flux aplicó la revisión y el Deployment de radarr tomó las envs (`rollout status` → successfully rolled out). `api/v3/movie/lookup?term=inception` desde el pod → **200** (y de paso prueba que la API key del contrato de #549 entra: antes del merge la misma sonda daba 401). gost logueó la conexión saliendo por el proxy: `[http] 10.42.195.248 -> http://:8888 -> api.radarr.video:443` y `[http] ... <-> api.radarr.video:443`. Con esto el plano de metadata de lidarr, beets y radarr comparte una sola salida probada.
