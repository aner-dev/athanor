---
name: tailscale-enroll
description: >
  Trigger: tailscale up, enroll device, advertise-routes, accept-routes, exit-node, subnet router, MagicDNS. Client-side tailnet enrollment for the athanor homelab — enroll a device with a human-held tagged pre-auth key and verify by effect, without touching server policy.
license: Apache-2.0
---

# Tailscale enroll

Companion to `headscale-operator` (server side). This skill owns the CLIENT
side only: `tailscale` on the device. Enrollment is human-lane: the human
mints, holds, and consumes the pre-auth key; the agent prepares exact
commands and verifies by effect. Scope: Linux + Android only.

## The enroll command (verbatim, low-freedom)

```sh
read -s "KEY?Paste the minted key: "; echo
sudo tailscale up --login-server https://vpn.athanor.fyi --auth-key "$KEY" [--advertise-exit-node] [--advertise-routes=192.168.100.0/24]
unset KEY
```

Add `--reset` when prefs are stale from earlier attempts (resets prefs, not
identity). Since ADR-137/138 (2026-11-22), the public control plane is
`https://vpn.athanor.fyi` on BOTH LAN and road: a local HAProxy terminates
TLS with the wildcard and forwards opaque TS2021 to headscale:8080. The Envoy
bypass (`.244`) is retired; do not use it in new enrollments. If you still see
a stale `.244` in old notes, ignore it.

## Android re-enroll — PREFERRED: Termux CLI over GUI/ADB (2026-11-24)

**Decision (measured this lane): for Android enrollment, use Termux via SSH
(`phone-node` channel), not UI taps via ADB.** The in-app flow remains as a
fallback below, but ADB `input text` is DISQUALIFIED for credentials on this
device: it corrupts typed text (`https://vpn.athanor.fyi` →
`Https://…` → `Gttps://VPN. Athan or. FyiHttps://…`, reproduced twice).
Taps work, but the app's stored state goes stale ("clear data and retry
works sometimes") — a symptom of an unreset backend, not a tap error.

ADB vs Termux roles (do not conflate — Android UID boundary):
- ADB = device channel: `pm enable`, `am start`, `ip addr`, `logcat`, taps.
- Termux SSH = execution channel: real shell as `u0_aXXX`, install packages,
  run `tailscale up`, write files. Only this one can type reliably.

Bootstrap (one per reboot; all human-in-Termux, no ADB):
```sh
pkg install -y openssh tailscale   # if `tailscale` is not on PATH
passwd                              # local-only password, never shared
sshd                                # listens :8022
ss -tlnp | grep 8022                # verify LISTEN
```
Then from PC: `cd ~/workspaces/homelab.fix-vpn-fyi-road &&
eval "$(mise run phone:agent)"` (mise task `phone/agent`, socket
`/tmp/phone-agent.sock`, key `mobile_honor`, never read `~/.ssh` by agent).
If the AP isolates WiFi clients (host cannot reach `.158:8022`), use
`adb reverse tcp:9022 tcp:8022` and SSH to `127.0.0.1 -p 9022`.

Enroll from Termux (key minted by human, injected straight to the device;
never echoed into chat, argv logs, or a file on the agent side):
```sh
SSH_AUTH_SOCK=/tmp/phone-agent.sock ssh -p 8022 u0_a268@<ip> \
  'tailscale up --reset --login-server=https://vpn.athanor.fyi --auth-key=$KEY'
```
Verify: `ip addr show tailscale0` on the phone; server-side `machine/register`
+ `nodes list` Connected. Closeout: `adb reverse --remove tcp:9022`,
`pkill -f "ssh-agent -a /tmp/phone-agent.sock"`.

## Android in-app flow (FALLBACK only — when Termux unavailable)

Curated 2026-11-20 after the vpn.athanor.fyi fix. Applies to `honor-x6a-plus`
(node ID 5, `.4`, offline since 2026-11-02) and any future phone.

**Prerequisites (verify first, read-only):**

```sh
# server healthy + public path green (from any host):
curl -s 'https://api.hackertarget.com/httpheaders/?q=https://vpn.athanor.fyi/health'
                                    # expect 200, application/health+json
# node census (numeric IDs only — v0.29.4 rejects names):
kubectl -n headscale-system exec sts/headscale-sample -c headscale -- headscale nodes list
kubectl -n headscale-system exec sts/headscale-sample -c headscale -- headscale users list
                                    # ID 1 = anerleon
```

**Key ceremony (human-lane, one key, one recipient):** the human mints —
never the agent, never printed into chat. If you are the human, in your
shell:

```sh
kubectl -n headscale-system exec -it sts/headscale-sample -c headscale -- \
  headscale preauthkeys create --user 1 --expiration 1h
```

Capture the printed key directly into the phone; never paste it into chat
or a transcript. For personal devices: single-use, ≤1h expiry (defaults).
Do NOT pass `--tags` (tags come from the key, not the client) and do NOT use
`--reusable` for a phone.

**Phone steps (Tailscale Android app):** — canonical flow vendored at
`docs/research/tailscale-android-headscale-enrollment.md` (headscale official
docs + tailscale issue #16001). The main-screen **Log in** button is NOT the
preauthkey path: it uses tailscale.com and redirects there.

1. Any network. Blocky/Hairpin no longer matter: one URL everywhere.
2. ⋮ → **Accounts** → kebab (three dots) → **Use an alternate server** →
   `https://vpn.athanor.fyi`. If a login browser opens, **close it**.
3. ⋮ → **Accounts** → kebab → **Use an auth key** → paste the key.
4. Only if needed, tap **Log in** on the main screen (after step 3).
5. Stale node identity from the old enrollment: remove that account from
   Accounts first. On the server, the old node record (ID 5) may remain
   offline — do not delete it unless the human explicitly authorizes
   `nodes expire -i 5` / `nodes delete -i 5`.

**Verify by effect (both sides, same window):**

```sh
# server: node appears Connected, last seen = now
kubectl -n headscale-system exec sts/headscale-sample -c headscale -- headscale nodes list
# road relay selection — client-side netmap must carry public DERP regions
# (on a device you can shell into):
tailscale debug netmap | python3 -c 'import sys,json; d=json.load(sys.stdin); print(len(d["DERPMap"]["Regions"]), "regions")'
                                    # expect 29 (nyc/sea/sao/ams/... + 999 embedded)
```

On the phone the equivalent is the app's diagnostics / `tailscale status`
if you have a shell: look for `relay: derp-*` on a peer. An idle node with
no active peers shows no relay chosen — that is normal, not a failure.

**Android trust:** the `.fyi` path presents a public-root cert (Cloudflare
edge). Android ignores user-installed CAs (tailscale#8085), so a `.local`
name or a private-CA cert can never work for the phone — always `.fyi`.

## Never-do gates

- Never `--advertise-tags` with a pre-auth key: tagged nodes inherit tags
  from the key — the server rejects client-sent tags before any policy check.
- Never mint, print, log, or commit a key. Mint only on explicit per-case
  authorization naming the recipient; default path is human mints/holds/consumes.
- Never `policy set`, approve routes, or touch server state — census only,
  hand node IDs to the server skill.
- Root daemon required; `sudo` drops mise PATH (`secure_path`) — use
  `/usr/local/bin` symlinks or `sudo env "PATH=$PATH"`. Same privilege for
  daemon and CLI (shared socket).

## Verify by effect, then close

`tailscale status` (peers + exit offers), `tailscale ping <peer>`,
`exit-node list`; server side: `nodes list` Connected + `list-routes`
Approved (autoApprovers fire for tagged nodes — no manual approve). Record
verbatim outputs in the feature log.

## Failure map

| Symptom | Meaning |
|---|---|
| Spinner forever + no `machine/register` in server logs | Two causes measured: (a) stale Blocky split-horizon to Envoy VIP — check `.245` HAProxy mapping; (b) `Log in` button uses tailscale.com, not the preauthkey path — use `Use an alternate server` + `Use an auth key` (or Termux `tailscale up`). |
| Edge 530 + cloudflared/headscale crashloop | DNS cascade: Tailscale overwrote host `/etc/resolv.conf` with MagicDNS `100.100.100.100` → CoreDNS `forward . /etc/resolv.conf` SERVFAIL → tunnel and DERP-map fetch fail. Restore `/etc/resolv.pre-tailscale-backup.conf`, `tailscale set --accept-dns=false`, restart coredns → cloudflared → headscale (in that order). |
| `adb input text` garbles a URL/key | IME bug on the Honor: use Termux SSH CLI, never ADB text injection for credentials. |
| 403 + zero server log lines | Envoy-edge rejection (ALPN-less TLS); use `.245` HAProxy TLS front, not the retired `.244` bypass |
| `requested tags … invalid` | Client sent `--advertise-tags`, or the key lacks the tags |
| `requires mentioning all non-default flags` | Stale prefs → add `--reset` |
| `failed to connect to local tailscaled` | Daemon not running as root |

## Pointers

- `docs/guides/tailscale-usage.md` — human runbook + troubleshooting (normative for client behavior).
- `phone-node` skill — device vs execution channel; `phone:agent` loader; ADB reverse fallback.
- `apps/headscale/README.md` — server posture, key standard, deferred
  items.
- `odd/tasks/headscale-setup.md` — live enrollment status.
- `odd/tasks/vpn-fyi-road.md` L2-L7 — the 2026-11-19 control-plane fix +
  DERP map that this enroll flow depends on.
