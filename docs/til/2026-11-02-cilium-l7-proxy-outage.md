# TIL 2026-11-02 — Cilium L7 proxy outage (Forgejo NotReady + Gateway 503 global)

## Síntoma

- Forgejo pod `0/1 Running`, readiness `GET /api/healthz` timeout a `podIP:3000`.
- Endpoints `forgejo-forgejo-http`/`-ssh` vacíos → UI caída, SSH VIP `.243` dark (arp-watchdog `DARK`).
- Gateway 503 **global**: Forgejo, Grafana, Headplane (y resto) vía `*.athanor.local`.
- Contrapunto: Grafana pod `1/1`, backends sanos por ClusterIP, `vmagent` y `kube-probe` por L4 andan.

## Root cause (probado por efecto)

Todo lo que pasa por el proxy L7 de Cilium/Envoy queda trabado; todo lo L4 directo anda:

- `bpf ct list`: entradas `ProxyRedirect` con `TxFlagsSeen=0x00`, `RxClosing`, `Packets=0` (host→Forgejo:3000, ingress→headscale:8080). L4 (host→Grafana:3000, vmagent→Forgejo) muestra `TxClosing` (ida y vuelta OK).
- Pod Forgejo: `SYN_RECV` pile-up solo desde `10.42.61.59` (IP host de Cilium, origen de kubelet y de Envoy).
- Envoy: `ingress-cluster cx_connect_fail=142`; clusters gateway `cx_connect_fail` (Forgejo 2–5, Grafana 1); `health_flags::healthy` pero `rq_success=0`.
- BPF policy del endpoint mostraba `3000/TCP 15565` (redirect a Envoy) mientras el live-patch L4 mostraba `NONE` y restauraba todo.
- Live-patch (quitar `rules: http:`) → pod `1/1`, endpoints poblados, `kube-probe 200` cada 10s. Flux lo revierte en minutos → vuelve a `0/1`. Prueba y refutación en vivo.
- Reinicios de `cilium-envoy` y `cilium-agent` **no** lo arreglan; flush de CT tampoco. El proceso Envoy (host-network, mismo `cilium_host`, misma ruta `ip route get`) no completa el handshake upstream con los pods, mientras otros procesos host sí. Apunta a socket/mark de Envoy (TPROXY + external Envoy + `bpf-lb-sock:false`) roto tras el reboot del nodo (uptime 2:39, todo Cilium reiniciado hace ~139m), no a una app.

Cilium 1.20.3 + k3s 1.34.5 + `datapath: TCX`, `enable-bpf-tproxy:true`, `external-envoy-proxy:true`, `enable-l7-proxy:true`.

## Fix inmediato (branch `fix/forgejo-cnp-l4`)

Quitar el L7 allow-all de la regla 3 en `apps/forgejo/base/networking/cnp.yaml` (dejar L4 puro, mismo `fromEntities: ingress/world/host` en TCP 3000). El `http: - {}` permitía **todo** HTTP de todos modos: costo Envoy sin ganancia de seguridad. Commits `178d937f` (plan) + `b98c0817` (fix), base integrity PASS vs `forgejo/main@058c38e7`, L2+L3 scoped PASS. Push por SSH en ventana live-L4 OK; creación del PR bloqueada por el mismo incidente (API HTTPS vía gateway 503) — reintentar al recuperar gateway.

Esto devuelve pod Ready/endpoints/SSH/runner de forma durable. **No** arregla el gateway global (falla también para servicios L4 como Grafana): el upstream de Gateway Envoy sigue roto.

## Diseño: ¿requiere cambio?

1. **Regla**: prohibir L7 allow-all (`http: - {}` / `- {}`) en CNPs. Si no restringe método/path/header, es L4 con un SPOF extra. Lint/gate: fallar todo `rules: http: - {}` salvo excepción con threat-model.
2. **Auditar** qué CNPs usan L7 con restricciones reales vs allow-all; migrar los allow-all a L4 (mismo `fromEntities`).
3. **Cilium**: evaluar upgrade desde 1.20.3 (EOL relativo a k3s 1.34), y/o `enable-bpf-tproxy` + external Envoy en single-node con TCX — documentar combinación probada o mover Gateway a LB dedicado fuera del L7-policy Envoy.
4. **Observabilidad**: alerta sobre `envoy_cluster_upstream_cx_connect_fail{ingress-cluster}` + CT `ProxyRedirect` con `Tx 0` + `SYN_RECV` por pod; el `arp-watchdog DARK .243` fue el primer síntoma visible del endpoint vacío.
5. **Operativa**: live-patch de CNP solo como ventana de push (Flux revierte); todo fix CNP entra por worktree + `wt` + PR contra `forgejo`, nunca en principal.

## Repro

- `kubectl -n forgejo get pods` → `0/1`; `get endpoints forgejo-forgejo-http` → vacío.
- `kubectl -n kube-system exec <agent> -- cilium-dbg bpf ct list global | grep ProxyRedirect` → `TxFlagsSeen=0x00`.
- `kubectl -n kube-system exec <agent> -- cilium-dbg envoy admin clusters | grep cx_connect_fail` → `ingress-cluster` alto.
- `curl -sk https://<svc>.athanor.local/` → 503 en todos; `wget` a ClusterIP desde pod permitido → 200.

## Seguimiento 2026-11-07

La misma pata rota frenó después a CI (fetch del daemon, timeout 133s) y se rodeó sin tocar el datapath (LANE-C: ambos knobs al IP literal del ClusterIP, run 594 13/13). Detalle en `odd/tasks/gateway-envoy-repair.md` L43 y TIL `docs/til/2026-11-07-ci-fetch-via-clusterip-lane-c.md`.
