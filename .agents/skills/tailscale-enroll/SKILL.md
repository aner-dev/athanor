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

## Android re-enroll (2026-11-24) — Android APP is the client, Termux is the control channel

**Decision (measured): enrollment must happen in the Android Tailscale app.**
There is no `tailscale` package in Termux and the Linux static tarball fails
on Android (`has unexpected e_type: 2`, bionic ≠ glibc). ADB `input text`
corrupts strings on this Honor (`https://…` → `Https://…` →
`Gttps://VPN. Athan or. Fyi…`, measured repeatedly), so **never inject URLs
or keys with `adb input text`**. What works: ADB for taps/screens, Termux
clipboard (`termux-clipboard-set`) over SSH for text values.

ADB vs Termux roles (do not conflate — Android UID boundary):
- ADB = device channel: `pm enable/clear`, `am start`, `logcat`, UI taps via
  `uiautomator dump` + `input tap`. Cannot read the app's private dir.
- Termux SSH = text/diagnostic channel: clipboard staging, `curl` probes from
  the phone, evidence capture. Cannot read `com.tailscale.ipn` files (different
  UID) nor bind netlink; `uiautomator` gets Killed there.
- Compose switches ("Use Tailscale subnets", exit-node selection) do NOT
  respond to `adb input tap` on this device — those need a human tap.

SSH into Termux: use the `honor` alias WITH
`-o IdentityAgent=/tmp/phone-agent.sock` (alias otherwise pins KeePassXC's
agent and offers `id_ed25519` → Permission denied). Load the dedicated agent
with `eval "$(mise run phone:agent)"` from `homelab.fix-vpn-fyi-road`.
If the AP isolates WiFi clients, `adb reverse tcp:9022 tcp:8022`.

Working enroll sequence (all verified 2026-11-24):
1. `adb shell pm enable com.tailscale.ipn`; launch; `Get Started`.
2. ⋮ → Accounts → ⋮ → **Use an alternate server** → type the LAN control URL
   on the DEVICE (the URL field resisted clipboard paste):
   `http://192.168.100.244` — CF Tunnel strips the TS2021 Upgrade header, so
   the public `.fyi` URL CANNOT complete enrollment (see
   `docs/til/2026-11-24-tailscale-mobile-enroll-discriminators.md`).
3. ⋮ → Accounts → ⋮ → **Use an auth key** → paste the key from the Termux
   clipboard (long-press field → Paste). Or let the app open the web-auth
   "Node registration" page and register from the server:
   `headscale auth register --auth-id <id> --user anerleon`
   (**string username**, not the numeric ID used by `preauthkeys create`).
4. Finish onboarding; verify by effect, NOT by UI alone:
   `machine/register` in server logs + `nodes list` Connected.
5. Human taps: "Use Tailscale subnets" ON, EXIT NODE → `athanor-node-01`,
   "Allow LAN access" ON. The host must advertise first:
   `doas tailscale set --advertise-exit-node --advertise-routes=192.168.100.0/24`.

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
| Spinner forever + no `machine/register` in server logs | CF Tunnel stripped the TS2021 Upgrade — enroll via LAN `http://192.168.100.244` or the HAProxy `.245`, not the public `.fyi` URL. Also check the `Log in` button (uses tailscale.com, not the auth-key path). |
| 500 + "no upgrade header" on `POST /ts2021` | CF L7 stripped `Upgrade`. Probe from the PHONE: `.244`/`.245` = 400 (header arrives), public tunnel = 500 (lost). Road needs VPS L4. |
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
