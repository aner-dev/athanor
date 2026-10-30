# Tailscale-Android silent death + cilium edge lessons (headscale enrollment)

Date: 2026-10-29. Cluster: single-node k3s (node == operator workstation,
`athanor-node-01` = 192.168.100.239). Control plane: headscale 0.29.4,
`https://vpn.athanor.fyi` on Cilium GatewayAPI external LB (.240).

## 1. The app fails SILENTLY when the control plane is unreachable

Four builds (Play 1.104.2, F-Droid 1.102.4/1.102.3, one 1.8x downgrade) all
showed the same symptom: `Log in` / `Add account` taps do nothing — zero
logcat lines from `com.tailscale.ipn`, zero packets (`/proc/net/tcp`
identical before/after), server sees nothing. Backend alive (63 threads),
no ghost VPN profile, post-reboot identical. The buttons came back to life
the moment the LAN edge was restored: **the app was trying to reach the
server, failing, and swallowing it**. Lesson: with dead buttons, suspect
the NETWORK PATH first, not the app version. Downgrade was a dead end.

Fastest control-plane proof that bypasses the app entirely: enroll a Linux
node via CLI (`tailscaled --tun=userspace-networking` +
`tailscale up --login-server=... --auth-key=...`). If that registers
(`headscale nodes list` shows it), the server is healthy and the problem is
device-side or path-side. Do this BEFORE any app forensics.

## 2. adb `input text` corrupts secrets (IME autocaps), pastes don't commit

`adb shell input text 'hskey-auth-...'` capitalizes the first character
(`Hsk...`) via the keyboard's autocaps, and there is no reliable adb-side
fix (no caps keycode on GBoard; shift-tap races; triangle-menu taps flaky).
`input keyevent 66` (Enter) does not reliably commit composition either.
Rule: the HUMAN types/pastes keys and URLs (their IME commits normally);
the agent navigates, screenshots, and verifies every field before any tap.
Verify by effect: screenshot after entry, compare char by char.

## 3. Cilium Gateway Envoy kills non-websocket `Upgrade` (TS2021 Noise)

headscale registers nodes via HTTP `Upgrade: tailscale-control-protocol`
hitchhiked inside plain HTTPS (`/ts2021`, hijacked socket, Noise crypto on
top — TLS is decorative, the client even demotes cert verification to a
log line). Cilium's gateway Envoy only allows `Upgrade: websocket`
(`upgradeConfigs` in the generated `CiliumEnvoyConfig`) and answers **403,
empty body, `server: envoy`, connection close** — before the pod, with no
pod log. A `RequestHeaderModifier` rewrite to `websocket` does NOT help
(upgrade matching happens before route filters). Proof it was Envoy and not
the pod or the CNP L7 proxy: ghost-proxy counters frozen at 540/540 while
fresh 404s flowed (agent L7 proxy already removed from datapath by L4-only
CNP), and both gateways (.240 + .241) 403d identically.

Workaround that works TODAY: a plaintext **NodePort** straight to
headscale:8080 (`headscale-plaintext`, nodePort 30443) + client login
server `http://<node>:30443`. The client accepts `http://` control URLs
and the Noise upgrade over raw TCP needs no TLS at all. The TLS edge stays
for browsers; enrollment bypasses it. (Follow-up: real Gateway upgrade
support or a dedicated control-plane entrypoint; NodePort is ungitted
tech debt plus a plaintext-on-LAN posture note.)

## 4. Node reboot silently kills LB VIP ARP (cilium L2 responder inert)

After an unclean node reboot (k3s + cilium restart), all LB VIPs
(.240/.241/.242) went dark: `ip neigh` FAILED, 6 ARP probes unanswered,
phone got `Host Unreachable`. Yet everything API-side was green: L2
announcement leases held + renewing, BPF LB frontends programmed
(`cilium-dbg service list` shows frontends active), `cilium-dbg status`
all-Ok, no L2 errors in logs, agent + operator restarts changed nothing.
Same-host `curl https://<vip>/` still returned Envoy 404s (BPF datapath
alive — only ARP emission dead).

Restoration (runtime-only, reboot-volatile): from a privileged pod
(`kubectl -n kube-system exec ds/cilium -c cilium-agent --`, host netns):

    ip addr add 192.168.100.240/32 dev eth0   # + .241, .242

Kernel then answers ARP; BPF keeps steering ports. Caveat found later:
with the VIP local, pod-bound UDP replies (Blocky :53 from LAN) can get
lost to the local stack while TCP works — phone DNS flapped until ARP
settled. Follow-up: root-cause the silent L2 responder (or move VIPs to a
managed mechanism); never assume VIPs survive a reboot — verify with
`ping` + `ip neigh`, not with `cilium status`.

## 5. Phone-side checklist (Honor/EMUI, adb WiFi)

- Backend alive ≠ working: `pidof` + `/proc/<pid>/task` count (~60 =
  Go runtime up), `dumpsys activity services` for the `IPNService` record.
- No ghost VPN: `dumpsys connectivity | grep -i vpn` should show only
  `VpnNetworkProvider` factories, no active network.
- Private DNS must be OFF (`settings get global private_dns_mode`) or
  split-horizon names bypass the local resolver.
- Static WiFi DNS to the local resolver (Blocky .242 here); after any
  wifi reconnect, re-verify (`ping` a split-horizon name from `adb shell`).
- EMUI doze eats the data path with screen off: keep the app foreground
  during tests. `ping 100.64.0.x` failing while netmap is synced =
  suspect doze/relay before DERP config.
- `adb` over WiFi drops when the phone sleeps or reboots (port changes);
  re-read IP:port from the wireless-debugging screen, keep it awake.
- On-device `curl` exists and is the fastest path prover
  (`curl https://<vip>/ --insecure`, `curl http://<node>:30443/key`).
- `ping 100.64.0.x` from a `--tun=userspace-networking` host is an INVALID
  test: kernel packets bypass tailscaled (no TUN, no route) and die at the
  LAN gateway. Hours of 100%-loss red herrings. Use `tailscale ping`
  (in-stack, both ends) — first pong arrived 4ms direct. Same for demos:
  bind test services to localhost + `tailscale serve`, never to the
  tailnet IP (userspace has no interface address to bind).
- A silent phone speaks when forced: browsing any tailnet URL (even with
  nothing listening) triggers disco out; watch the peer's log for
  `now using <phone-ip>:<port>` as the establishment signal.
