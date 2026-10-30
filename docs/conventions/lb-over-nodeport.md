# LB over NodePort (external Services)

External Services (anything reachable off-cluster: LAN or internet) MUST be
`type: LoadBalancer`. `type: NodePort` is forbidden as a steady state.

## Rule

- New externally-reachable Service → LoadBalancer with a static
  `loadBalancerIP` from `athanor-lan-lb-pool` (`.240–.254`; check free with
  `ping` + `ip neigh`, IPs are first-come) + label
  `athanor.io/l2-announced: "true"` (pool IPAM selector AND L2-announcement
  opt-in — one label does both).
- If the Service must NOT open node high-ports, set
  `allocateLoadBalancerNodePorts: false` explicitly (Cilium LB IPAM keeps a
  NodePort allocation otherwise — this bit us on `headscale-plaintext`,
  where `:30443` survived the NodePort→LB conversion until patched out).
- NodePort is allowed ONLY as a time-boxed incident probe (hours, not days):
  imperative `kubectl create service nodeport`, ungitted, with a tracking
  task to convert-or-delete. It must never be committed.

## Why (rationale)

1. **One mechanism for the edge.** Every external VIP already flows through
   Cilium LB IPAM + L2 announcements + NetworkPolicies. A NodePort is a
   second, unmanaged entrypoint (node-wide high port, no pool accounting,
   invisible to the L2-announcement selector).
2. **Functional parity where it matters.** LB TCP-forward is raw TCP
   (BPF DNAT, no HTTP processing) — identical transparency to NodePort.
   Proven: TS2021 Noise (`Upgrade: tailscale-control-protocol`) enrolls
   fine via `headscale-plaintext` LB `:80` after migrating off NodePort
   `:30443` (2026-10-29, same backend, same client).
3. **Cleaner posture.** NodePort opens the port on EVERY node interface;
   LB exposes exactly `VIP:port`. High-ports also collide across Services
   (manual allocation, no IPAM).

## Trade-offs (honest)

- LB needs a pool VIP (finite: 15 in `.240–.254`) + L2 working. While the
  L2 responder is silent (post-reboot incident, Oct 2026), new VIPs need
  the same manual `/32` workaround as existing ones — no worse, no better.
- Migrating an enrolled consumer to a new URL costs a re-enrollment
  ceremony per node (phone taps + fresh pre-auth key). Cheap with 1–2
  nodes; do it early, never after fleet growth.
- LB does NOT fix L7-edge behavior (Gateway Envoy still 403s non-websocket
  upgrades) and does NOT expose UDP the pod doesn't publish (embedded DERP
  STUN `:3478`/udp needs a chart-level port first). LB is hygiene, not a
  data-path upgrade — see TIL 2026-10-29-tailscale-android-silent-death.

## Example

`apps/headscale/base/service-plaintext.yaml`: LB `.244`, `port: 80 →
targetPort: http`, `loadBalancerIP` static, `allocateLoadBalancerNodePorts:
false`, pool label. Clients use `http://192.168.100.244` (plaintext,
bypasses Gateway Envoy for Noise); `server_url` stays `https`.
