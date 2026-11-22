# ADR-136: Public TLS termination at headscale for a single tailnet URL

- **Status:** Superseded by ADR-137
- **Date:** 2026-11-22
- **Deciders:** Aner
- **Technical Domain:** Networking / Gateway / VPN / TLS
- **Related ADRs:** [ADR-026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md), [ADR-050](050-standardize-cilium-gateway-api-exposure-through-load-balancer-services.md), [ADR-064](064-headscale-deployment-decisions.md), [ADR-083](083-node-local-consumption-via-clusterip.md)

## Context

`vpn.athanor.fyi` is the public control-plane URL of the tailnet (ADR-064).
Since 2026-11-19 the off-LAN path is healthy: Cloudflare edge → dashboard-managed
tunnel → `http://headscale.headscale-system.svc.cluster.local:8080` (PR #727),
with the upstream Tailscale DERP map stacked (PR #735). On the home LAN, however,
Blocky answers `vpn.athanor.fyi → 192.168.100.240`, the external Gateway VIP
(ADR-026/050). Cilium Envoy on that listener terminates TLS and speaks HTTP L7;
Tailscale nodes speak TS2021 (`POST /machine/register` with a control-protocol
Upgrade). The Android client therefore spins forever and no `machine/register`
reaches headscale — measured 2026-11-22: zero phone registrations in 6h.

The workaround is a second URL: `http://192.168.100.244` (the `headscale-plaintext`
Service, plain HTTP, `/health` 200). It works, but one hostname now means two
different servers depending on network location. That forces the operator to
know where they are before they can enroll, and it makes the "server URL"
ambiguous in every skill, runbook and app configuration.

ADR-026 placed the public wildcard `Certificate` in `kube-system` for Gateway
consumption. Headscale currently serves plain HTTP on `:8080` and has no local
TLS material. The operator CR exposes `extra_volumes` + `extra_volume_mounts`,
so a namespaced `Certificate` (cert-manager, ClusterIssuer `letsencrypt-cf`,
DNS-01) can be mounted into the headscale pod without moving secrets through
OpenBao or the payload contract.

## Decision

1. **Terminate the tailnet control-plane TLS at headscale**, not at Cilium
   Envoy. A `Certificate` in `headscale-system` reuses the public wildcard DNS
   names (`athanor.fyi`, `*.athanor.fyi`) via the existing `letsencrypt-cf`
   ClusterIssuer, with its own `secretName` in that namespace. No secret value
   is copied between namespaces and no ESO/payload-contract entry is created.
2. **Headscale serves HTTPS** on a dedicated port via `tls_cert_path` /
   `tls_key_path` from the mounted Secret; `server_url` remains
   `https://vpn.athanor.fyi`. The CR uses `extra_volumes` +
   `extra_volume_mounts` for the mount. Plain `:8080` stays for in-cluster
   consumers that already use it (cloudflared tunnel, Headplane, scrapes).
3. **One URL on every network.** Blocky stops mapping `vpn.athanor.fyi` to the
   Gateway VIP; both LAN and road resolve the public name to the Cloudflare
   edge. The tunnel origin moves to the headscale HTTPS port; the `.244`
   plaintext bypass is retired after verification.
4. **Related, not superseding.** ADR-026 stays authoritative for Gateway-owned
   wildcard certificates; this ADR carves out one workload-owned exception.
   ADR-050 stays authoritative for LoadBalancer exposure of Gateway listeners.
   ADR-083's host-netns corollary is untouched. No existing ADR status line or
   Context/Decision/Consequences text is edited.
5. **No VPS/HAProxy dependency.** The parked VPS cutover remains out of scope;
   this decision solves the LAN/road split with existing in-cluster assets.

## Consequences

### Positive

- Same `https://vpn.athanor.fyi` in the app on LAN and off-LAN; no per-network
  server switching and no spinner at home.
- No new secret path: cert-manager already owns the wildcard and rotates it.
- The Gateway Envoy L7 hairpin (`docs/research/postmortem-2026-11-10-gateway-pod-to-vip-hairpin.md`)
  is no longer on the tailnet control-plane path in either direction.
- Reuses the operator's supported `extra_volumes` API rather than a sidecar or
  host mount.

### Negative / Trade-offs

- Two `Certificate` objects issue the same public names; ACME rate limits and
  renewal windows must be watched. The cost is one extra wildcard issuance,
  not a new credential class.
- TLS material now exists in two namespaces; rotation is independent per
  `Certificate` (headscale pod needs a restart on renewal).
- The change touches the control plane: a bad config can strand every road
  node. Rollout needs a verification window and the plain `:8080` lane kept
  until the HTTPS path is proven.
- This ADR is `Proposed` until the live proof (same URL from both networks,
  phone `machine/register`) is recorded.
