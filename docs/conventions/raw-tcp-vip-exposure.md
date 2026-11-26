# Raw-TCP Services on a Static LoadBalancer VIP

**Applies when** a non-HTTP service must be reachable from outside the cluster and
its client validates the server by a **pinned certificate or fingerprint**, so any
hop that terminates or re-originates TLS in the path breaks the client.

This document closes a gap left by two neighbours: [lb-over-nodeport](lb-over-nodeport.md)
owns the VIP mechanics (pool, label, NodePort ban) but says nothing about naming, and
[dns-subdomains](dns-subdomains.md) binds every `*.athanor.local` name it describes to
the Gateway `HTTPRoute` path. Both are silent on a service that must never touch a
Gateway. Certificate classes are defined in
[certificate-authority-classes](certificate-authority-classes.md); the first instance of
this pattern is the SimpleX relay pair
([ADR-153](../adr/153-dedicated-per-service-ca-and-tailnet-static-vip.md),
`odd/tasks/smp-relay-pilot.md`).

## 1. The rule

A pinned raw-TCP service is exposed as:

- Service `type: LoadBalancer` with a static address from the LAN pool
  `192.168.100.240-254`, requested through Cilium LB IPAM:
  annotation `lbipam.cilium.io/ips: "<ip>"` (mold
  `apps/forgejo/base/helm-release.yaml:211-217`, `.243:2222`). The same annotation
  plus `lbipam.cilium.io/ip-pool: athanor-lan-lb-pool` appears at
  `apps/headscale/base/haproxy/helm-release.yaml:180-185`; the older
  `loadBalancerIP:` field spelling is still what `apps/headscale/base/service-plaintext.yaml:21`
  uses. New Services use the annotation.
- label `athanor.io/l2-announced: "true"` — pool selector and L2-announcement opt-in
  in one label ([lb-over-nodeport](lb-over-nodeport.md)), plus
  `allocateLoadBalancerNodePorts: false` unless the Service genuinely needs node
  high-ports.
- **The pod terminates its own TLS.** The certificate and its private key belong to
  the workload, never to the Gateway.
- **No `HTTPRoute`. No Gateway listener. No DNS name is required.** Each of the three
  adds an L7 or SNI-matching hop, which is exactly what the pin cannot survive.

Canonical mold: `apps/headscale/base/service-plaintext.yaml:12-34` — LB, static VIP,
raw TCP, "no TLS, no Envoy", chosen there for a structurally similar reason (TS2021's
`Upgrade` header does not survive an HTTP hop).

## 2. Naming

A `*.athanor.local` name is **optional and human-facing only**.

- When one is used it needs an explicit Blocky record, because the wildcard answers
  `.241` (the internal Gateway). Precedent for an explicit-over-wildcard entry
  pointing at a different VIP:
  `infrastructure/controllers/extended/networking/blocky/base/config.yaml:104-111`,
  `vpn.athanor.fyi: 192.168.100.245`. The `*.athanor.local` wildcard row itself is in
  [dns-subdomains](dns-subdomains.md).
- A name is **never the client-facing address** when the client can be off-LAN:
  `.local` returns NXDOMAIN in public DNS (ADR-146:14-16); split DNS exists only for
  tailnet clients that accepted the restricted nameserver and it keeps the device's
  own resolver primary (`override_local_dns: false`, ADR-146:40); and LAN names only
  resolve once the subnet router is in play (`docs/guides/tailscale-usage.md:70`).
  The client therefore embeds `<VIP>:<port>` — plus, for a fingerprinted protocol, the
  fingerprint and whatever credential the address format itself carries.
- A name that resolves to the internal Gateway is worse than no name: the client
  connects to an Envoy listener whose certificate is not the pinned one, and the
  failure surfaces as an opaque handshake error, not a DNS error.

## 3. What not to do, and the measurement behind it

- **`protocol: TLS` + `tls.mode: Passthrough` still traverses Envoy.** It is not a
  datapath-only construct: the agent programs a `tls_inspector` listener filter plus
  SNI-matched `tcp_proxy` chains, and that proxy evaluates (and can deny) the upstream
  hop — the signature is the TCP connect being accepted, the ClientHello written, then
  `Recv failure: Connection reset by peer` with an empty `cilium-dbg monitor --type drop`.
  Only a plain `protocol: TCP` listener is served by the datapath with **no Envoy
  configuration whatsoever** (`docs/til/2026-10-17-cilium-gateway-tls-passthrough-still-uses-envoy.md:19-34`).
- **The Gateway TCP workaround is not a substitute.** It is explicitly temporary
  (`docs/conventions/gateway-tcp-workaround.md:3`), one dedicated port per app with no
  SNI routing, and it exists to clear a 403 on `*.athanor.local` L7 routes
  (`:36-38`). It buys a working port, not a pinned path, and it spends a global port
  the app then owns forever.
- **`internal-gateway/websecure` can never front a pinned service.** That listener is
  `HTTPS:443` with `tls.mode: Terminate`
  (`infrastructure/controllers/core/networking/cilium/base/networking/gateways/internal/gateway-internal.yaml:25-36`):
  it presents `athanor-internal-wildcard-tls`, not the service's CA. Fronting a
  pinning service there is a guaranteed client-side mismatch.

## 4. Policy

`fromEntities: [world, host]` on the exact port(s), in the app's own CNP. Mold:
`apps/forgejo/base/networking/cnp.yaml:151-160` (the `.243:2222` SSH lane). Never
`rules.http` on this lane — an L7 rule re-introduces the proxy the design removed, and
this repo has no admissible `toFQDNs` peer form for egress either
([ADR-122](../adr/122-l7-dns-egress-standard.md)).

Cilium matches `toPorts` **after** DNAT, so list the container port(s) the pod actually
listens on, not only the Service port (that is why the forgejo mold names both `22` and
`2222`).

The port is not an identity-plane gate: [ADR-119](../adr/119-identity-plane-authelia-hybrid-sso.md):49
records that the L4 lanes stay outside Authelia by design, because their clients cannot
present a cookie. Do not add a forward-auth filter to a raw-TCP lane — it has no HTTP
request to authenticate.

## 5. How to verify

From **outside** the cluster:

1. `openssl s_client -connect <vip>:<port> -showcerts` presents the service's own chain:
   issuer = the service CA, not the Athanor intermediate, and the pinned fingerprint
   appears in it.
2. The session completes with no `Host` header and no HTTP status anywhere in the path.
3. No Envoy access-log line exists for that traffic. A datapath-served TCP port has zero
   entries in the Gateway's `CiliumEnvoyConfig`
   (`docs/til/2026-10-17-cilium-gateway-tls-passthrough-still-uses-envoy.md:30-34`) — a
   listener appearing there is the regression to look for.

A TCP connect alone proves nothing here: the failure mode this convention exists to
prevent is a handshake that gets far enough to look healthy and then resets.

## 6. Related

- `docs/conventions/lb-over-nodeport.md` — VIP pool, label, NodePort ban (mechanics).
- `docs/conventions/dns-subdomains.md` — names and the Gateway wildcard (the plane this
  document deliberately stays out of).
- `docs/conventions/certificate-authority-classes.md` — the `client-pinned` class a
  service on this lane uses.
- `docs/conventions/gateway-tcp-workaround.md` — the temporary L4 workaround this lane
  is not.
- `docs/adr/153-dedicated-per-service-ca-and-tailnet-static-vip.md` — the decision that
  created the first instance (SimpleX SMP + XFTP, `.246:5223` / `.246:8443`).
- `odd/tasks/smp-relay-pilot.md` — the pilot whose T10 produced this document.
