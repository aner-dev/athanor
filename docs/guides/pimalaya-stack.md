# Pimalaya Stack — DRAFT (pending T1 daily-driver decision)

**Status:** DRAFT 2026-10-12. Do not treat as doctrine yet: the TUI winner
(Herald vs Himalaya TUI) is undecided, and versions below are trial pins, not standards.
**Tracks:** ODD epic `odd/tasks/feat-pimalaya-pim.md` (T0 trials → T1 decision → T2+).
**Scope:** Rust PIM CLIs (mail/contacts/calendar) + Herald evaluation, against
Disroot/Proton now, LAN Stalwart later. Tuta excluded throughout (no IMAP protocol).

## Stack map (trial state)

| Tool | Role | Install (Artix) | Trial status |
|---|---|---|---|
| himalaya CLI | agent plumbing, scripted mail ops | `yay -S himalaya-git` (needs v2 schema) | ✅ Disroot working (T0.3) |
| himalaya-tui | daily-driver candidate | `cargo install --locked --git .../himalaya-tui.git` (no releases, v0.x) | ⏳ feel trial pending |
| herald | daily-driver candidate (+MCP/Memories/AI) | `go install .../cmd/herald@latest`, `--demo` first | ⏳ demo seen, verdict pending |
| neverest | sync + backup (mail/contacts/calendar) | `cargo install --locked --git .../neverest.git` (no releases, v0.x) | ⏳ dry-run pending |
| cardamum/calendula + tcard/tcal | contacts/calendar as TOML | not installed | conditional on vault need (T4) |
| mirador | mailbox watch → triggers | not installed | PARKED (no alert case defined) |
| sirup | pre-auth socket proxy (handshake amortization) | not installed | optimization, T3+ trigger only |

Key structural facts (verified): CLI and TUI share ONE TOML (`~/.config/himalaya/config.toml`,
v2 schema — v1 configs incompatible); secrets as `password.command` (string or argv
array, array preferred — no shell); wizard has no in-place edit; every invocation
opens a fresh TCP+TLS+SASL session (stateless by design).

## Latency doctrine (measured 2026-10-12, Disroot from AR)

- **Steady state ~1.7s per invocation** (0.01s CPU, rest network): DNS + TCP + TLS
  handshake + SASL LOGIN + IMAP command against EU servers. This is the floor for
  stateless CLI over intercontinental IMAP — normal, not a bug.
- **First call slower (~4s)**: cold caches (DNS, handshake). Warmup, not drift.
- **GPG/pass overhead: innocent** until proven otherwise — isolate with
  `time pass show <path> | wc -c` before blaming crypto.
- **The designed fix is sirup** (pre-authenticated Unix socket amortizes handshakes),
  but it is an optimization with a trigger (batch/agent-ops volume, T3+) — not trial
  scope. Do not install early.
- Hung first call + later fine usually = initial GPG-agent unlock (pinentry unseen),
  not network.

## Secrets doctrine (earned the hard way)

- **KeePassXC Secret Service is hostile to CLI automation**: per-process confirmation
  popups, and "remember" doesn't stick for short-lived clients. Every automated
  invocation = one click. Disqualified for scripted/agent use (interactive human use
  is fine and stays).
- **`pass` + gpg-agent is the automation secret store**: unlock once per session, then
  silent. `pass insert <path>` once (hidden input), verify by byte count
  (`pass show <path> | wc -c`), reference as `password.command = "pass show <path>"`.
- **Store/recipient hygiene**: `~/.password-store/.gpg-id` must name a key whose secret
  part exists locally — verify with `gpg --list-secret-keys` on mismatch
  (`No secret key` = encrypting to a ghost key, re-`pass init` + re-insert).
- **Wizard keyring trap (upstream)**: the wizard hardcodes
  `secret-tool lookup account <entry>` (`pimalaya-cli/src/wizard/keyring.rs`) — entries
  keyed by `Title` never match, error surfaces empty. Reported upstream as
  [himalaya#745 (comment)](https://github.com/pimalaya/himalaya/issues/745#issuecomment-6129300635).
  Prefer hand-written TOML over the wizard for secrets.
- **Secret hygiene (always)**: verify by count/exit-code, never print values; array
  command form over shell strings.

## Synthesis of analysis so far

- **Decided:** debian-adjacent pragmatism applies — standard protocols only (IMAP/SMTP;
  Gmail-OAuth paths forbidden by air-gap constraint S2); Neverest has no rival
  (app caches are not backups); triage-skill and himalaya-connector are complementary
  layers, not alternatives; no-clone-without-consumer (ubi9 rule) governs Cardamum/
  Calendula/Mirador.
- **Open:** TUI winner (Herald richer today vs Himalaya TUI simpler + one-stack);
  vault need for contacts/calendar; Mirador alert case; skill home for personal skills;
  backup runtime home (CronJob vs node timer, T2 design decision).
- **Not in scope:** Stalwart deployment, Hermes runtime (method-only, settled),
  publish-crds, gateway fix.

## When this stops being DRAFT

T1 decision recorded + versions pinned + at least Neverest dry-run green. Then: status
→ doctrine, split per-tool pages only when a tool earns sustained operational notes.
