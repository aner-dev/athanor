# Why Vaultwarden exists here — and when it does not pay for itself

This deployment is for **sync, sharing and governance of human credentials under the existing
Authelia identity plane**. It is **not** stronger encryption than the KDBX in KeePassXC, **not**
machine secrets (OpenBao remains the machine-material SSOT), and **not** a KeePassXC replacement.
Without a real networked use it is cost without realized benefit: keep KeePassXC and revisit.
This file is the SSOT for *why*; the guides are for *how*.

## What KeePassXC already gives you / what Vaultwarden adds with a real trigger

| KeePassXC already gives you | Vaultwarden adds only with a trigger | Honest cost |
|---|---|---|
| Local client-side-encrypted KDBX; the GUI is the human vault and recovery source | Server-held state for standard Bitwarden clients | No crypto gain; deployment alone adds no safety, only metadata/availability to operate (audit A1) |
| Owner-verified KeePassXC-Browser fills | Approved Bitwarden extension / web vault as the standard-client UX | Server **and Authelia** dependency for new sign-ins; **master password still required**; more UI/ops surface (ADR-140/142) |
| One workstation, offline, no service; single-human discipline | Sync to a second device; collections, shared boundary, user lifecycle | Multi-device and sharing are **conditional triggers**, not facts (ADR-134 §S7); groups are version-dependent, event logs not shipped (audit C1–C4) |
| Machine material in OpenBao; KDBX backups you can already restore | Nothing for machine secrets — no credential moves; a server-state backup object | Non-goal under ADR-134 §S5; **backup drill P6 pending**, no restore promise, plus upgrades/advisories/single-node downtime (audit F1/F4) |

## The decision history, without revisionism

- **ADR-134 §S5** (`:12-14`): KeePassXC is the local human vault, OpenBao the machine SSOT;
  Vaultwarden's value is only sync/sharing/governance — no crypto or machine-secret gain.
- **ADR-134 §S7** (`:14`, `:38`, `:50`): single node, single human, no demonstrated second device
  or sharing need. Multi-device/sharing are *conditional triggers*, not facts. **Option D (defer)**
  was the honest pre-decision state: "do not deploy" absent a trigger.
- The integration ODD S1/S5 asked for the functionality audit and the ROI question; the audit
  found no trigger. The operator later **authorized execution** (ODD L8, ADR-134 `:55`, Option A
  internal-only). Authorization is not a trigger.
- ADR-140 (native Authelia OIDC) and ADR-142 (browser extension) decide identity/client shape;
  both keep internal-only exposure and the mandatory master password. No new trigger recorded.

## Is it pulling its weight?

- [ ] A second device needs the same credential state (name it).
- [ ] A real sharing / collections / user-lifecycle need exists (name who and what).
- [ ] A governance requirement needs a server-backed human vault.
- [ ] Someone uses the standard Bitwarden UX (web vault or approved extension) for a named login.

All **no** → cost without realized benefit: keep KeePassXC and revisit. Any item turns **yes** only
with recorded evidence for that trigger; that, not the server's existence, changes the verdict.

## How this coexists with KeePassXC today

The KeePassXC GUI stays the human vault and **recovery source** while P6 is pending. **One fill
path per login** — KeePassXC-Browser *or* the approved extension, never both and never two copies
of a credential. **No bulk import or cutover**; machine material stays in OpenBao. See the
[client decision guide](vaultwarden-client-decision-guide.md) and
[human guide](vaultwarden-human-guide.md).

## Deferred work: mobile

The phone is a real second-device trigger, but mobile integration is explicitly
deferred to a **post-headscale-fix setup operation**: the phone node must be
`Connected` with the LAN route accepted and a phone-trusted TLS origin must be
decided before any mobile verdict changes. Until then, do not count mobile sync
as a realized benefit. See the [mobile integration guide](vaultwarden-mobile-integration.md).

## Evidence (links, not copies)

- [Functionality audit](../audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md) — capabilities,
  S5 reality check, conditional ROI (S7).
- [ADR-134](../adr/134-vaultwarden-exposure-options.md) — §S5/S7, Option D, authorization `:55`.
- [ADR-140](../adr/140-vaultwarden-authelia-sso.md) — OIDC; master password still mandatory.
- [ADR-142](../adr/142-vaultwarden-browser-extension.md) — extension; master password mandatory.
- [Integration ODD](../../odd/tasks/vaultwarden-integration.md) — S1/S5/S7 audit trigger and L8.
- Guides: [client decision](vaultwarden-client-decision-guide.md), [human](vaultwarden-human-guide.md).
