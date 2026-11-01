# Cloudflare Tunnel is outbound-only: no proxy replaces the edge

## Context

After deciding Cloudflare free tier over a paid VPS (R13) and over deSEC as
zone host, the owner asked the natural follow-up: why not deSEC + an
in-cluster reverse proxy (Traefik/Caddy/Cilium) instead of Cloudflare?
Home has no inbound public IP (residential NAT/CGNAT — portfolio L22, forced
TCP/7844 because even QUIC/UDP dies through the CPE/ISP path).

## Surprise

Ingress decomposes into three layers and only one is broken: (1) DNS
name→IP, (2) L7 Host→backend routing (already healthy: Cilium Envoy Gateway
+ HTTPRoutes), (3) last-mile internet→home. A reverse proxy lives in layer 2
— adding one adds surface with zero new capability. The tunnel works because
`cloudflared` dials OUT once, holds persistent sessions, registers its tunnel
UUID, and the edge hangs inbound traffic off those pre-open pipes; the home
IP never appears anywhere (visitor reaches edge anycast, never Argentina).
deSEC can't replicate this: it has no edge fleet to receive packets and no
daemon protocol to hold sessions — and it is a different business (free DNS
hosting) that would need datacenters to acquire them. Two extra deaths for
deSEC specifically: a bare CNAME to `cfargotunnel.com` does NOT route (zone
must live on Cloudflare DNS for the hostname→tunnel binding to exist,
portfolio L22), and at the bare apex a CNAME is RFC-illegal anyway —
Cloudflare's proprietary CNAME flattening is what lets the apex ride the
tunnel. No measurement was re-run; the mechanism above is inference
consistent with the recorded L22 result.

## Next time

When someone proposes "replace component X with a proxy", ask which layer is
broken first. No in-cluster component fixes last-mile reachability; the only
viable Cloudflare-free shape is a public-IP VPS frontend + persistent home
tunnel — i.e. the rejected R13 VPS with different storytelling. Recorded as
R13 (free tier) + R14 (proxy) in `docs/personal/rejected-decisions.md`.
