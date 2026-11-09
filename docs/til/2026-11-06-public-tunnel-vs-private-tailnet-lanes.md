# TIL: Public Tunnel and Private Tailnet Are Separate Exposure Lanes

* **Date:** 2026-11-06
* **Status:** Decision (prevents recurring confusion)
* **Context:** `feat/headscale-setup` lane; `src/portfolio-site` is exposed via
  Cloudflare Tunnel; headscale control plane lives in-cluster, road access
  planned via VPS (`fix/vpn-fyi-road` lane, parked).

## The confusion

"Should public tunnel-based web exposure (portfolio-site) be associated with
the headscale VPN server?" — i.e. merging the two into one exposure story.

## Why not

They are doors with opposite purposes. Merging them breaks one side:

| | Public lane (tunnel) | Private lane (tailnet) |
|---|---|---|
| Audience | Anonymous world, keyless | Authenticated devices only |
| Example | portfolio-site | *arr UIs, Jellyfin admin, internal tools |
| Trust model | Zero client trust | Mutual auth, E2E-encrypted data plane |
| Failure if merged | Portfolio becomes unreachable (kills its purpose) | Attack surface exposed to the internet for no gain |

Verified facts grounding this (Nov 2026 session):

1. Cloudflare Tunnel **cannot carry TS2021** — cloudflared strips the
   `Upgrade` header on POST (`cloudflare/cloudflared#883`, open since 2023).
   The tunnel is HTTP-only infrastructure, not a VPN transport.
2. Direct inbound is **impossible**, not suboptimal — ISP-grade NAT proven
   (router WAN `11.11.1.70` vs public `45.x`; UPnP succeeds locally, external
   probes die upstream). No `grey-cloud` DNS record fixes a missing doorbell.
3. The tailnet control plane therefore needs a VPS (public IP, intact
   handshake) — decided 2026-10-11. Data plane stays P2P E2E-encrypted; the
   VPS introduces peers, never reads traffic.

## The rule

**Classify each service public-vs-private at deploy time.** Do not merge the
lanes architecturally. Portfolio is the public reference case; media/admin
UIs are the private reference case. Revisit per service, never globally.
