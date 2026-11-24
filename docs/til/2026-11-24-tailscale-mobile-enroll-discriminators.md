# TIL: phone Tailscale enroll failures — differentiate proxy, client state and IME before blaming infra

- **Date:** 2026-11-24
- **Context:** `vpn.athanor.fyi` road-access lane, phone re-enroll (Honor X6a Plus, Tailscale Android 1.104.7). Several hours went into infra theories that turned out to be wrong. This is the discriminator map so the next session does not repeat them.

## The traps, in the order they appeared

### 1. `POST /ts2021` returning 500 with "no upgrade header" — the client, not Cloudflare

Server log:
```
WRN hscontrol/noise.go:107 > no upgrade header in TS2021 request.
    If headscale is behind a reverse proxy, make sure it is configured to pass WebSockets through.
INF http request method=POST path=/ts2021 status=500 remote=<cloudflared pod>
```

**Wrong conclusion:** "Cloudflare Tunnel strips `Upgrade: tailscale-control-protocol` (cloudflared#883) — we need the VPS + HAProxy L4."

**Discriminator that refuted it** (controlled probe, same tunnel):
```sh
curl -X POST -H 'Upgrade: tailscale-control-protocol' -H 'Connection: Upgrade' \
  --data probe http://<headscale-clusterip>:8080/ts2021     # -> 400, NO warning
curl -X POST -H 'Upgrade: tailscale-control-protocol' -H 'Connection: Upgrade' \
  --data probe https://vpn.athanor.fyi/ts2021               # -> 400, NO warning
```
`400` = header arrived, payload was garbage. The `500 + warning` came **only from the phone's retries**: its client was sending TS2021 without the upgrade header. **CF tunnel passes the header fine.** The VPS was about to be unparked for a problem that did not exist.

**Rule:** before blaming an L7 proxy for a missing header, send the header yourself through the same path and read the *application* log. `400` with no warning ≠ `500` with warning.

### 2. `adb shell input text` corrupts text on this Honor

Measured, three consecutive results for `https://vpn.athanor.fyi`:
```
Https://vpn.athanor.fyi
Gttps://VPN. Athan or. FyiHttps://vpn.athanor.fyi
Ghaavpn. Athan or. FyiHttps://vpn.athanor.fyi
```
Caps, phantom characters and injected spaces — the device IME, not ADB permissions, not latency. **Never inject URLs, keys, or any credential with `adb input text`.**

**What worked:** put the value in the Android clipboard from Termux over SSH, then long-press the field → Paste:
```sh
printf '%s' "$KEY" | ssh ... honor 'cat > ~/.k.tmp && termux-clipboard-set < ~/.k.tmp; rm -f ~/.k.tmp'
# adb: tap field, then `adb shell input swipe X Y X Y 900` (long-press)
```
Auth-key field accepted the full key this way. The alternate-server field resisted the same gesture — fall back to typing it on the device.

### 3. Termux is the right *execution* channel, not a Tailscale client host

- SSH into Termux works only via the `honor` ssh alias with `-o IdentityAgent=/tmp/phone-agent.sock` (the alias otherwise pins KeePassXC's agent and offers `~/.ssh/id_ed25519` → `Permission denied`).
- `tailscale` is **not** a Termux package; the Linux static tarball (`tailscale_1.104.7_arm64.tgz`) fails with `has unexpected e_type: 2` (bionic ≠ glibc).
- Termux (`u0_a268`) **cannot read** the Tailscale app's private dir (`u0_a248`) — Android isolates apps even under the same human user. No prefs surgery from Termux.
- Conclusion: Termux is excellent for clipboard, file staging and diagnostics; enrollment itself must go through the Android app (or a rooted/host client). ADB is the device channel (taps, `pm clear`, `logcat`); the two are complementary, per the `phone-node` skill.

### 4. DNS cascade — a host-side edit broke the whole cluster

```
tailscale (logged out, stale ControlURL .244) rewrote /etc/resolv.conf
  -> MagicDNS nameserver 100.100.100.100 (unreachable from pods)
  -> CoreDNS `forward . /etc/resolv.conf` -> SERVFAIL for argotunnel SRV
  -> cloudflared crashloop (54 restarts) -> edge 530
  -> headscale crashloop fetching the DERP map -> no control plane at all
```
Fix order matters: restore `/etc/resolv.pre-tailscale-backup.conf`, `tailscale set --accept-dns=false`, then restart **coredns → cloudflared → headscale** in that order (each reads DNS at startup). Hand-adding `nameserver 9.9.9.9` to a Tailscale-owned resolv.conf is not stable: `directManager.SetDNS` rewrites the whole file.

### 5. Expired preauthkeys look like app bugs

`preauthkeys list` showed keys minted 20:37/20:44 with 1h expiry; the retries happened ~13:00 UTC the next day. All `Used=false`, all expired. Symptom: auth key accepted in the UI, nothing in server logs, back to onboarding. **Check expiry (metadata only) before debugging the client.**

## Working discriminators (cheat sheet)

| Observation | Meaning | Do NOT conclude |
|---|---|---|
| `GET /key` 200, `POST /ts2021` 500 + "no upgrade header" | Client sent a malformed/no-upgrade handshake | "CF strips the header, buy the VPS" |
| Same POST with explicit `Upgrade` → 400, no warning | Proxy passes the header | "proxy is broken" |
| `adb input text` produces `Gttps://VPN. Athan or. Fyi` | Device IME corruption | "wrong URL / network problem" |
| `ssh ... honor` offers `id_ed25519` instead of `mobile_honor` | Global config's IdentityAgent wins | "key not authorized on phone" |
| `tailscale status` on host shows `.244/key` | Stale ControlURL pref | "server is down" |
| Edge 530 + cloudflared `server misbehaving` on SRV | CoreDNS upstream broken | "Cloudflare outage" |

## Verify by effect (never by UI alone)

```sh
kubectl -n headscale-system logs sts/headscale-sample -c headscale --since=3m | grep machine/register
kubectl -n headscale-system exec sts/headscale-sample -c headscale -- headscale nodes list | grep honor
adb shell ip addr show tailscale0 | grep inet
```
A UI that returns to "Welcome to Tailscale" with zero `machine/register` is a failed enrollment, whatever the screen says.

## References

- `docs/research/tailscale-android-headscale-enrollment.md` — vendored official docs + issue #16001.
- `.agents/skills/tailscale-enroll/SKILL.md` — Termux-preferred flow, ADB-vs-Termux roles, failure map.
- `docs/conventions/netshoot-probe-standard.md` — measurement discipline.
- `odd/tasks/vpn-fyi-road.md` L2-L8 — the control-plane and TLS arc.
