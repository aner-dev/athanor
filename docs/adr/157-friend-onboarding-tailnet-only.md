# ADR-157: Friend onboarding stays on the tailnet — public exposure of the messaging relay rejected for now

## Status

Proposed. Date: 2026-11-27.

Supersedes: none. Superseded-by: none.
Amends: ADR-153 (the relay pair remains tailnet-only; this ADR adds the friend-onboarding decision ADR-153 did not cover).

## Context

The relay pair built under ADR-153 works, is observable and is proven by effect. What it does not do
is serve **anyone but the operator**, and that became a concrete question: "¿hablemos por nuestro
propio server?" The operator asked whether a service should be exposed to the internet over TLS,
whether that is too much risk, and whether bringing a friend onto the tailnet is better.

`docs/research/simplex-relay-public-exposure-risk.md` (T2 of `odd/tasks/simplex-relay-hardening.md`)
answers that from measurement. The load-bearing facts:

1. **The access path is CGNAT.** Publishing the relay would require a second public host, and that
   host's 443 is already taken by the tailnet control plane (ADR-137/ADR-138). Public exposure is
   therefore not a Service edit; it is a new machine with a new failure domain.
2. **Admission control is one shared queue password.** `smp-server`'s address is
   `smp://<certificate-fingerprint>:<create_password>@<host>`; anyone who learns it can create queues
   on the relay. There is **no per-friend account and no per-friend revocation** — the protocol does
   not offer one. Rotating the password re-issues every client's saved address.
3. **The address is bound to the certificate**, so "publish temporarily and take it down" is not
   available: changing the certificate or its CN produces a new address and re-onboards everyone.
4. **Exposing makes the operator a metadata custodian** for other people's conversations — source
   addresses, queue ids, timing — with the legal exposure that follows from holding them.
5. **A live credential defect sits on the same path**: the `smp` start banner, which contains the
   queue password, is shipped by the filelog collector into VictoriaLogs with the store's retention
   (`docs/research/simplex-relay-public-exposure-risk.md`, §5.4). Today that store is tailnet-only.
   Any public exposure decision must treat this as a blocking prerequisite, not a follow-up.
6. **The relay is identity-anchored** — domain, billing, host — so it sits outside the anonymity
   harness by construction (`~/sysadmin/docs/conventions/anonymity-threat-model.md`, "Scope
   boundary"). No anonymity claim may be made for it in either direction, and this ADR makes none.
7. **The tailnet alternative is nearly wired**: one grants row, one tag, and a single-use preauth key
   with a short lifetime; the existing node already routes `192.168.100.0/24`.

## Decision

1. **Friend onboarding stays tailnet-only.** The relay is not exposed to the public internet. A
   friend who wants to use it joins the tailnet with a single-use, short-lived preauth key.
2. **Their reach is scoped to one service, not to the network.** The ACL grants a friend exactly
   `<VIP>:<relay port>` — SMP `192.168.100.246:5223` and, only if files are needed, XFTP
   `192.168.100.247:8443`. It is not LAN membership and not cluster access.
3. **Public exposure is rejected on the evidence above, not on taste.** The rejection is recorded with
   its reversal conditions (§5) so that it is a decision with a boundary, not a permanent ban.
4. **The queue-password log defect is a prerequisite, not a nice-to-have.** Before any exposure is
   reconsidered, the credential must be kept out of the log store and the log retention for that line
   must be measured. That work belongs to its own lane; it is not performed here.
5. **The ADR makes no anonymity claim** for the relay, and none is implied by the tailnet: a single
   endpoint concentrates metadata rather than mixing it
   (`docs/research/2026-11-27-messaging-privacy-ssot-hated-one.md`, §5.2).

## Consequences

### Positive

- **No new internet-facing surface.** The daemons keep listening on a LAN VIP; nothing is published.
- **ADR-153 stays true.** No amendment is needed to the tailnet-only posture, only a friend-onboarding
  rule.
- **Blast radius is expressible**: one VIP, one port, revocable by removing one grants row and one
  tag — which is exactly what public exposure cannot offer, since the shared password cannot be
  revoked per person.
- **The decision is cheap to revisit**: the work is already 90 % wired, so a future "publish it" has a
  known starting point rather than a redesign.

### Negative / trade-offs

- **The friend installs more than the app**: Tailscale plus a key you hand them. That is friction a
  public relay would not have, and it is a credential of yours on their device.
- **Their node enters your inventory**, and their device compromise is now a tailnet member (scoped,
  but a member).
- **You remain the single point of failure** for their messaging: one node, `Recreate`, one replica.
  A restart is a dark window for them too.
- **No multi-recipient story.** This decision explicitly does not scale to "many unmanaged people".

### Declared unknowns

1. Whether headscale v0.29.4 grants accept an IP/CIDR in `dst`; the fallback is a tagged router node
   plus a host firewall rule, and that fallback is not yet proven either.
2. The VPS edge's live state, bandwidth and provider flow-log posture were not measured (E3).
3. Whether the queue-password banner is currently the only credential-bearing log line; the sample
   was 23 lines, not a proof.
4. The friend-side experience (Tailscale on Android alongside the SimpleX app, battery and
   reconnection behaviour) is unmeasured because no friend has been onboarded.

## Considered Options

| Option | Verdict | Why |
|---|---|---|
| **Public exposure on 443 via the VPS edge** | **Reject** | CGNAT forces a second public host whose 443 is already headscale's; shared password with no per-friend revocation; operator becomes metadata custodian; a live credential-in-logs defect rides the same path |
| **Tailnet with a one-service ACL** | **Adopt** | No published surface, revocable per person, already wired, and the trust granted is one port rather than a network |
| **Friend uses a public relay and you stay reachable there** | **Reject** | It discards the property the relay exists for — custody of the queue state and no third-party dependency |
| **Move the friend link to a Tor-class messenger (Briar/Cwtch)** | **Defer** | Correct answer *if* anonymity of that link becomes a requirement; a different project with its own ADR, and nothing measured here |
| **Publish and take down when not needed** | **Reject** | The address is bound to the certificate, so there is no cheap "temporary" state |

## Reversal conditions

This ADR reopens — and only then — when all of the following hold:

1. The recipients are many and unmanaged, so distributing a preauth key per person stops being
   reasonable.
2. The queue-password banner no longer reaches any log store, and the log path for the `simplex`
   namespace has a measured retention.
3. An abuse and retention posture exists for other people's metadata, written down, with the legal
   exposure accepted explicitly by the operator.
4. DDoS and storage-exhaustion handling exist, because a public relay with a shared password will be
   found by scanners.
5. A public host is available whose 443 is not already committed to the tailnet control plane.

## References

- Risk audit: `docs/research/simplex-relay-public-exposure-risk.md`.
- Privacy ranking applied to this pipeline: `docs/research/2026-11-27-messaging-privacy-ssot-hated-one.md`.
- Relay decision: ADR-153. Bridge decision: ADR-156. Host/edge split: ADR-137, ADR-138.
- Threat frame and grades: `~/sysadmin/docs/conventions/anonymity-threat-model.md`.
- Lane: `odd/tasks/simplex-relay-hardening.md` (T3), branch `docs/simplex-relay-hardening`.
