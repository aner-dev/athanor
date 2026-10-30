# ADR-103: LoadBalancer-Only Standard for External Services (NodePort Rejected)

## Status

**Proposed**

- **Date:** 2026-10-29
- **Deciders:** Aner
- **Technical Domain:** Networking / Services (also Conventions)

## Context

During the headscale-access incident (Oct 2026) the TS2021 Noise upgrade
(`Upgrade: tailscale-control-protocol`) was found to die at the Gateway
Envoy (403, only `websocket` in `upgradeConfigs`), blocking all enrollments
via the TLS edge. The fastest probe was an imperative NodePort Service
(`headscale-plaintext` `:30443` → `:8080`, raw TCP, no Envoy), which proved
the control plane healthy and enrolled the first Linux + Android nodes via
`http://<node>:30443`. The probe worked — and immediately raised the
question it should: NodePort is node-wide, unpooled, unannounced, and
invisible to every edge convention this repo runs (LB IPAM, L2
announcements, per-service VIPs). Related: ADR-050 (Gateway API via
LoadBalancer Services), ADR-083 (node-local consumption via ClusterIP —
LB stays the exposure mode). No written NodePort rule existed
(`docs/conventions` grep: zero matches); de-facto practice was already
100% LoadBalancer on external Services.

## Decision

1. Every externally-reachable Service (LAN or internet) is `type:
   LoadBalancer` with a static `loadBalancerIP` from `athanor-lan-lb-pool`
   plus label `athanor.io/l2-announced: "true"` (pool IPAM selector and L2
   opt-in in one label), and `allocateLoadBalancerNodePorts: false` unless
   node ports are explicitly wanted.
2. `type: NodePort` is allowed ONLY as a time-boxed incident probe (hours):
   imperative, ungitted, tracked to convert-or-delete. It is never
   committed.
3. Normative detail lives in `docs/conventions/lb-over-nodeport.md`
   (rationale, trade-offs, example); this ADR records the decision.

## Consequences

- **Good:** one edge mechanism (IPAM + L2 + policy see every VIP); no
  node-wide high-ports; clean URLs (`:80`, no `:30443` warts); LB
  TCP-forward is provably as transparent as NodePort for non-HTTP
  protocols (Noise verified identical via both, 2026-10-29).
- **Costs:** pool VIPs are finite (15 in `.240–.254`); while the L2
  responder is silent (Oct 2026 incident) new VIPs need the same manual
  `/32` as existing ones; migrating enrolled consumers to a new URL costs
  a per-node re-enrollment ceremony (cheap at 1–2 nodes — reason to do it
  early, never after fleet growth).
- **Not covered:** LB does not fix L7-edge behavior (Envoy still kills
  non-websocket upgrades — separate Workstream B) and does not expose UDP
  the pod doesn't publish (embedded DERP STUN `:3478` needs a chart-level
  port first). Migration is hygiene, not a data-path upgrade.
