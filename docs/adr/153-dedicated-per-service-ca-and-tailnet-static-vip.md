# ADR-153: Dedicated per-service CA and tailnet-only static VIP for the SimpleX relay pair

## Status

Proposed

- **Date:** 2026-11-26
- **Deciders:** Aner
- **Technical Domain:** Security / PKI / Networking
- **Related ADRs:** ADR-021 (issuer topology), ADR-026 + ADR-050 (Gateway exposure), ADR-103 (LoadBalancer-only for external Services), ADR-119 (identity plane, L4 lanes excluded), ADR-145 (one strict-local class for the relay's durable state), ADR-146 (split DNS on the tailnet)

## Context

The pilot replaces WhatsApp with a self-hosted SimpleX relay pair — `smp-server` for
message queues, `xftp-server` for file chunks — addressing itself as
`smp://<fingerprint>:<password>@host:port`. Nothing in that address is a domain name:
the client's identity check is a **fingerprint of the server's CA**, embedded in the
address at onboarding (`odd/tasks/smp-relay-pilot.md`, S1-S5, S7).

The cluster already runs a shared PKI: `pki_root` (10 years) signing `pki_int`
(~2.5 years), with the roles `athanor-dot-local`, `cilium-hubble-pki` and `k8s-webhooks`
(`tofu/openbao/base/pki.tf:5-21`, `:81-134`). Signing the relay there is the obvious
shortcut and it is the wrong one. The client pins a CA fingerprint, so signing with the
shared intermediate silently rewrites the pin's claim from *"this exact relay"* to
*"anything this PKI signed"* — and `k8s-webhooks` carries `allow_any_name = true`
(`:125`), which makes that literal rather than rhetorical. On top of the blast radius,
rotating a 2.5-year intermediate would strand every pinned client at the same instant.
The three certificate classes and their rotation semantics are recorded in
`docs/conventions/certificate-authority-classes.md`; no ADR had described the OpenBao PKI
plane, and ADR-021 governs issuer topology only.

Exposure is a second, independent constraint. The wildcard `*.athanor.local` answers
`.241`, the internal Gateway, whose `websecure:443` listener terminates TLS with
`athanor-internal-wildcard-tls`
(`infrastructure/controllers/core/networking/cilium/base/networking/gateways/internal/gateway-internal.yaml:25-36`) —
not the pinned certificate. The L4 workaround is no escape either: `protocol: TLS` +
`tls.mode: Passthrough` still traverses Envoy
(`docs/til/2026-10-17-cilium-gateway-tls-passthrough-still-uses-envoy.md:19-34`), and the
`protocol: TCP` lane is temporary, one port per app and SNI-less
(`docs/conventions/gateway-tcp-workaround.md:3,36-38`). Off-LAN the name fails as well:
`.local` is NXDOMAIN in public DNS, split DNS serves only tailnet clients that accepted
the restricted nameserver while keeping the device resolver primary
(`override_local_dns: false`, ADR-146:40), and LAN names need the subnet router in play
(`docs/guides/tailscale-usage.md:70`). A footprint-blind assumption here would work on
the LAN and fail exactly where the phone spends most of its time.

## Decision

1. **One dedicated CA per pinned service.** `smp` and `xftp` each get their own CA and
   their own server certificate, created exactly once by that service's init ceremony.
   SimpleX `init` generates an offline CA plus an online server certificate and clients
   pin the CA fingerprint, so a second `init` re-onboards every client; the log directory
   is the only irreplaceable state (`odd/tasks/smp-relay-pilot.md`, S7). Two services
   means two CAs, two fingerprints, and independent rotation.
2. **The CA private key lives outside the cluster**, in the OpenBao host plane, with
   offline custody as the fallback. It is never a Kubernetes Secret, and the ceremony
   that creates it also deletes it from the pod volume: the running pod must not be able
   to read it, and a volume snapshot must not capture it.
3. **One static VIP per relay, raw TCP, no name.** `192.168.100.246` for SMP (`5223`) and
   `192.168.100.247` for XFTP (`8443`), each Service `type: LoadBalancer` requesting its
   address through `lbipam.cilium.io/ips` and carrying `athanor.io/l2-announced: "true"`, per
   ADR-103 and `docs/conventions/lb-over-nodeport.md`. Both were verified free against the
   allocated pool map (`.240`-`.245` taken) on the branch base. One VIP per Service rather
   than two ports on one address: IP sharing across Services leans on LB IPAM share
   semantics and on two L2 announcements of the same address, neither proven here, and the
   pool has free addresses.
4. **No DNS name, no Gateway listener, no `HTTPRoute`.** The client-facing address is
   `<VIP>:<port>` plus the fingerprint. Mechanics, the naming rule for a human-facing
   alias, what not to do and how to verify are in
   `docs/conventions/raw-tcp-vip-exposure.md`.
5. **The identity plane stays out.** ADR-119 excludes the L4 lanes by design because their
   clients cannot present a cookie (`docs/adr/119-identity-plane-authelia-hybrid-sso.md:49`).
   No Authelia filter, no forward-auth hop, no cookie domain.
6. **The address is a credential.** `smp://<fingerprint>:<password>@host` embeds the
   queue-creation password; it never enters git, a transcript, or a log line. Provisioning
   that payload follows the existing secret-contract lane and is not decided here.

## Considered Options

- **Sign the relay with the shared `pki_int` intermediate.** Rejected: it degrades the
  pin from "this exact server" to "anything my PKI signed" (with `allow_any_name = true`
  that is literal), it couples one intermediate rotation to every pinned client at once,
  and it puts the relay's identity in the same trust domain as admission webhooks.
- **`https://smp.athanor.local` through the internal Gateway.** Rejected on three
  independent counts: SMP is not HTTP; the `websecure` listener terminates with a
  certificate the client did not pin; and `.local` does not resolve off-LAN.
- **Public exposure now** (VPS L4 front end, or Cloudflare Tunnel). Rejected for this
  pilot: a tunnel is L7 and strips the very upgrade semantics that make raw TCP work, a
  VPS front end is a second host to own and secure, and the pilot's first job is to prove
  the transport between the operator's own devices. The escape hatch stays available as a
  separate decision, gated on the pilot's acceptance evidence.
- **ClusterIP only, reached by port-forward for tests.** Rejected as the steady state: it
  is unreachable from the phone, which is the client that matters.

## Consequences

### Positive

- The relay's identity is its own: losing or rotating something in the cluster PKI cannot
  strand the operator's devices, and nothing else signed by `pki_int` can satisfy the pin.
- No new DNS surface, no Gateway listener, no certificate in `kube-system` for this
  workload — the whole exposure is one Service, one L2 label and one L4 policy.
- Re-issuing the server certificate from the surviving CA is invisible to clients: the
  pinned fingerprint does not change.

### Negative / Trade-offs

- **Two more CA keys to custody.** They are the availability story: losing one is a
  re-onboarding event for every client of that service, not routine maintenance.
- **A CA per service does not scale into a PKI.** Two is fine; ten would be a smell and
  the pattern should be revisited before it becomes the default for "anything with a
  fingerprint".
- **The address is not portable.** Moving the VIP or changing a port re-onboards clients,
  because the address is embedded in every device. `.246:5223/:8443` is therefore treated
  as a stable allocation, not a convenience.
- **No name means no comfort.** An operator debugging this cannot `curl` a hostname; the
  verification is a TLS handshake to an IP with the pinned fingerprint compared by hand.

## Revisit triggers

- The pilot's acceptance evidence exists and the operator wants off-LAN reach from a
  network that cannot join the tailnet → a public raw-TCP front end becomes its own ADR.
- A third pinned service appears → decide whether per-service CAs stay the pattern or
  whether a narrow intermediate with `allowed_domains` and no `allow_any_name` is cheaper
  than N custody ceremonies.
- The OpenBao PKI plane grows a client-pinned role → revisit §Decision 1 and
  `docs/conventions/certificate-authority-classes.md` §4 together, never one alone.

## References

- `odd/tasks/smp-relay-pilot.md` — the pilot, its specs S1-S7 and tasks T4/T5/T6/T9/T10/T11.
- `docs/conventions/certificate-authority-classes.md` — browser-trusted / cluster-internal /
  client-pinned, plus custody and rotation rules.
- `docs/conventions/raw-tcp-vip-exposure.md` — how a pinned raw-TCP service is exposed.
- `docs/conventions/lb-over-nodeport.md`, `docs/conventions/dns-subdomains.md` — the planes
  this decision composes without changing.
- `tofu/openbao/base/pki.tf` — the shared PKI this decision declines to use.
