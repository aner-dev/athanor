---
name: phone-node
description: >
  Trigger: phone as node, Termux sshd, adb wireless, honor,atrás phone lane,
  phone reverse, phone-node. Treat an Android phone as a homelab lane node:
  Termux sshd is the exec channel, adb is the device channel. Covers pairing,
  dedicated keys, keepalive, TCP-reverse lanes, and closeout. Never weakens
  harness safety policy; agent-side SSH auth goes through a proposed wrapper.
license: Apache-2.0
---

# Phone Node

The phone is a lane node with two channels that do not overlap. adb can never
execute inside Termux (Android UID boundary: `adb shell` is user `shell`,
Termux is `u0_aXXX`); SSH is the only exec channel. Kernel UID boundary (measured): `adb shell`
runs as uid `shell`, Termux as `u0_aXXX` — cross-UID `kill` answers
`Operation not permitted`, so adb can never revive, signal, or write into
Termux; device-level ops only (`am`, `dumpsys`, `logcat`, `settings`,
`reverse`, `force-stop` as last resort).

## Access and identity

- **Exec (Termux):** `sshd:8022` + ed25519 **dedicated per device**
  (`~/.ssh/mobile_<device>`, empty passphrase, comment `<user>-<model>`).
  No other key ever touches the phone.
- **Client config (PC `~/.ssh/config`, human-owned, REQUIRED):** if the
global config pins `IdentityAgent` or `IdentitiesOnly`, both win over env
(measured: env socket ignored, agent keys never offered). Add a per-device
stanza overriding both:
`Host <alias>` / `HostName <lan-ip>` / `Port 8022` / `User u0_aXXX` /
`IdentitiesOnly yes` / `IdentityFile ~/.ssh/mobile_<dev>` /
`IdentityAgent /tmp/phone-agent.sock`. The agent then runs `ssh <alias> …`
with no paths and no env.
- **Agent loader: `phone:agent` wrapper** (`mise run phone:agent`, human
  terminal, `gh:agent`/`gt:agent` shape). The human evals its output once per
  reboot; agent shells use the fixed socket `/tmp/phone-agent.sock` directly
  (no path handoff). The dedicated key has no passphrase, so eval never
  prompts and plain ssh-agent never asks per-use confirmation. Key material
  never enters any transcript, and the agent never reads `~/.ssh`. Until the
  human evals it, SSH steps stay human-run from agent pastes. Closeout:
  `pkill -f "ssh-agent -a /tmp/phone-agent.sock"`.
- **Device (adb):** wireless pairing + `adb connect`; `am`, `dumpsys`,
  `logcat`, `settings`, `reverse`. Nothing secret transits adb.
- **Phone holds zero homelab secrets.** No OpenBao root, no SOPS keys, no
  producer tokens. Device-scoped tokens only (gateway pair token, `phone`
  ntfy token), rotated at closeout.
- **Harness safety policy is not modified for this lane.** A blocked path
  is routed around (wrapper pattern), never punched through.

## Hard Rules

- Termux is F-Droid only; `sshd` must answer on 8022 before any lane step.
- Keepalive trio against sleep-death: `wifi_sleep_policy=2`,
  `dumpsys deviceidle whitelist +com.termux`, screen-on (Caffeinate) for
  the session. A stuck `sshd` (state D) is killed from inside Termux
  (`pkill -9 sshd; sshd`) — adb cannot signal that UID.
- Lanes ride `adb reverse` (phone:port → PC:port), never clearnet binds.
  Verify each lane from the phone side, not the PC side.
- One paste per command on human-run steps (multi-line paste eats `&&`).
  `printf '%s\n'` one-liners; heredocs banned.
- Closeout always: rotate transcript-exposed tokens, stop bg forwarders,
  `adb reverse --remove`, unpair only if the device is retired.
- Termux-side `~/.local/bin/sshd-keep.sh` supervisor revives D-state or dead
  `sshd` every 60s (agents deploy it via scp; log in `~/.local/share/`).
  Post-reboot one-liner in the script header; closeout kills it. The manual
  `pkill` era is over.

## Decision Gates

| Need | Channel | Command |
|---|---|---|
| Run as Termux user | SSH exec | `ssh -i ~/.ssh/mobile_<dev> -o IdentitiesOnly=yes -p 8022 u0_aXXX@<ip>` |
| Device state, logs, intents | adb | `adb shell {dumpsys,logcat,am,settings}` |
| Phone → PC service | reverse | `adb reverse tcp:<phone-port> tcp:<pc-port>` |
| Transport: tailnet healthy | tailnet IP | direct (preferred steady state) |
| Transport: tailnet broken | reverse lane | localhost + forwarder (temporary, documented) |

## Execution Steps

1. Bootstrap: Termux (F-Droid) → `pkg install -y openssh curl` → `passwd` → `sshd` → `whoami`.
2. Pair/connect adb; record `<ip>:<port>` (port rotates, re-pair on change).
3. Key: generate dedicated key, push `authorized_keys` (600), prove passwordless `KEY_OK`.
4. Harden: keepalive trio above; confirm `sshd` survives a sleep cycle.
5. Lanes: gateway on 127.0.0.1 + reverse pair (`/api/pair` needs
   `Content-Type: application/json`); ntfy forward + reverse, app subscribes
   per `docs/conventions/ntfy-topics-and-auth.md` (user `phone`, alert topics).
6. Verify by effect from the phone (authed status JSON, notification vibrates).
7. Closeout per Hard Rules; record decision + token rotations in the task Log.

## Output Contract

Return: IP/port used, key name, which lanes proven from the phone side with
exact evidence, every token/secret touched (names only) and its rotation
state, and open gates (human taps, merges, headscale fix).

## References

- `docs/conventions/ntfy-topics-and-auth.md` — users/topics/tokens standard.
- `.agents/skills/keepassxc-cli/SKILL.md` — pop-up discipline precedent.
- `odd/tasks/zeroclaw-mobile-agent.md` L10-L12 — the lane this skill distills.
