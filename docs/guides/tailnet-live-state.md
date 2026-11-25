# Tailnet live state — canonical snapshot (2026-11-24)

**This is the SSOT for live topology.** Dated snapshots elsewhere (ODD task
Logs, TILs, ADR Context sections) are history; when they disagree with this
file, this file wins. Update it on every enrollment, route or exposure change.

## Nodes

| ID | Hostname | Tailnet IP | User/tags | State |
| --- | --- | --- | --- | --- |
| 1 | workstation-test | 100.64.0.1 | anerleon | offline (historic) |
| 4 | athanor-node-01 | 100.64.0.2 | tagged-devices: `tag:exit`, `tag:router` | **online**, serving exit + LAN routes |
| 5 | honor-x6a-plus | 100.64.0.4 | anerleon | offline (superseded by node 6; do not delete without authorization) |
| 6 | honor-x6a-plus-1 | 100.64.0.3 | anerleon | **online** — the phone |

## Control-plane paths (the thing that caused the 6h debug arc)

| Path | Transport | TS2021 Upgrade | Use |
| --- | --- | --- | --- |
| `http://192.168.100.244` | L4 plaintext LB → headscale:8080 | ✅ preserved | **LAN enrollment** (phone's stored ControlURL) |
| `https://vpn.athanor.fyi` (LAN, Blocky → `.245`) | HAProxy `mode tcp` + LE wildcard → headscale:8080 | ✅ preserved | LAN HTTPS control plane |
| `https://vpn.athanor.fyi` (off-LAN → CF Tunnel) | Cloudflare **L7** → tunnel | ❌ **STRIPPED** | `/health` only — enrollment/control FAILS with `500` + "no upgrade header" |
| VPS + HAProxy L4 (planned, parked) | L4 with public IP | ✅ (by design) | Road/off-LAN — copy `apps/headscale/base/haproxy/haproxy.cfg` verbatim |

**Rule:** CF Tunnel is a public-SITES lane, not a tailnet control-plane lane.
Proof protocol: controlled `POST /ts2021` with explicit `Upgrade` from the
**phone**: `.244`→400 (arrives), `.245`→400 (arrives), public tunnel→500
(lost). See `docs/til/2026-11-24-tailscale-mobile-enroll-discriminators.md`.

## Verified features (2026-11-24)

- **Split DNS** (`athanor.local` → Blocky `.242` via tailnet): CONFIGURED,
  **PENDING-LIVE-VERIFICATION** (ADR-146). Merge requires a headscale pod
  restart; verify from the phone outside the LAN that `athanor.local`
  resolves while `google.com` stays local.

- **Subnet route** `192.168.100.0/24` + exit routes `0.0.0.0/0`, `::/0`:
  Approved and Serving on node 4. Phone "Use Tailscale subnets" ON.
  Effect: phone `curl http://192.168.100.242:4000 → 200`.
- **Exit node**: phone app → EXIT NODE `athanor-node-01`, Allow LAN access ON.
  Effect: phone public IP = host public IP (`45.239.62.196` at verification).
  Host flags: `doas tailscale set --advertise-exit-node --advertise-routes=192.168.100.0/24`.

## Road exit operation (read before roaming)

- **Allow LAN access must stay ON** (Android toggle; CLI
  `--exit-node-allow-lan-access`). Without it, activating the exit node
  blocks ALL LAN destinations — including Navidrome at `192.168.100.x` and
  `athanor.local` names. With it: internet exits via the home node, LAN
  stays direct. If `athanor.local` stops resolving the moment the exit goes
  on, this toggle is the first suspect, not the server.
- **Blocky follows you.** With the exit active, the phone's internet DNS is
  answered through the exit node's own resolver chain (host
  `/etc/resolv.conf` → Blocky ClusterIP first). So ad/tracker-domain
  filtering applies worldwide with zero phone-side config. DNS-level only:
  no cosmetic filtering, no TLS inspection.
- **Tor Browser needs no integration.** It runs unmodified over the exit
  (Tor-over-VPN) for the sessions where anonymity — not home-IP — is the
  goal. Do NOT torify the exit node itself: transparent-Tor breaks Tor's
  per-site stream isolation, breaks sites, and trades the home-IP benefit
  for an anonymity model Tor Browser already does better.
- **DERP**: upstream Tailscale map (`derp.urls`) + embedded region 999;
  29 regions in the netmap. Public relays are fallback, not confidentiality.
- **MagicDNS**: `ts.athanor.fyi`, `override_local_dns: false`.

## Enrollment ceremony (phone)

1. `adb shell pm enable com.tailscale.ipn` if disabled; launch app.
2. ⋮ → Accounts → ⋮ → **Use an alternate server** → `http://192.168.100.244`
   (type it on the DEVICE — ADB `input text` corrupts strings on this Honor).
3. ⋮ → Accounts → ⋮ → **Use an auth key** → paste via Termux clipboard over
   SSH, or web-auth → "Node registration" page → register from the pod:
   `headscale auth register --auth-id <id> --user anerleon`
   (string username — `preauthkeys create --user` takes a numeric ID instead).
4. Human taps: "Use Tailscale subnets" ON, exit node selection.
5. Verify by effect: `machine/register` in logs + `nodes list` Connected.

Never inject keys/URLs with `adb input text`; never paste key values into chat.

## Host DNS invariant

`/etc/resolv.conf` is Tailscale-owned if MagicDNS is on. A login failure can
leave `100.100.100.100` (unreachable from pods) as upstream for CoreDNS
(`forward . /etc/resolv.conf`), crashing cloudflared and headscale. Keep
`tailscale set --accept-dns=false` on the host and the restored
`10.43.174.174` resolver. Recovery order: resolv.conf → coredns →
cloudflared → headscale. See `scripts/host-dns-recovery.sh`.

## Verify commands

```sh
kubectl -n headscale-system exec sts/headscale-sample -c headscale -- headscale nodes list
kubectl -n headscale-system exec sts/headscale-sample -c headscale -- headscale nodes list-routes
curl -s -m 15 -o /dev/null -w '%{http_code}\n' https://vpn.athanor.fyi/health
```

## Pointers

- `docs/guides/tailscale-usage.md` — human runbook (behavior).
- `docs/research/tailscale-android-headscale-enrollment.md` — vendored upstream docs.
- `.agents/skills/tailscale-enroll/SKILL.md` — client procedure + failure map.
- `.agents/skills/headscale-operator/SKILL.md` — server CLI (numeric IDs).
- `docs/adr/137-*` / `138-*` — HAProxy TLS front and proxy choice.
- `odd/tasks/vpn-fyi-road.md` L2–L10 — full decision and evidence history.
