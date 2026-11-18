# Tailscale usage — human guide

The homelab tailnet (Headscale control plane + Tailscale clients) is the private road into your LAN from anywhere. This is the day-to-day usage guide: enroll a device, reach LAN services from the road, optionally route internet via home, and fix the common failures. One paragraph each, commands first.

Agentic contract: `.agents/skills/headscale-operator/SKILL.md` (server CLI rules, numeric IDs, key hygiene).
Operator doctrine (not repeated here): `apps/headscale/README.md` (server config, policy rationale, posture).
Live execution status: `odd/tasks/headscale-setup.md` (what is enrolled, what is blocked, latest evidence).

## Quick path

1. Get a pre-auth key (Headplane console **Access → Auth keys**, or ask the agent to mint one — single-use, ≤1h expiry for personal devices).
2. On the new device: `tailscale up --login-server https://vpn.athanor.fyi --auth-key <KEY>`.
3. Verify: `tailscale status` shows peers, `tailscale ping <peer>` answers, and `http://<name>.ts.athanor.fyi` resolves via MagicDNS.

If step 2 returns `403` on `POST /machine/register` with nothing in the server logs, stop and jump to [Troubleshooting](#troubleshooting) — that is the known open incident, not a typo in your key.

## The two CLIs (do not mix them)

| | `tailscale` (client) | `headscale` (server) |
|---|---|---|
| Where it runs | On each device (Linux via mise, Android via F-Droid/Play) | **Inside the pod only** — there is no local binary |
| How to call it | `tailscale status`, `tailscale up …` | `kubectl -n headscale-system exec sts/headscale-sample -c headscale -- headscale <args>` |
| What it answers | "What does *this device* see?" | "What does the *control plane* know?" |
| Census commands | `tailscale status` | `headscale nodes list`, `headscale nodes list-routes`, `headscale users list` |

Two classic false readings: `tailscale nodes list` does not exist (that is the first confusion), and `headscale routes list` does not exist either — route census lives under `headscale nodes list-routes` (columns `Approved | Available | Serving`).

## Enrolling devices

**Scope: Linux + Android only.** No Windows/iOS devices exist here; TV-class devices (Roku OS) never join the tailnet — they consume over LAN.

**Linux (headless):**

```sh
tailscale up --login-server https://vpn.athanor.fyi --auth-key <KEY>
```

The daemon must run as root (systemd `tailscaled`, or `sudo tailscaled`). A non-root `tailscaled` fails on iptables and on `/var/run/tailscale/tailscaled.sock` — that failure means "run it as root", never "reinstall".

**Android:** fully in-app — ⋮ → Accounts → alternate server (`https://vpn.athanor.fyi`) + auth key. Android requires a publicly-trusted `server_url` (it ignores user-installed CAs — upstream tailscale#8085); the `.local` name works for Linux with a trust anchor but never for phones.

**Key standard (do not improvise):**

| Fleet | Flags | Lifetime |
|---|---|---|
| Personal devices | defaults (single-use) | ≤1h expiry |
| Tagged/automation fleets | `--reusable --tags tag:<name>` + short `--expiration` | rotate by expiring (`preauthkeys expire`) |
| Transient nodes (CI/containers) | add `--ephemeral` | self-removes on offline |

Keys are bearer tokens: whoever holds one joins the tailnet. Never commit a key to git, never paste one in chat (`read -s 'KEY?...'` + `$KEY`, then `unset KEY` and wipe the history line). Audit with `headscale preauthkeys list` (no `--user` flag in v0.29.4); revoke with `preauthkeys expire -i <id> --force`. Single-use keys die on use; expired ones linger listed — both harmless, expire the leftovers when convenient.

### Boot persistence (OpenRC — verified reboot-safe 2026-11-02)

Four artifacts, all outside git (host-owned), each verified live:

| Artifact | Purpose | Verify |
|---|---|---|
| `/usr/local/bin/tailscale*` → mise binaries | Lets root (`sudo`/`doas` `secure_path`) find the tools; re-point after every mise upgrade | `sudo tailscale version` |
| `/etc/init.d/tailscaled` + `rc-update add tailscaled default` | Starts the daemon at boot (`command_background`, state file, no deps needed — the daemon tolerates no-network at start) | `rc-update show \| grep tailscaled` |
| `/etc/sysctl.d/90-tailscale-router.conf` (`net.ipv4.ip_forward=1` + `net.ipv6.conf.all.forwarding=1`) | Router actually forwards; the client health check requires **both families** when advertising exit | `cat /proc/sys/net/ipv4/ip_forward /proc/sys/net/ipv6/conf/all/forwarding` |
| `sysctl` service in `boot` runlevel | Applies the file above at every boot (OpenRC reads `sysctl.d`) | `rc-update show \| grep sysctl` |

If the daemon was started by hand (`&`), `pkill` it before first using the service — two instances fight over socket and state.

## Day-to-day: status, ping, names

- `tailscale status` — peers, exit-node offers, route acceptance. Run this first, always.
- `tailscale ping <peer-or-100.64.0.x>` — latency and direct-vs-relay path.
- `tailscale exit-node list` — which peers currently serve an approved exit.
- MagicDNS names (`<node>.ts.athanor.fyi`, overlay `100.64.0.0/10`) replace raw IPs for node-to-node traffic. LAN names (`*.athanor.local`, `192.168.100.x`) are a different plane and only resolve once the subnet router below is in play.

## Subnet routes: reaching the LAN from the road

**What it is.** A subnet router bridges two worlds: your tailnet (overlay `100.64.0.0/10`) and your LAN (`192.168.100.0/24`). Without it, a phone on the street joins the tailnet but cannot touch LAN services (media, DNS, SSH) — enrollment is not access.

**How it works — three hops, three owners:**

1. **Advertise (router node):** `tailscale up --advertise-routes=192.168.100.0/24 --advertise-tags=tag:router` (+ OS IP forwarding on, SNAT default on). The route appears under `Available` in `headscale nodes list-routes`.
2. **Approve (control plane):** `headscale nodes approve-routes -i <nodeID> -r 192.168.100.0/24`. Already automated here: the grants policy carries `autoApprovers.routes: 192.168.100.0/24 → tag:router`, so correctly-tagged routers skip the manual hop — still verify with `list-routes` (`Approved` column).
3. **Accept (each client):** `tailscale set --accept-routes`. Per-client opt-in, never global: a device that never accepts routes never sees the LAN.

**How to take advantage of it.** From anywhere: `ssh 192.168.100.241`-class hosts over the tailnet, media over LAN addresses, Blocky `.242:53` as road DNS — all without exposing a single LAN port publicly. The grants policy already permits `group:admins → *` and `anerleon@ → tag:server (22/4533/8096)`; the router is what makes those destinations reachable off-LAN.

**Planned placement:** the k3s host carries the route (`192.168.100.0/24`). That host *is* `athanor-node-01`, which *is* the desktop PC — one enrollment carries both roles (`--advertise-exit-node --advertise-routes=192.168.100.0/24 --advertise-tags=tag:exit,tag:router`).

## Exit node: routing internet via home

A subnet router extends *your* networks; an exit node extends *all* internet through home (`0.0.0.0/0`, auto-approving `::/0`). Same three-hop mechanics, different flag and grant:

1. Advertise: `tailscale up --advertise-exit-node --advertise-tags=tag:exit` (PC now, VPS later for independence from the desktop).
2. Approve: `headscale nodes approve-routes -i <nodeID> -r 0.0.0.0/0` — or nothing, since `autoApprovers.exitNode → tag:exit` covers tagged nodes. The companion `autogroup:internet` grant in the policy is **required** (grants-model trap: without it the exit is approved but unusable).
3. Opt in per client when on the road: `tailscale set --exit-node <name>` (or `--exit-node=auto:any` once the VPS lands for HA). Suggested exits surface automatically on tagged peers (`suggest-exit-node`).

Use it for road browsing control and untrusted-WiFi privacy. Revisit road ad-blocking paired with Blocky split-DNS only after the tailnet→LAN router above is proven.

## Troubleshooting

| Symptom | Check |
|---|---|
| `failed to connect to local tailscaled` | Daemon not running (or ran as non-root). `systemctl status tailscaled`, root only. |
| `vpn.athanor.fyi` does not resolve | No public DNS record exists yet (confirmed NXDOMAIN); point at Blocky `.242` on LAN, fix public record for road use. |
| `403` on `POST /machine/register`, zero server log lines | Envoy-edge behavior: the TS2021 Noise handshake dies at the gateway (ALPN-less TLS rejected pre-proxy). **Proven 2026-11-02:** first enrollment succeeds via plain-HTTP `http://192.168.100.244` (LB direct to pod, preserves `Upgrade`) — BUT only from wired/on-host paths: from phone WiFi the VIP is unreachable (SYNs never reach the host; AP filters VIP-bound traffic, verified by synchronized Hubble capture). **WiFi enroll recipe:** temporary `kubectl -n headscale-system port-forward --address <host-LAN-IP> svc/headscale-plaintext 8080:80` + `http://<host-LAN-IP>:8080` as alternate server; kill the forward after enroll. The `.fyi` Envoy fix remains required for road use regardless. Do not burn keys retrying blindly. |
| Node `offline` for weeks | Stale entry (`workstation-test`, `HONOR X6a Plus` were both offline at last census). Re-enroll or `nodes delete` the corpse. |
| `strconv.ParseUint … invalid syntax` from headscale CLI | Passed a name where a **numeric ID** is required (pinned server v0.29.x). Resolve via `users list` / `nodes list` first. |
| `requested tags […] are invalid or not permitted` with a tagged key | Drop `--advertise-tags` from `tailscale up`: tagged nodes inherit tags **from the key itself** — headscale rejects client-sent `RequestTags` on pre-auth-key enrollments before any policy check (`upstream:hscontrol/state/state.go`, v0.29.4). Keep `--advertise-routes` / `--advertise-exit-node` (separate protocol field, passes through). If prefs are stale from earlier attempts, add `--reset`. |
| `sudo: tailscale: command not found` | `sudo` resets `PATH` (`secure_path`), hiding mise shims. Per-command: `sudo env "PATH=$PATH" …`. Persistent: symlink mise binaries into `/usr/local/bin` (re-point after upgrades). Never loosen sudoers for this. |
| `changing settings via 'tailscale up' requires mentioning all non-default flags` | Stale daemon prefs from earlier attempts. Add `--reset` (resets prefs, not identity) and re-pass every flag. |
| `The account is locked due to 3 failed logins` (`faillock`) | 3 bad passwords → ~10 min lockout. Stop retrying (attempts during lockout don't extend it, but don't risk it). `faillock` shows remaining validity; `faillock --user <u> --reset` from an existing root shell unlocks instantly. Usual cause: pasting the auth key at the password prompt. |
| `unknown command "routes"` | Correct: routes live under `nodes list-routes` / `nodes approve-routes`. |

## Deliberately out of scope

Not missing — decided elsewhere, with reopen triggers in `apps/headscale/README.md`: public DERP exposure (embedded relay configured-but-unexposed; public relays are the fallback), OIDC/SSO (single user, pre-auth keys stand), Tailscale SSH/PAM check-mode, Blocky-as-tailnet-nameserver (gated on VPS + proven router + CRD support).

## Checklist

- [ ] New device appears `Connected` in `headscale nodes list` before its key expires.
- [ ] `tailscale status` on the road shows peers; `tailscale ping` answers.
- [ ] `list-routes` shows the LAN route `Approved`; a route-accepting client reaches a LAN service.
- [ ] Road exit test: `tailscale set --exit-node <name>`, public IP reads as home.
- [ ] No key value in git, chat logs, or shell history; spent keys expired.

## Next step

Enrollment is human-lane: mint one key, enroll one device, record verbatim outputs in `odd/tasks/headscale-setup.md` (T2/T3). If the 403 persists, the Envoy-side fix is the infra track — the tailnet cannot be completed from the client side alone.
