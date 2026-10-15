# Email Strategy — reference (personal PIM, homelab-adjacent)

**Status:** living reference 2026-10-12. Companion docs: `pimalaya-stack.md` (tool
doctrine, DRAFT), `pimalaya-ops.md` (intent router), ODD `odd/tasks/feat-pimalaya-pim.md`.
**Privacy rule:** roles and providers only — no addresses beyond already-public ones,
no secrets, ever. The account inventory (addresses, alias map) lives in the private
Obsidian vault, never here.

## Principles (settled, do not re-debate without new evidence)

1. **Compartmentation beats provider-picking.** Anonymity comes from per-service
   aliases (SimpleLogin), Tor/payment separation — not from the MX. No provider
   switch substitutes for alias discipline.
2. **No concentration, no sprawl.** Every live mailbox earns its place; parked
   providers stay parked with triggers, not nostalgia. (Ubi9 rule, generalized.)
3. **Email metadata is non-anonymous by protocol** (headers, MX logs) regardless of
   provider. Zero-access covers bodies, never metadata. Plan accordingly.
4. **Professional continuity is an asset.** A stable public address outweighs
   provider purism in bureaucratic contexts (deliverability, recognition, spam filters).
5. **Endgame is sovereignty:** own domain + self-hosted (Stalwart) decouples identity
   from providers. Every interim choice must migrate cleanly toward it (standard
   protocols only — no walled gardens for live mail).

## Provider analysis (audited 2026-10-12)

| Provider | Model / jurisdiction | E2EE reality | IMAP (CLI?) | FOSS | Verdict |
|---|---|---|---|---|---|
| Proton | Swiss corp, freemium | PGP opt-in; subjects/metadata plain; Bridge paid | via Bridge only | clients open, server closed | Professional anchor (free), nothing more for now |
| Tuta | German corp, freemium | Native incl. subjects; 2020 court-ordered monitoring capability (fought, lost) | NO (by architecture) | clients open | Encrypted vault for high-sensitivity; accepted walled garden |
| Disroot | Dutch nonprofit collective | No zero-access (user PGP or nothing); removed from PrivacyGuides (no 2FA/at-rest then) | YES standard | FOSS-first, federation | Daily personal ops (ethical pick, eyes open on limits) |
| Posteo | German Green company, €1/mo | At-rest incl. metadata; anonymous signup + cash | YES standard | closed | **Parked paid-favorite**: green energy aligns with values; NO custom domains (endgame conflict noted) |
| Mailbox.org | German Heinlein, €1/mo | PGP, groupware | YES + custom domains | closed | Parked; only edge over Posteo is own-domain-before-Stalwart |
| Infomaniak | Swiss independent corp | Opt-in encryption; proprietary platform | YES (`mail.infomaniak.com:993`, free tier addresses limited) | closed | Parked fallback; reliable-but-closed, ugly free addresses |
| StartMail/Mailfence/Runbox/Riseup | assorted | assorted, none decisive | partial/web-only | mixed | Scoped out: costly, closed, or web-only |
| Migadu | Swiss, ~$19/yr own-domain | standard IMAP | YES (unverified — rate-limited check) | closed-ish | HYPOTHESIS: ideal pre-Stalwart bridge; verify before acting |
| Stalwart (self-host) | own infra, own domain | full control | YES (+JMAP) | open | Endgame; blocked on network reality (residential port 25, PTR) — own track |

Community notes: Proton trust erosion 2025–26 (account suspensions, Lumo non-E2EE,
CEO politics) matters for activist threat models, not for a free anchor address.
Disroot→PrivacyGuides removal is architectural (see row), not ethical.

## Current kit & roles

- **Disroot** — daily personal ops (CLI working, TUI trial pending). Short handle held.
- **Proton ×2 (free)** — one is the LinkedIn professional anchor (UNCHANGED; LinkedIn
  stays `firstname-lastname@proton.me`). Other dormant. History: Export Tool (free)
  when migrating; Bridge only if live-ops need ever justifies ~$48–96/yr (it doesn't today).
- **Tuta** — encrypted vault, clients oficiales. No CLI path, by design.
- **SimpleLogin** — compartmentation layer: aliases forward to Disroot (repoint from
  Proton where applicable); outbound identity only for send-from aliases.
- **Domain `athanor.fyi`** (Porkbun, ~$5.66/yr, WHOIS privacy incl.) — infra/blog/git/
  future mail subdomains. Renewal verified at-cost (Porkbun, no promo trap).

## Tooling stance (pointers, detail lives in siblings)

- Daily: himalaya CLI (live/scripted) + TUI winner TBD (Herald vs Himalaya TUI, T1).
- Backup: Neverest → `athanor-backups`, restore-tested (T2).
- Agent ops: triage skill adapt (T3); Cardamum/Calendula conditional (T4).
- Herald extras valued but unverified in use: MCP (cache-only caveat), Memories→Obsidian,
  local AI. Demo decides.

## Value positions (recorded, not actions)

- **Green energy is a real criterion** (Posteo) — parked as paid-favorite for a future
  where paying makes sense; not now (Disroot free + working).
- **Reliable-but-closed (Infomaniak) loses to ethical-but-small (Disroot)** for daily
  use given FOSS identity — revisit only on Disroot failure with the T0.5 scorecard.

## Open decisions (in order)

1. TUI winner (T1) — after trials.
2. Stalwart network design (relay, PTR, inbound) — own track, blocks endgame only.
3. Migadu verification — before Stalwart, if a hosted own-domain phase is wanted.
4. Second domain for identity split — only if compartmentation demands it.
5. Vault need for contacts/calendar (T4 gate).
