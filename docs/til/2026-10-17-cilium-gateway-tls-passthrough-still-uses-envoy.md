# TIL: Cilium Gateway `TLS` + `Passthrough` still routes through cilium-envoy — only `protocol: TCP` is datapath-only

Date: 2026-10-17

## Context

Cilium 1.20.x, Gateway API (`io.cilium/gateway-controller`), host-networked `cilium-envoy`
DaemonSet, single-node k3s. One internal Gateway serves an HTTPS listener (`websecure`,
`tls.mode: Terminate`) plus a dedicated lane added as a workaround for
[cilium#49297](https://github.com/cilium/cilium/issues/49297) — the upstream bug where every
HTTPRoute on the Gateway answers `403 Access denied` with `identity 8->2, verdict Denied`.

The workaround's own premise, written into the CNP comment, was *"PURE L4 BY DESIGN:
passthrough carries opaque TLS bytes"*. It did not work: the lane accepted TCP, received the
ClientHello, then reset the connection.

## Surprise

`protocol: TLS` + `tls.mode: Passthrough` is **not** a datapath-only construct. The agent
still programs cilium-envoy for it — a `tls_inspector` listener filter plus SNI-matched
`tcp_proxy` filter chains, visible in `CiliumEnvoyConfig/<gateway>` as a listener
`filterChains` entry with `filterChainMatch.serverNames: ["forgejo.athanor.local"]` — and it
is that proxy which evaluates (and here denies) the upstream hop to the backend.

Signature of a denial *above* the datapath: the TCP connection is accepted, the ClientHello
is written, and then `curl` reports `Recv failure: Connection reset by peer`, while
`cilium-dbg monitor --type drop` shows **nothing at all**. A datapath policy denial would
emit a drop event; an Envoy-side denial cannot.

A plain `protocol: TCP` listener is different: served by the datapath, with **no Envoy
configuration whatsoever**. Proof from the same Gateway — the `ssh` listener on `:2222` has
zero entries in the CEC and carries traffic end to end (`ssh -p 2222 git@<vip>` reaches
Forgejo and completes the handshake). The trade-off is that a TCP listener does no SNI
matching: one backend for the whole port.

## What to do next time

- Need a lane that truly bypasses the Envoy/L7 path? Use `protocol: TCP` + a `TCPRoute`.
  Do not reach for `TLS` + `Passthrough` assuming the name means "opaque bytes, no proxy".
- Before declaring "there is no listener", enumerate the CEC's `Listener` resources and walk
  their `filterChains` (camelCase keys — `filterChains`, `listenerFilters`, not snake_case).
  A missing `listener-<port>` does not imply a missing lane: SNI `tcp_proxy` chains can live
  on an unnamed listener. Conversely, a listener that exists may still be reachable by nobody.
- `curl` RST after ClientHello + an empty `monitor --type drop` ⇒ look at Envoy, not the
  datapath. The opposite (drop events) points at policy in the datapath.
- Verify a workaround's claim by probing a *different client identity*: an identity the CNP
  explicitly allows must be tested too, otherwise an allow-list gap masquerades as the bug
  under investigation.

## Related

- `2026-10-17-cilium-cec-duplicate-resource-name-drop.md` — the blackout that made every L7
  port look unreachable, from any client.
- `2026-10-17-cilium-gateway-l7-unreachable-from-node-host-netns.md` — superseded premise;
  read its CORRECTION section.
- `odd/tasks/fix-gateway-403.md` — SSOT for live state, the F2/F3 lane and the revert order.
- Upstream: `cilium/cilium#49297`.
