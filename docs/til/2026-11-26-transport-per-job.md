# A messenger is the right transport for one job, not for every job

**Rule.** Choose the transport per **transfer shape**, not per tool you already own. A messenger is
the best tool in existence for *asynchronous, cross-network, end-to-end delivery to a person or to
your future self*. It is a poor tool for *simultaneous, same-network transfer between two devices you
control*. Those are different jobs, and a relay you already built is not an argument for using it.

**The hammer.** We built a self-hosted SimpleX relay pair (SMP + XFTP) to drop a WhatsApp dependency,
then reached for it to sync the clipboard between a phone and a PC. Every layer of that attempt was
friction that the job never asked for: a headless CLI that segfaults without a TTY, a client two
protocol versions behind its own servers, contact links that assume the relay answers on 443, an
Android platform rule that forbids background clipboard writes anyway, and a store that expires
messages in 21 days. All measured on 2026-11-26. None of it is a defect in SimpleX — it is a defect in
**which job we handed it**.

## The matrix, by job

| Job | SimpleX + own relay | KDE Connect | LocalSend | Syncthing |
|-----|--------------------|-------------|-----------|-----------|
| Clipboard PC↔phone, same network | hack; Android forbids background clipboard writes | **native, bidirectional** | no | no |
| File phone↔PC, both online, same network | manual share, relay hop, 21-day expiry, XFTP quota | **yes, lands in a folder** | **yes, fastest** | yes (continuous folder) |
| File while the other device is **offline** | **store-and-forward, end-to-end encrypted** | no (both must be online) | no | yes (daemon on both, needs a folder) |
| File while the phone is on mobile data | **yes** (relay reachable over the tailnet) | only with the tailnet plus a manual peer IP | same caveat | yes, via relays |
| Messaging with another person | **the purpose** | no | no | no |
| Account or identity model | no accounts; per-device keys | device pairing (certificate exchange) | none; trusts the LAN | device IDs + shared folder secret |

The pattern is not "SimpleX bad". It is: **the unique column SimpleX owns is store-and-forward** —
delivery that does not require both ends to be awake, on the same network, at the same moment. Every
other row is owned by a purpose-built tool that is simpler, faster and has fewer failure modes.

## The two arguments that decide it

**Failure domains.** Routing the clipboard through the relay makes your clipboard depend on: the
relay's single node being up, the tailnet, the CLI's protocol version, the phone app being in the
foreground, and the XFTP quota. KDE Connect makes it depend on the LAN being up. Every dependency you
add is a way for a copy-paste to fail for a reason you will not guess at 23:00.

**Storage you pay for.** Files routed through your own XFTP occupy a 5 GiB quota on Longhorn and stay
there until they are downloaded or expire. That is self-inflicted storage cost to move bytes between
two devices you already own, over a network you already own. Purpose-built LAN transfer moves the same
bytes with zero retention.

**And the sunk-cost trap.** The relay exists, which is a reason to use it for **what it uniquely
does** — not a reason to use it for everything. A transport decision made because the infrastructure
is already paid for is a decision made by the infrastructure.

## Where the relay does earn its keep

1. **Messaging with people** — no accounts, no phone number, no third party. This was the goal.
2. **Handing yourself a file when the other device is asleep or off-network.** No LAN tool does this.
3. **Anything where the path is untrusted but the payload must stay end-to-end encrypted.**

## Where it does not

1. Clipboard sync on the same network → KDE Connect.
2. Sending a photo or an audio file to the PC that is right there → LocalSend (one-shot) or KDE
   Connect (integrated), LAN speed, no relay, no expiry.
3. Continuous folder mirroring → Syncthing.

## Reversal condition

If the phone is off-network (mobile data) and the PC is at home and both need the same bytes at
different times, the LAN tools stop applying and the relay becomes the correct choice. That is the
case it was built for; it is not the default case.

## What this cost to learn

A full session of debugging that was not debugging SimpleX but **fitting a messenger to a sync job**:
`odd/tasks/simplex-observability.md` (the observability lane), PRs #1010 (XFTP could not receive a
single file — `init` records the path but never creates the directory), #1015 (contact links assume
port 443), and the CLI findings recorded in `odd/tasks/synthetic-probe-blindness.md`'s sibling notes.
The relay itself never failed: TLS, certificate pinning and transport were verified repeatedly. The
mismatch was in the job description.

Related: `docs/guides/simplex-relay.md` (what the relay is for), ADR-096 Amendment 2026-11-26
(collector security context), `docs/til/2026-11-26-log-pipeline-silent-empty.md`.
