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

## Android re-enroll (phone, no ADB — the in-app flow)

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

**Phone steps (Tailscale Android app):**

1. Any network — home LAN or off-LAN. Since ADR-137/138 the same URL
   works everywhere: Blocky resolves `vpn.athanor.fyi` to the in-cluster
   HAProxy TLS front, and off-LAN the Cloudflare edge/tunnel reaches the
   same HAProxy. No network-dependent server switching.
2. In the app: ⋮ → **Accounts** → **Log in** → **Other server** (or the
   "Use custom server" field) → `https://vpn.athanor.fyi`.
3. Authenticate. If the app asks for a key, paste the minted pre-auth key;
   if it opens a browser login instead, sign in with the server's configured
   auth method and approve from the headscale side when prompted.
4. Stale node identity from the old enrollment: ⋮ → Accounts → **Log out**
   first, then re-login. On the server, the old node record (ID 5) may remain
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
| Spinner forever + no `machine/register` in server logs | Stale Blocky split-horizon still sending LAN clients to the Envoy VIP; check the `vpn.athanor.fyi` mapping is the HAProxy Service (ADR-137). |
| 403 + zero server log lines | Envoy-edge rejection (ALPN-less TLS); use the `.244` bypass |
| `requested tags … invalid` | Client sent `--advertise-tags`, or the key lacks the tags |
| `requires mentioning all non-default flags` | Stale prefs → add `--reset` |
| `failed to connect to local tailscaled` | Daemon not running as root |

## Pointers

- `docs/guides/tailscale-usage.md` — human runbook + troubleshooting (normative for client behavior).
- `apps/headscale/README.md` — server posture, key standard, deferred
  items.
- `odd/tasks/headscale-setup.md` — live enrollment status.
- `odd/tasks/vpn-fyi-road.md` L2-L7 — the 2026-11-19 control-plane fix +
  DERP map that this enroll flow depends on.
