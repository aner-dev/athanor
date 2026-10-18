# ADR-083: Node-Local Consumption of In-Cluster Services via ClusterIP

## Status

Proposed

## Date

2026-10-17

## Deciders

DevOps / Platform Engineering

## Technical Domain

Networking (Cilium), Gateway API, Load Balancing, GitOps, Node Operations

## Related ADRs

- ADR-026 (Gateway API + Wildcard Certs in kube-system) — Gateway placement and TLS certificate axis
- ADR-050 (Gateway API via LoadBalancer Services) — reaffirmed, not superseded; this ADR adds its node-local corollary
- ADR-056 (Gateway Strategy Consolidation) — Proposed
- ADR-069 (Runner Direct Service Bypass Gateway) — complements: east-west off the gateway, same spirit

## Context and Problem Statement

The `athanor` Gateway VIP (`192.168.100.241`, `internal-gateway`) is the external/LAN entry point for UIs, APIs and the OCI registry. It is served by Cilium Envoy on the L7 path: packets arrive on `eth0`, are redirected by TPROXY into the Envoy pod, and routed by SNI/HTTP host. The backend CNPs allow `ingress` + `world` on the route ports (workaround for upstream `cilium/cilium#49297`).

A process running in the **node's host network namespace** (podman, `tea`, cron jobs, git) cannot consume those L7 listeners:

- `host → 192.168.100.241:443` and `:9443` → **FAIL** (no neighbour/ARP attempt is even recorded; the connection is refused before L2 resolution, because the L7 frontends have no LB backend for socket-LB to rewrite).
- `host → 192.168.100.241:2222` (TCPRoute, L4, real backend) → **OK**.
- `host → 192.168.100.242:53` (blocky VIP, L4, real backends) → **OK**.
- `host →` any app ClusterIP (`forgejo 10.43.122.247:3000`, `blocky 10.43.174.174:53`, `cert-manager-webhook 10.43.91.106:443`, `blackbox 10.43.166.227:9115`) → **OK**.

So L2 announcements and node→VIP reachability are fine. Only **Envoy-served L7 listeners on the VIP are unreachable from the host netns**, by construction of the L7 data path (Envoy is a pod reached only via TPROXY on the packet-arrival path).

The obvious lever — `gatewayAPI.hostNetwork.enabled: true` — was evaluated against the upstream documentation and rejected (see below). It is not a fix for this problem; it replaces the exposure model.

## Decision Drivers

* Node-local tooling (`podman login/push`, `tea`, cron, git) must reach in-cluster apps without hairpinning into the Gateway VIP.
* The Gateway VIP contract (`*.athanor.local → 192.168.100.241`, L2-announced, LB-IPAM-allocated) must stay intact for LAN/external clients — it is the single, stable north/south endpoint.
* The node is a cluster member: in-cluster addressing (ClusterIP) is the correct consumption path for it.
* Avoid a Cilium version migration or a gateway re-architecture just to give the node local access.
* Keep the workaround for upstream `cilium/cilium#49297` reversible and scoped.

## Considered Options

### Option A — Enable Gateway API host network mode (`gatewayAPI.hostNetwork.enabled: true`)

Upstream docs (Cilium 1.16+): *"Enabling the Cilium Gateway API host network mode automatically disables the LoadBalancer type Service mode. They are mutually exclusive."* Further: *"Host network mode is not compatible with TCPRoute and UDPRoute."* and the listener binds on `0.0.0.0`/`::`. A known bug (`cilium/cilium#45913`, fixed only in 1.20 via `#44889`) makes a TLS-passthrough listener on a non-standard port (8443) never bind, collapsing traffic onto 443 via SNI. The feature's stated intent is environments *without* a usable LoadBalancer.

**Rejected.** It is a different exposure model, not a fix for host access: it drops the gateway VIPs (`.240`, `.241` — cluster-wide, both gateways), breaks the `ssh:2222` TCPRoute that Flux's `GitRepository` depends on, breaks the `:9443` F2 passthrough lane on 1.19.x, and invalidates the `*.athanor.local → .241` DNS contract. It would be a migration with three preconditions (Cilium ≥ 1.20, SSH off the Gateway, `:9443` re-architecture), not a switch.

### Option B — Consume apps through the Gateway VIP from the node

Keep using `forgejo.athanor.local:9443` etc. from the node. **Impossible today**: host-netns processes cannot reach Envoy-served L7 listeners on the VIP (verified above). Rejected by evidence.

### Option C — Consume apps through their Service ClusterIP from the node

The node resolves the app hostname to the app's ClusterIP (per-name override: `/etc/hosts` on the node, or a per-client view in Blocky) and keeps the hostname for SNI/TLS validation. The app's own Service and certificate are reused; Envoy is bypassed entirely.

**Chosen.**

## Decision Outcome

1. **Keep Gateway API exposure on LoadBalancer VIPs.** Reaffirm ADR-050. `gatewayAPI.hostNetwork.enabled` stays `false`. Do not enable it to solve host-local access.
2. **Node-local (host-netns) consumption of in-cluster apps MUST use the app's Service ClusterIP**, never the Gateway VIP. Name resolution on the node is overridden per app so the hostname is preserved (SNI + certificate validation).
3. **Port alignment.** When the node-local port differs from the LAN port (e.g. app `3000` vs gateway `9443`), either the node tooling uses the app port, or the Service gains a port mapping (`9443 → targetPort http`) so node and LAN configurations stay identical. Document which is chosen per app.
4. **Node-local access is a parallel path.** It bypasses gateway-level routing, `X-Forwarded-For` and any policy enforced at the gateway. Acceptable for node-local operations only; document it per app so it is not mistaken for the canonical path.

For Forgejo this is already verified working: `forgejo-forgejo-http` ClusterIP `10.43.122.247:3000` (HTTPS) returns `200` from the node host netns with SNI `forgejo.athanor.local`, and the registry is served by the same pod (no separate registry Service), so `registry.athanor.local` maps to the same ClusterIP. The wildcard certificate `forgejo-server-wildcard` (`*.athanor.local`) keeps TLS validation intact.

## Positive Consequences

* Node operations (`podman login/push`, `tea`, cron, git) work without hairpinning into the Gateway VIP.
* No change to the VIP, L2 announcement, LB IPAM or DNS contract for LAN/external clients.
* No Cilium migration, no gateway re-architecture, no new host ports.
* Reuses the app's own Service and certificate; TLS validation is preserved.
* The hostNetwork-mode rejection is now grounded in upstream evidence (TCPRoute incompatibility, `#45913`), not just preference.

## Negative Consequences

* A per-name resolution override is required on the node (`/etc/hosts`, or a per-client view in Blocky). A wildcard cannot fan out to N different ClusterIPs.
* Port mismatch friction (`3000` vs `9443`) unless a Service port mapping is added.
* A parallel access path exists and must be documented per app, or it becomes an undocumented footgun.
* It does **not** give the node access to the Gateway itself — only to apps. Anything that genuinely needs the gateway (e.g. an HTTPRoute-only backend) still cannot be reached from the host netns.
* The node's trust store must carry the homelab root CA for TLS verification; otherwise tooling runs with `--tls-verify=false` (as today for the LAN path).

## Consequences for Repository Design

* Do **not** set `gatewayAPI.hostNetwork.enabled: true` to solve host-local access. Keep it `false`.
* When a node-local path is added for an app, add a short note in that app's docs/runbook (port, target ClusterIP, resolution method) and a CNP check: verify the host identity is allowed to the app port (verified working for Forgejo `:3000` today; add `host` to the relevant ingress rule if a future app denies it).
* `gatewayAPI.hostNetwork.enabled` and its blockers are now documented here and in ADR-050; future proposals to flip it must address the three preconditions (Cilium ≥ 1.20, SSH off the Gateway, `:9443` re-architecture).

## Follow-ups (candidates for their own ADR/convention)

* **Probe scheme must match the served protocol.** The Flux deadlock root cause was a readinessProbe using `httpGet scheme: HTTP` against a Forgejo serving HTTPS on `:3000` → `400` → `0/1 Ready` → no endpoints → `GitRepository` fetch timeout. Standard: after any protocol change, re-verify the probe scheme. Candidate for a convention doc or a small ADR.
* **Probe degradation during a passthrough bypass.** During F2 the blackbox probe runs `tcp_connect` and loses content (Gap 4). Document the degraded monitoring contract for any future passthrough lane.
* **Implement the Forgejo node-local path** (hosts entry + optional `9443 → 3000` Service port) and the crontab pointing at the long-lived checkout with `NTFY_URL` (W2), after `31f9756` lands on `main`.

## References

* ADR-026, ADR-050, ADR-056, ADR-069
* `docs/guides/gateway-49297-world-workaround.md` (F2 passthrough lane, Gap 2/3/4)
* `odd/tasks/fix-gateway-403.md` (SSOT for live state and revert order)
* Cilium docs: Gateway API → Host network mode (supported since 1.16; mutually exclusive with LoadBalancer mode; incompatible with TCPRoute/UDPRoute)
* Upstream: `cilium/cilium#45913` (TLS passthrough on non-standard port never binds on 1.19.x; fixed by `#44889` in 1.20); `cilium/cilium#49297` (ingress→world 8→2 deny)
* Live verification 2026-10-17: host→VIP `:443`/`:9443` FAIL; host→VIP `:2222` OK; host→blocky VIP `:53` OK; host→app ClusterIPs OK; `curl -sk https://10.43.122.247:3000/` → `200` with SNI `forgejo.athanor.local`.
