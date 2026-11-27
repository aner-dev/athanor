# Post-VPS Headscale Operations (reference)

*Status: parked until the media milestone (commercial VPN + gluetun + *arr
stack). VPS purchase already decided 2026-10-11; this doc is the runbook to
execute when the milestone fires. Companion road-lane plan lives on branch
`fix/vpn-fyi-road` only (odd/tasks/vpn-fyi-road.md, never merged to
`forgejo/main`, so no path in this tree resolves it); Engram decision `post-VPS`.*

## Why the VPS, in one paragraph

Home has no public address (ISP-grade NAT: router WAN `11.11.1.70`, inbound
dies upstream) and Cloudflare Tunnel strips the TS2021 `Upgrade` header on
POST (`cloudflared#883`, open since 2023). So neither direct nor tunnel can
carry the tailnet control plane. A VPS is the only planned asset with a
public IP, intact handshakes, and open UDP — hence control plane, DERP, and
HA exit all land there.

## 0. Pre-purchase checks (cheap first)

1. Ask the ISP for a public-IP add-on (cost vs ~$5/mo VPS).
2. Check for real IPv6 (GUA) on the WAN — free if present.
3. If both fail: buy the VPS (1 vCPU / 1 GB is plenty for control + DERP).

VPS requirements: static public IPv4, UDP ingress open (3478 + DERP port),
any mainstream distro, SSH key auth only.

## 1. Move the control plane

1. Install headscale on the VPS (binary or container; SQLite is fine for a
   single node) with the **same** policy content (grants + tag_owners +
   autoApprovers) and fresh `noise`/`db` material — do NOT copy the SQLite
   DB (identities re-register cleanly; copying risks key/state skew).
2. DNS cutover: `vpn.athanor.fyi` → VPS public IP as **DNS-only**
   (grey cloud). Never orange-cloud it: CF proxy is HTTP-only and breaks
   TS2021 exactly like the tunnel does.
3. Re-enroll **every** node against the new URL (identity lives server-side
   per control URL — there is no migration, only re-enrollment):
   host `athanor-node-01`, phone, laptop. Mint fresh single-use keys
   (tagged fleets stay `--reusable` + tags; personal keys ≤1h).
4. Verify: `nodes list` shows all online, `list-routes` Approved+Serving,
   exit offered, `policy get` matches the CR.

## 2. Stand up own DERP (same box)

1. Open UDP `3478` (STUN) + TCP/UDP DERP port on the VPS firewall.
2. Point headscale `derp` config at it (or keep the embedded relay and
   expose it — either way the VPS is what makes UDP reachable).
3. Clients pick it up automatically via the DERP map; public Tailscale
   relays stay as fallback. Traffic stays E2E-encrypted either way —
   own DERP buys sovereignty + latency, never confidentiality.

## 3. Exit-node HA

Tag the VPS `tag:exit` (key with tags, like the host enroll). Clients use
`--exit-node=auto:any` and float between home and VPS exits. Home exit
stays the default for LAN-adjacent traffic.

## 4. Update the paper trail

- `docs/guides/tailscale-usage.md`: new `server_url`, enroll ceremony
  (no more `:8080` forward, no `--advertise-tags` on key enroll — unchanged
  rules, new URL), road recipe.
- `.agents/skills/tailscale-enroll/SKILL.md`: same URL swap.
- This repo's `Headscale` CR: keep as the LAN fallback or decommission —
  decide at cutover (running two control planes splits identity; prefer
  one owner).

## 5. Decommission (after road proves green)

- `/etc/user/init.d/headscale-lan-forward` (host user service) — delete.
- `svc/headscale-plaintext` (`192.168.100.244:80`) — remove when no LAN
  enrolls remain.
- Tunnel lane for `vpn.athanor.fyi` in `cloudflared-config.yaml` — remove
  (tunnel stays for HTTP services only).
- Expire leftover preauth keys from the old control plane.

## Acceptance

Road enroll + road exit both green against the VPS (`ifconfig.me` from a
road client shows the VPS egress), LAN enroll still works or is retired by
decision, docs/skill match the live ceremony.
