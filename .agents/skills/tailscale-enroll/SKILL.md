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
identity). While the Envoy 403 is open, enroll via `http://192.168.100.244`
instead (proven bypass; road use still needs the `.fyi` fix).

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
| 403 + zero server log lines | Envoy-edge rejection (ALPN-less TLS); use the `.244` bypass |
| `requested tags … invalid` | Client sent `--advertise-tags`, or the key lacks the tags |
| `requires mentioning all non-default flags` | Stale prefs → add `--reset` |
| `failed to connect to local tailscaled` | Daemon not running as root |

## Pointers

- `docs/guides/tailscale-usage.md` — human runbook + troubleshooting (normative for client behavior).
- `apps/headscale/README.md` — server posture, key standard, deferred items.
- `odd/tasks/headscale-setup.md` — live enrollment status.
