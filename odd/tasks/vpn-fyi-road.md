# vpn.athanor.fyi road access — tracker (PLANNING, no implementation authorized)

Status: planning. This doc records scope, evidence, and the decision
boundary. Implementation lives in a gateway-domain lane, NOT here.

## Objective

Make `https://vpn.athanor.fyi` serve the tailnet control plane from
off-LAN (road enroll + road exit), ending the LAN-only era (VIP/port-forward
bypass) of `feat/headscale-setup`.

## Current state (verified 2026-11-02)

- **Public DNS: LIVE.** DoH (`cloudflare-dns.com`) returns A
  `172.67.146.79` + `104.21.79.148` (Cloudflare edge, TTL 300). The tofu
  `cloudflare_dns_record.vpn` (CNAME → `<tunnel>.cfargotunnel.com`,
  proxied) IS applied — the Oct-30 NXDOMAIN gap is closed.
- **Tunnel lane (code):** `apps/portfolio-site/base/cloudflared-config.yaml`
  routes `vpn.athanor.fyi` → `https://cilium-gateway-external-gateway:443`
  with `originServerName: vpn.athanor.fyi`. The tunnel does NOT bypass
  Envoy — it dials into the same external-gateway HCM.
- **LAN split-horizon (code+live):** Blocky maps `vpn.athanor.fyi` →
  `192.168.100.240` (external-gateway VIP). On LAN, `.fyi` == Envoy
  direct; off LAN, `.fyi` == CF edge → tunnel → Envoy. Both paths
  converge on the same HCM.
- **The remaining defect (single):** Envoy HCM `upgradeConfigs:
  [{upgradeType: websocket}]` only (verified live on both listeners,
  Cilium 1.20.3 / envoy 1.38.6). TS2021 (`POST /machine/register`,
  ALPN-less TLS + `Upgrade: tailscale-control-protocol`) dies 403
  pre-proxy, zero backend contact (proven 2026-10-30, L8/L9 of
  `odd/tasks/headscale-setup.md`). This is NOT the H1/H2/H3 defect of
  `fix/cilium-gateway-upstream` (post-reboot total 503, SYN-ACK loss) —
  different mechanism, same Gateway.
- **Android trust: OK by construction.** CF edge presents a public-root
  cert (tailscale#8085 satisfied); no private CA involved on this path.

## Decision to make (gateway-lane owner)

- **Option A (L7):** find/support a knob for additional `upgradeTypes`
  (Cilium Gateway API has none today; upstream issue drafted but NOT
  filed — see `odd/tasks/upstream-cilium-upgrade-knob-DRAFT.md`, AI-policy
  + non-mandatory rationale recorded in Engram).
- **Option B (L4, F2 precedent):** TLS-passthrough TCPRoute for
  `vpn.athanor.fyi` SNI straight to the headscale pod. Opaque TCP+TLS has
  no Upgrade concept — dodges the HCM entirely, zero upstream needed.
  Requires headscale serving TLS with a publicly-trusted cert (or
  re-encrypt with one).

## Out of scope here

Backend, policy, keys, enroll ceremony (`feat/headscale-setup` owns
those). DERP exposure (sequenced after this; own task). Node-3 cleanup,
phone/laptop enrolls (headscale-setup T3).

## Acceptance

1. From mobile data (WiFi OFF): `tailscale up
   --login-server=https://vpn.athanor.fyi` with a fresh key reaches the
   server (node appears Connected).
2. Road exit: phone off-LAN with exit `athanor-node-01` → `ifconfig.me`
   returns the home public IP.

## Relations

- Consumes: `feat/headscale-setup` T3 (road test executes from the phone).
- Coordinates: `fix/cilium-gateway-upstream` (shares Envoy, different
  defect — do not merge lanes).
- Followed by: DERP-own decision task.

## Log

- L1 (2026-11-02): tracker opened from headscale-setup session. DoH
  proves public DNS live (edge 172.67.146.79/104.21.79.148); tunnel lane
  target confirmed as external-gateway:443 (same HCM, no bypass);
  defect isolated to upgradeConfigs; options A/B framed; implementation
  explicitly NOT authorized from this lane.
