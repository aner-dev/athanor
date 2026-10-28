# Website & Service Exposure Standard

SSOT for what may face the internet and what must never. Decided 2026-10-28
(headscale-access S2); portfolio-site T11 is the conforming public instance,
headscale T1/T4 the conforming private instances.

## The split is absolute

| Class | Examples | Path | Why |
|-------|----------|------|-----|
| **Public read-only** | portfolio, status pages | Cloudflare Tunnel → external-gateway (`*.athanor.fyi`, LE wildcard, Full Strict) | Static or read-only content; no auth surfaces, no sessions, nothing to steal |
| **Private** | Navidrome, Jellyfin, *arr UIs, Headplane, any admin console | Tailnet ONLY (`tailscale up` → MagicDNS/service) — never a public route, never an external-gateway HTTPRoute | Media auth surfaces and CVE history (Jellyfin/Navidrome) stay off the internet; consoles hold bearer-equivalent sessions |

Rationale (S2 verbatim intent): the VPN exists so the phone reaches media from
anywhere *without* publishing the apps. Publishing a private app "temporarily"
is how credentials leak — the split has no temporary lane.

## Rules

1. A private app gets NO `external-gateway` parentRef, NO `*.athanor.fyi`
   hostname, NO tunnel ingress rule. Its only public-surface name, if any, is
   the control-plane edge clients enroll against (today: `vpn.athanor.fyi` —
   the control plane itself, not the apps behind it).
2. Internal (`.athanor.local`) routes may exist alongside for LAN convenience
   (dual routes, one backend — headscale precedent) but are never a substitute
   for tailnet enrollment off-LAN, and never a reason to skip the tailnet.
3. Consoles reachable over the tailnet (Headplane) need no OIDC-to-internet
   story to justify staying private; OIDC day changes auth, not exposure.
4. New public surface? It lands here first as an amendment with its threat
   sketch (what reads/writes, who authenticates, blast radius of a bypass),
   or it stays private. Retroactive justification is a finding, not a process.

## Verification (per exposure change)

- [ ] `rg -l "external-gateway" apps/<app>/` empty for private apps (one external
      HTTPRoute is a merge-blocker).
- [ ] Public apps: LE Full Strict green from off-LAN, tunnel Healthy, no
      `noTLSVerify` anywhere on the path.
- [ ] This doc amended alongside the route (same PR), not after.
