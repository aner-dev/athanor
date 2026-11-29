# ADR-160: One Stable Soulseek Identity Behind the VPN

- **Status:** Proposed
- **Date:** 2026-11-23
- **Deciders:** Aner
- **Technical Domain:** Security / Secrets / PKI (Soulseek lane)

## Context

[ADR-123](123-soulseek-lane-engine-choice.md) chose the engine and the bridge
for the Soulseek lane (`slskd` + `soularr`, import still Lidarr's). It did not
decide **how many network identities** the lane holds. This record decides that
axis only: it is a new decision, not a rewrite or supersession of ADR-123.

Soulseek is an unencrypted protocol. Server login carries the username and
password in the stream, `FileSearch` ties every query to that identity, and
`GetPeerAddress` / `ConnectToPeer` expose IP and port to the server and to peers
([SLSKPROTOCOL](https://nicotine-plus.org/doc/SLSKPROTOCOL.html),
[`docs/research/nicotine-tor-vpn-privacy.md:50,52-57`](../research/nicotine-tor-vpn-privacy.md)).
The house rule is narrower and older than any client choice: **"nunca P2P sin
VPN"**
([`docs/research/music-acquisition-rationale.md:8,15`](../research/music-acquisition-rationale.md),
[`docs/adr/123-soulseek-lane-engine-choice.md:42`](123-soulseek-lane-engine-choice.md)).

More accounts do not multiply anonymity. All accounts leaving through one VPN
exit share that exit IP, and the server can correlate them by timing, share
contents and client version. The official rules cap **5 clients per IP** and
disallow automated clients
([slsknet.org/rules.html](https://www.slsknet.org/rules.html)); usernames are
recycled after **30 days without login**
([slsknet.org/news/node/748](https://slsknet.org/news/node/748)). A second
identity therefore adds surface, not separation.

The threat-model ceiling is explicit: a VPN hides the home IP but the provider
still sees metadata; `slskd` has no native Tor mode (only a generic SOCKS5
proxy in upstream config); Cigorette covers only the login leg; and the Tor
Project discourages P2P over Tor
([`docs/research/nicotine-tor-vpn-privacy.md:31-44,71-79`](../research/nicotine-tor-vpn-privacy.md)).
The real leak verification is still open as **T-V1..T-V5** in that research
document — this ADR records policy, not a passed leak test.

## Decision

1. **Run exactly one stable Soulseek identity**, held by the `slskd` access
   layer, always behind the VPN with the kill-switch active. The idle shape
   from ADR-123 stays in force until the paid VPN lane exists; no identity
   ever transfers over a direct route.
2. **Do not create additional accounts for anonymity.** Multiple accounts from
   the same exit are correlatable, so they are rejected as a privacy control.
3. **Rotation is an availability action only** — a ban or a corrupted identity
   — and must carry a recorded reason in the lane's decision log. Rotation is
   never a routine hygiene gesture or an anti-correlation tactic.
4. **The credential shape goes through the contract/ESO payload and the
   keyring/OpenBao conventions**, never into chat, a transcript, a manifest
   literal, or a documentation example. One identity means one payload and one
   rotation path; ADR-123's `k8s/media/slskd` payload boundary remains the
   single owner of the network credential material.

## Consequences

### Positive

- One identity, one credential, one rotation: no second copy to find later and
  no ambiguous account to blame when transfers fail.
- The decision is honest about its ceiling: privacy is *location hiding behind
  a VPN*, not anonymity, and the open leak tests are not silently promoted to
  green.
- A ban has a defined, auditable recovery path instead of an improvised
  "let's make another user" reaction.

### Negative / Trade-offs

- **No anonymity is gained.** The VPN provider still sees metadata, and the
  protocol remains username + query + IP in the clear to the parties that see
  those legs.
- **One reputation surface.** A ban or a poisoned share history affects the
  only identity the lane has; availability rotation costs the recorded reason
  and the rebuild of trust/shares.
- **The kill-switch is a standing dependency.** Removing it invalidates this
  ADR's premise even if the manifests still look correct; T-V1..T-V5 stay
  tracked in the research document until actually run.

## Related ADRs

- [ADR-123](123-soulseek-lane-engine-choice.md) — engine and bridge choice;
  this ADR adds the identity-count rule without changing that decision.
- [ADR-053](053-adr-lifecycle-standard.md) — status vocabulary and append-only
  history this record is written under.
- [ADR-055](055-adr-governance-standard.md) — metadata lock and atomic
  INDEX.md mirroring; this record carries no YAML frontmatter and no
  supersession.
