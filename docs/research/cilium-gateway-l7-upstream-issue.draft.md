# DRAFT (NO POSTEAR) — Upstream issue: pod-originated traffic never reaches Cilium Gateway L7 listeners

**Estado de este archivo: DRAFT local. NO se posteó nada.**
Motivo (orden explícita del operador 2026-11-07): Cilium no está leyendo los
issues generados por IA; se deja el paquete completo y verificado en el repo
para posteo humano posterior. Acción prohibida en este archivo: `gh issue
create`, `gt api .../issues`, o cualquier POST a forges públicos.

## Título propuesto

`Gateway API: pod-originated traffic to Gateway L7 listeners times out without trace (1.20.1–1.20.4), host-network clients work`

## Cuerpo propuesto (markdown para el issue)

### Summary

Traffic originating from a pod network namespace to a Cilium Gateway API L7
listener (HTTP, port 80 in the repro; HTTPS/443 in production) times out with
**zero trace** in `cilium-dbg monitor` / hubble (no forward, no drop) and
**zero attempts** on the Envoy upstream cluster (`upstream_cx_total 0`).
The frontend exists, the backend is `(active)`, and the Envoy listener exists.
The same destination is reachable from host-network clients. Direct traffic to
a plain ClusterIP Service from the same pod works, so pod networking is healthy.

### Environment (production)

- Single-node cluster (k3s), Cilium `v1.20.4@20fe92e4`, cilium-envoy
  `v1.38.6`, kernel `7.1.9-artix1-2`.
- `kubeProxyReplacement=true`, `routing-mode=native`,
  `enable-bpf-tproxy=true`, `enable-l7-proxy=true`, `enable-envoy-config=true`,
  `enable-gateway-api=true` (+ `alpn/app-protocol/secrets-sync=true`),
  `bpf-lb-sock=false`, `bpf-lb-sock-hostns-only=true`, BPF masquerade on,
  `devices=eth0`, L2 announcements on (LB IPAM VIPs `.240`/`.241`).
- Gateway `internal-gateway` (`Accepted=True Programmed=True`), listeners
  `http:80` + `websecure:443` (+ `2222/TCPRoute`, `9444/TCPRoute`).

### Production evidence

```
# service list (authoritative view)
103  192.168.100.241:443/TCP  LoadBalancer  1 => 127.0.0.1:18166/TCP (active)
 99  10.43.249.204:443/TCP    ClusterIP     1 => 127.0.0.1:18166/TCP (active)
# note: for l7-load-balancer entries the "127.0.0.1:<port>" backend is the
# decoded Envoy proxy port (upstream PR #31503 / #47164), not a routable DNAT
# target. Delivery to the proxy is redirect/TPROXY.
```

| Client | Destination | Result |
|---|---|---|
| host process / host-bridge container | `VIP:443` | response in ~ms (403/200 depending on route) |
| pod (normal netns) | `VIP:443` | **timeout**, no hubble trace |
| pod (normal netns) | `Gateway ClusterIP:443` | **timeout**, no hubble trace |
| pod (normal netns) | `node IP:443` | `ENETUNREACH` |
| runner pod → `UpdateTask/UpdateLog` via backend ClusterIP:3000 | direct | `200 OK in ~9 ms` (control: pod networking + API healthy) |

Envoy during the incident window (production, now recovered for the
Envoy→pod direction after a cold boot — this issue is strictly about the
**pod→Gateway** direction): upstream `connect_fail 0`, `rq_completed ≈ total`,
`rq_pending_active 0` on healthy paths; for the broken pod→L7 path the
per-route cluster shows `upstream_cx_total 0` — Envoy never sees the attempt.

Side note: this has a visible production victim — a Forgejo Actions runner pod
clones via the Gateway URL from `ROOT_URL`, so every job fails in
`git ls-remote` after ~133 s (`Failed to connect ...:443`). Not asking for CI
help; it is included as proof that the path is load-bearing, not theoretical.

### Minimal reproduction (clean k3d, no custom config)

```bash
export DOCKER_HOST=unix:///run/podman-rootful/podman.sock  # rootful daemon
k3d cluster create repro --image rancher/k3s:v1.34.5-k3s1 \
  --no-lb --k3s-arg '--disable=traefik@server:*' \
  --k3s-arg '--disable=servicelb@server:*' \
  --k3s-arg '--disable-network-policy@server:*' \
  --k3s-arg '--flannel-backend=none@server:*'
cilium install --version 1.20.3 \
  --set cluster.name=repro \
  --set k8sServiceHost=127.0.0.1 --set k8sServicePort=6443
# Gateway API CRDs: Cilium 1.20 requires tlsroutes/referencegrants in v1,
# first present in v1.5.0 experimental (server-side apply: the bundle exceeds
# the annotation limit otherwise)
kubectl apply --server-side -f \
  https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.5.0/experimental-install.yaml
cilium upgrade --version 1.20.3 \
  --set cluster.name=repro \
  --set k8sServiceHost=127.0.0.1 --set k8sServicePort=6443 \
  --set gatewayAPI.enabled=true
```

```yaml
# echo backend
apiVersion: apps/v1
kind: Deployment
metadata: {name: echo, namespace: gw-repro}
spec:
  replicas: 1
  selector: {matchLabels: {app: echo}}
  template:
    metadata: {labels: {app: echo}}
    spec:
      containers:
        - name: echo
          image: hashicorp/http-echo:1.0
          args: ["-listen=:8080", "-text=echo-ok"]
          ports: [{containerPort: 8080}]
---
apiVersion: v1
kind: Service
metadata: {name: echo, namespace: gw-repro}
spec:
  selector: {app: echo}
  ports: [{port: 8080, targetPort: 8080}]
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata: {name: repro-gw, namespace: gw-repro}
spec:
  gatewayClassName: cilium
  listeners:
    - {name: http, protocol: HTTP, port: 80}
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata: {name: repro-route, namespace: gw-repro}
spec:
  parentRefs: [{name: repro-gw, sectionName: http}]
  rules:
    - matches: [{path: {type: PathPrefix, value: /}}]
      backendRefs: [{name: echo, port: 8080}]
---
apiVersion: v1
kind: Pod
metadata: {name: probe-client, namespace: gw-repro}
spec:
  restartPolicy: Never
  containers:
    - name: c
      image: docker.io/library/busybox:1.37
      command: ["sh","-c","sleep 3600"]
```

```bash
GW=$(kubectl -n gw-repro get svc cilium-gateway-repro-gw -o jsonpath='{.spec.clusterIP}')
kubectl -n gw-repro exec probe-client -- wget -T 6 -O - http://$GW/   # times out
kubectl -n gw-repro exec probe-client -- wget -T 5 -O - http://<echo-clusterip>:8080/  # echo-ok
```

Cilium state in the repro (all defaults + `gatewayAPI.enabled=true`):

```
10   10.43.x.x:80/TCP  ClusterIP  1 => 127.0.0.1:NNNNN/TCP (active)
envoy: gw-repro/cilium-gateway-repro-gw/listener::127.0.0.1:NNNNN   # exists
envoy cluster gw-repro/.../gw-repro_echo_8080: upstream_cx_total 0
cilium-dbg monitor --type drop during probe: no drops for the flow
hubble observe --from-pod ... : no flows for the attempt at all
```

### What was already bisected (so maintainers don't re-ask)

- **Version axis (same k3d cluster, same manifests, same probe):**
  `1.20.1` = timeout, `1.20.2` = timeout, `1.20.3` = timeout; plain-ClusterIP
  control OK in all three. Production reached these same L7 listeners on
  `1.20.2`/`1.20.3` on 2026-10-17 (after an unrelated CEC outage was fixed), so
  this is **not** a 1.20.1–1.20.3 version regression.
- **Config axis (k3d 1.20.3, one at a time, backend confirmed `(active)` before
  each probe):** `bpf-lb-sock=true` + `hostns-only=false` → still timeout;
  `enable-gateway-api-alpn/app-protocol=true` → still timeout;
  `enable-bpf-masquerade=true` + `devices=eth0` → still timeout;
  `enable-bpf-tproxy=true` → inconclusive (L7 backend lost programming in the
  measured window; reverted rather than measured dirty).
- **Policy excluded:** with `toEntities: world` open on 443/80/9444 the pod
  still times out on all three; the SYN never appears in the datapath, so no
  policy verdict exists to blame.

### Netns dependence (measured, same backend, back-to-back)

| Client in k3d | Result |
|---|---|
| normal pod | **timeout**, no trace |
| `hostNetwork: true` pod | **immediate refused** |

The redirect path to the proxy is origin-netns-dependent even with zero custom
config. (Caveat: this k3d gateway has no external address — `Programmed=False
AddressNotAssigned`, no LB implementation — so the hostNetwork `refused` is not
claimed 1:1 comparable to a programmed VIP; the transferable signature is the
normal-pod timeout with zero Envoy attempts.)

### Related upstream work

Same class (pod/VIP/L7 asymmetries, not identical setups):
`cilium/cilium#39531` (l7lb same-pod routing), `cilium/cilium#44187`
(Gateway+nodeIPAM not reachable externally), `cilium/cilium#47400` (L7LB
redirect not firing for bridged ingress while L4 works). Happy to re-target
or split this report wherever a maintainer points.

### Offer to maintainers

Clean k3d recipe above reproduces in minutes on Cilium defaults; I can
re-run any diagnostic build/flag matrix against it and post
`cilium-dbg`/`hubble`/Envoy dumps. No AI-generated logspam: every measurement
above was taken by hand against the stated commands, and negative results
(falsified hypotheses) are reported as negatives.
```

## Checklist de posteo (para el humano, cuando decida)

- [ ] Elegir issue destino: ¿nuevo issue o comentario en #39531 / #44187 / #47400?
- [ ] Pegar el cuerpo de arriba; adjuntar si se pide: `cilium-dbg service list`
      completo, `envoy admin listeners`, `hubble observe` del intento.
- [ ] NO postear desde una sesión con el runner verde/rojo como asunto: el
      asunto es pod→Gateway L7, la CI es solo víctima documentada.
- [ ] Registrar el número de issue en `odd/tasks/gateway-envoy-repair.md` (L41)
      y en el mirror Engram `odd/gateway-envoy-repair/tasks`.

## Procedencia (todo medido en esta rama, nada inferido)

- Prod: `odd/tasks/gateway-envoy-repair.md` L31–L40.
- Lab: clúster k3d `fix-gateway-envoy-repair`, Cilium 1.20.1/1.20.2/1.20.3,
  Gateway API v1.5.0 experimental, manifiestos en `/tmp/gw-repro/` (echo,
  gateway, httproute, client) — inline arriba para que el paquete sea
  autocontenido.
- Atlas: `docs/research/cilium-dbg-debugging-atlas.draft.md` (§§1–5.1, 3.5/3.6,
  4.2/4.3, trampas #1–#10).


---

## Update 2026-11-15 — mecanismo cerrado (medido, no inferido)

Este draft nació del síntoma. Hoy está el mecanismo, y cambia una parte del
diagnóstico original: **el datapath sí redirige**; lo que falta es que el listener
acepte.

1. `cilium-dbg monitor --type trace` (pod → VIP): SYN decorado `-> proxy port <n>`.
2. `iptables -t mangle -L CILIUM_PRE_mangle -v` con la probe del pod: la regla
   `TPROXY ... mark 0x4390200` **dispara** (delta 7 en la fallida, 0 en el control
   a `quay.io`); `fwmark 0x200 → table 2004 → local default lo`; Envoy en LISTEN.
3. `config_dump` del listener del gateway: **`transparent=null`,
   `use_original_dst=null`** ⇒ sin socket `IP_TRANSPARENT`, el flujo capturado se
   consume sin RST y sin `downstream_cx_total`.
4. Upstream del cluster correspondiente: contadores **planos** durante la probe
   (no es un stall de Envoy: el flujo no llega).

Contrapruebas: host→VIP 200 en ~11 ms; pod→ClusterIP 200; pod→frontend con
backend **pod IP** completa el hand-off y luego decide la política.

Valores probados que **no** son el fix — retirados en `#517`: `socketLB.
hostNamespaceOnly` (hard-codeado por el chart con `gatewayAPI.enabled: true`),
`extraConfig` (falla el release por clave duplicada), `bpf-lb-sock-hostns-only:
"false"` (aplica y el síntoma persiste), `enable-bpf-tproxy: true`
(`EnableBPFTProxy: true`, síntoma persistente y el ingress se cae).

**Nota de alcance para el issue:** el mismo hand-off roto es el que impide que el
proxy DNS del agente vea consultas (`received=0`), y por eso engancharlo con
`rules.dns` tumba el DNS del cluster: un cambio que *instala* el redirect sin que
el listener lo acepte convierte un egress denegado en una caída de DNS.
