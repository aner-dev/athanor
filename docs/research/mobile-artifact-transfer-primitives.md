# Mobile artifact-transfer primitives — evaluation

Status: axis-level decisions recorded; nothing deployed.
Date: 2026-11-26. Companion note: `docs/research/sftpgo-artifact-broker-evaluation.md` (broker option, rejected with triggers).
Scope: how artifacts (screenshots, logs, small files) move between the phone lane and the host lane, per initiation direction.

## The axis, not one tool

| Need | Primitive | State |
| ---- | --------- | ----- |
| Agent pulls / orders artifacts from the PC | `scp` over the Termux `sshd` (part of `ssh`, ship-with-OpenSSH 9.x over SFTP) | **the plan**; blocked on the L1 bootstrap |
| Phone pushes with no terminal, from outside the LAN | Taildrop | viable, constrained by the tagged-node rule (below) |
| Human, same L2, share sheet | KDE Connect | separate lane `feat/host-device-bridge`; deployment **deferred until the Arch Linux switch** |
| Continuous two-way folder sync | Syncthing | deferred by the operator; own lane, own day |
| Ad-hoc HTTP endpoint on the PC | "drop server" | **rejected**: a symptom of the missing channel, not a design |
| Governed upload broker (browser upload, quotas, S3, audit) | SFTPGo | **rejected for now**; see the companion note for flip triggers |

## Taildrop on headscale: supported, with one rule that decides the topology

- Supported since headscale **v0.9.1** (issue #118 → PR #122, 2021-09). The control plane only
  has to put `https://tailscale.com/cap/file-sharing` into each node's `CapMap`; the transfer
  itself is peer-to-peer over the existing WireGuard paths (tailscaled peerapi). There is no
  `/file-put` endpoint on the control plane.
- The pinned homelab version, **v0.29.4**, has `taildrop.enabled: true` by default, so the
  capability is emitted today. The kill-switch itself only landed in the 0.28.x era (PR #2955).
- **Same-user only, and tagged nodes can neither send nor receive** (headscale
  `integration/general_test.go`, cases `TaggedCannotSend` / `TaggedCannotReceive`, enforced
  after PR #2955 closed the inverse bug #2462).
- Consequence: the phone (`honor-x6a-plus-1`, `100.64.0.3`, untagged, user `anerleon`) can
  **send**; the host (`athanor-node-01`, `100.64.0.2`) is tagged `tag:exit` + `tag:router` and
  therefore **cannot receive**. The limit is on the receiver's tag, not on the phone.

## Option: a second `tailscaled` instance on the same host (userspace networking)

Mechanics: a second daemon, own state dir and socket, `--tun=userspace-networking`, enrolled
as an **untagged** node of the same user (`--hostname athanor-inbox`). It cannot be an exit
node or subnet router — it does not need to be: it only receives files and writes them to a
directory.

Cost analysis (estimates, to be measured before adoption):

| Dimension | Estimate | Note |
| --------- | -------- | ---- |
| RAM | ≈40–60 MB RSS idle | tailscaled ~20–40 MB plus a gVisor netstack for userspace mode |
| CPU | ≈0% idle; a few percent during a transfer | userspace stack is slower than the kernel path; irrelevant for screenshots and logs |
| Disk | state file (KB) + logs | no volume, no database |
| Kernel surface | **none** | no tun device, no routing rules, no iptables changes |
| LAN listener | **none** | it only dials out to the control plane and takes p2p over UDP/DERP |
| Config complexity | low: one command line, one state dir, one hostname convention | the real friction is the second identity, not the flags |
| Maintenance | binary upgrades + node key expiry | one more daemon to supervise |
| Security risk | a **second tailnet identity on the same box** | node compromise = a tailnet member within ACL scope; must never get exit/router roles, and the inbox directory must be written with an explicit owner |

**The honest reading: resources are not the problem.** Fifty megabytes and no kernel surface is
cheap by homelab standards. The costs that actually matter are different:

1. **Two identities on one host.** One tagged node (exit/router) and one untagged (inbox) on the
   same machine invite `100.64.0.x` confusion in every future debugging session. Mitigable with a
   naming convention, not eliminable.
2. **One more supervisor, at the worst moment.** The host is on OpenRC today and switches to
   Arch/systemd within days. Any service built now is built twice.

ROI verdict: **not worth building now.** It is cheap in resources and expensive in timing, and the
need it serves (phone pushes with no terminal from outside the LAN) is not yet a recurring pain.
Adopt when both hold: the Arch switch is done, **and** the case actually appears. Then it is about
thirty minutes of work and ~50 MB — which is exactly why building it on speculation is the bad deal.

Cheaper alternative at that moment: enroll the **laptop** as the untagged receiver (zero new
daemons on the homelab host). It loses to the second instance only if the laptop is not usually on,
and wins outright if it is.

## `bropines/tailsocks` — evaluated, discarded

An **unofficial Tailscale Android client** (Kotlin + embedded upstream `tailscaled`, BSD-3-Clause,
~214 stars, single maintainer, very high release cadence, README credits LLMs for large parts of
the code). It is neither a Taildrop alternative nor a SOCKS-only proxy: it *implements* Taildrop end
to end on the phone (share-sheet send, receive into a chosen folder) and supports headscale 0.25–0.30,
plus SOCKS5/HTTP proxy modes without the VPN permission.

**Verdict: do not adopt.** It would replace a maintained official client with a single-maintainer
fork for capability the official client already has (Taildrop send). Deferred with two concrete
reopen triggers only:

1. The Android `VpnService` single slot turns out to conflict with what the on-phone agent needs
   (the one open risk in the phone lane), or
2. a SOCKS5/HTTP-proxy mode without a system tunnel becomes an actual requirement.

"Interesting" is not a trigger.

## Verification recipes (when any of these is built)

- `scp`: pull a known file from the phone's shared storage, confirm byte size and checksum match;
  then pull with the key removed and confirm it fails.
- Taildrop to an untagged receiver: send from the phone share sheet, confirm the file appears in
  the receiver's inbox directory with the expected owner; then repeat from a **tagged** node and
  confirm it is refused (the rule must be observable, not assumed).
- Second `tailscaled` instance: `tailscale --socket=… status` shows it online and untagged;
  `taildrop` lands a file; kill the daemon and confirm the node goes offline (so the supervisor's
  absence is visible rather than silent).

## Unverified

- Measured RSS/CPU of a userspace-mode `tailscaled` on this host (the numbers above are estimates).
- Taildrop performance through a userspace netstack.
- Whether the tailnet ACL in `apps/headscale/base/headscale-server.yaml` needs an explicit rule for
  an untagged inbox node, or whether the existing `group:admins` grants already cover it.
- KDE Connect behaviour over the tailnet with a manual `100.x` address on current versions
  (upstream report `tailscale/tailscale#14476`); the deployment now lands after the Arch switch.
