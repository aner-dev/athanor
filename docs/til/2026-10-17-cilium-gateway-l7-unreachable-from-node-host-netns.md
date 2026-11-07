# TIL: Cilium Gateway L7 listeners are unreachable from the node's own host network namespace

Date: 2026-10-17

## Summary

On a single-node homelab using Cilium Gateway API with L2-announced LoadBalancer VIPs, a process running in the **node's host network namespace** (podman, `tea`, cron, git) **cannot** reach the Gateway's L7 listeners (`:443`, `:9443`) on the announced VIP, even though the same VIP is reachable from LAN clients and from pods. L4 paths on the same VIP (`:2222` TCPRoute, blocky `:53`) and all app ClusterIPs work fine from the node. This is by construction of Cilium's L7 data path, not a misconfiguration or an L2 limitation.

## Evidence (live, athanor-node-01, 192.168.100.239)

| Path from node host netns | Result |
|---|---|
| `192.168.100.242:53` (blocky VIP, L4, real backends) | OK |
| `192.168.100.241:2222` (gateway VIP, TCPRoute, real backend) | OK |
| `192.168.100.241:443` / `:9443` (gateway L7 listeners) | **FAIL** — no neighbour/ARP entry even recorded after `ip neigh flush` |
| Normal ClusterIPs (forgejo 10.43.122.247:3000, blocky 10.43.174.174:53, cert-manager-webhook 10.43.91.106:443, blackbox 10.43.166.227:9115) | OK (all) |
| `curl -sk https://10.43.122.247:3000/` (Forgejo ClusterIP, SNI preserved) | HTTP 200 |

## Root cause

Cilium's L7 data path is **packet-arrival only**:

1. The Gateway's L7 frontends (`192.168.100.241:80/443/9443`) have **no backends** in the LB map (`cilium-dbg service list` shows none). They are served by Envoy, which runs as a **pod** (`10.42.61.59`, "Envoy: external"), reached via **TPROXY redirect** (ports 10000-20000) on the tc ingress path of `eth0`.
2. A packet **originating in the host netns** never takes that ingress path. It goes through the cgroup `connect()` hook (socket-LB, hostns-only coverage). With no backend to rewrite to, the connection is refused before any L2 resolution.
3. L4 frontends (TCPRoute `:2222`, blocky `:53`) **do** have real backends, so socket-LB rewrites them in-kernel and they work from the host.

`cilium monitor --type l7` / `ip neigh` both confirm: for the L7 listeners there is no ARP attempt at all.

## Why it is NOT an L2 limitation

L2 announcements work fine for the node: blocky's VIP (`192.168.100.242:53`) and even the gateway's own VIP on the TCPRoute port (`192.168.100.241:2222`) are reachable from the host. The node *can* consume announced VIPs — just not the L7 (Envoy) ones.

## Why `gatewayAPI.hostNetwork.enabled: true` is NOT the fix

Evaluated against upstream docs (Cilium 1.16+). It is a **different exposure model**, not a fix for host access:

- *"Enabling the Cilium Gateway API host network mode automatically disables the LoadBalancer type Service mode. They are mutually exclusive."* → drops the gateway VIPs `.240`/`.241` (cluster-wide, both gateways).
- *"Host network mode is not compatible with TCPRoute and UDPRoute."* → breaks the `ssh:2222` TCPRoute that Flux's `GitRepository` depends on.
- `cilium/cilium#45913`: TLS passthrough on a non-standard port (8443) is **never bound** on 1.19.x; traffic collapses onto 443 via SNI. Fixed only in 1.20 (`#44889`). Our F2 lane is exactly that shape.
- The feature's stated intent is environments *without* a usable LoadBalancer. We have one (L2 + LB IPAM). Rejected as Option A in ADR-083.

## The fix that was chosen

ADR-083 — node-local consumption via the app's Service ClusterIP:

- Node resolves the app hostname to the app's ClusterIP (per-name override: `/etc/hosts` on the node, or a per-client view in Blocky), keeping the hostname for SNI/TLS validation.
- Envoy is bypassed entirely; the node never hairpins into its own ingress VIP.
- Port alignment when app port ≠ gateway port (e.g. Forgejo `3000` vs `9443`): add a Service port mapping or use the app port in node tooling.
- The Gateway VIP stays the canonical path for LAN/external clients.

Verified for Forgejo: `forgejo-forgejo-http` ClusterIP `10.43.122.247:3000` (HTTPS, wildcard cert `*.athanor.local`) returns `200` from the node with SNI preserved. The registry is served by the same pod (no separate registry Service).

## Consequences / rules of thumb

- **Never assume the node can reach its own Gateway VIP for L7.** If a node process needs an app, use the app's ClusterIP.
- **L4 frontends with real backends are fine from the host** (socket-LB rewrites them). L7 frontends are not.
- **`gatewayAPI.hostNetwork.enabled` is not the escape hatch** for host access on this cluster — see ADR-083 Option A.
- **Probe scheme must match the served protocol** (readinessProbe `httpGet scheme` vs app TLS). A mismatch (`HTTP` probe against an HTTPS app) returns `400`, the pod goes `0/1`, endpoints disappear, and Flux `GitRepository` fetches time out — that was the deadlock unblocked by `31f9756`.

## Related

- ADR-050 (Gateway API via LoadBalancer Services) — reaffirmed.
- ADR-083 (Node-Local Consumption of In-Cluster Services via ClusterIP) — the chosen standard.
- `docs/guides/gateway-49297-world-workaround.md` — F2 TLS-passthrough lane and Gap 2/3/4.
- `odd/tasks/fix-gateway-403.md` — SSOT for live state and revert order.
- Upstream: `cilium/cilium#49297` (ingress→world 8→2 deny), `cilium/cilium#45913` (passthrough on non-standard port, fixed in 1.20).

## Véase también

Dos modos de fallo DIFERENTES en el mismo vecindario host-netns↔Gateway:

- `docs/research/postmortem-2026-11-04-gateway-proxy-return.md` — outage total del ingreso HTTPS (503 a 5.0s) por reply de proxy ruteado a `cilium_host` en vez de entregado al socket (`fwmark 0x80b00`, sin regla de egress-proxy sin cifrado). El pod y el listener estaban sanos; este TIL trata del alcance del host, aquél del retorno del proxy.
- `docs/adr/110-host-level-datapath-state-outside-gitops.md` — cómo se declara, verifica y retira el estado de datapath a nivel de host (la `ip rule` es su primera instancia) que GitOps no puede poseer.

## CORRECTION (2026-10-17, later the same day) — the node DOES reach this Gateway's L7 listeners

The table above was measured while `CiliumEnvoyConfig/kube-system/cilium-gateway-internal-gateway`
was being **dropped whole** by the agent (duplicate xDS resource name — see
`2026-10-17-cilium-cec-duplicate-resource-name-drop.md`). With no CEC ingested there was no
Envoy listener and the VIP's L7 ports were dead **for every client**, not just for the node.
The "no ARP entry from the host" observation was a symptom of that blackout, not of a
host-namespace limitation.

Measured again from this same node host netns after the CEC fix landed (`7e8eacf`):

| Path from node host netns | Result |
|---|---|
| `192.168.100.241:443` with `--resolve forgejo.athanor.local` | `HTTP/2 403`, `server: envoy`, body `Access denied`, in 2.5 ms |
| `192.168.100.241:9443` (the F2 passthrough lane) | TCP connect + ClientHello, then RST |
| `192.168.100.241:2222` | full SSH handshake |

That `403` is an **Envoy** response, so the packet demonstrably reached the L7 frontend from
the host namespace. Revised rule of thumb: *the node can reach the Gateway's L7 listeners;
during the blackout those listeners simply did not exist.* The `403` is the separate
`#49297` deny, and it hits **every** client identity — node (`host`), a pod, and even a pod
the CNP explicitly allows — see `odd/tasks/fix-gateway-403.md` (CEC-7-verdict).

Consequence for ADR-083: its "the node cannot reach the Gateway L7 by construction" premise
is falsified. Consuming apps via ClusterIP may still be a sound standard (no hairpin, no VIP
dependency), but it should stand on its own merits rather than on that premise.
