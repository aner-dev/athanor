# ODD: feat/pimalaya-pim — PIM stack adoption (mail/contacts/calendar)

**Objective:** adopt pimalaya Rust PIM CLIs (+ Herald evaluation) for long-term
personal information management against LAN/air-gapped Stalwart future.
**Branch:** `fix/ci` (epic file; dedicated worktree branches before T2).
**Delivery:** phased — eval → backup → agent-ops → compat-check, one work unit each.
**TDD:** disabled (no code; verification = live trials, restore tests, skill dry-runs).
**Delegation mandate:** coordinator (parent) synthesizes; scouts explore unknown regions
before writes. Runtime fallback: this environment exposes no subagent mechanism, so
bounded units run inline in dependency order; record the fallback per task instead of
skipping delegation silently. Zero edits before evidence on unknown regions.

## Specs

- **S1 (scope):** himalaya CLI (agent plumbing), Neverest (backups), Himalaya TUI and
  Herald (daily-driver candidates), Cardamum/Calendula + tcard/tcal (conditional),
  Mirador (parked). Versions pinned at trial time in this log.
- **S2 (air-gap):** everything must work against LAN Stalwart with zero cloud egress at
  runtime. Gmail-OAuth paths forbidden. Initial downloads are the only egress allowed.
- **S3 (backup):** mail backup lands in `athanor-backups` bucket (ADR-047), scheduled,
  restore-tested at least once. Backup runtime home (cluster CronJob vs node timer) is
  a T2 design decision, not assumed.
- **S4 (agent operability):** every adopted CLI gets a skill or a documented invocation;
  credentials via KeePassXC/secret-tool pattern, NEVER in repo. Tuta stays out (no IMAP).
- **S5 (no new systems):** no Hermes runtime, no second memory store (Engram stays),
  no new harness. Method transplants only (already in `docs/meta/agentic-learning.md`).
- **OUT:** Stalwart deployment itself, gateway 403 fix, publish-crds rewrite, Herald
  production deployment (eval only).

## Tasks

- [ ] **T0 — Eval trials (user-executed, manual).** PARTIAL 2026-10-12: T0.3 DONE (himalaya
  CLI vs Disroot: account check OK, mailbox/envelope list OK, ~1.7s steady-state);
  Herald `--demo` seen; Neverest dry-run done (~512 lines inventory, no mutations);
  T0.2 (Himalaya TUI feel) BLOCKED on Disroot rate-limit (BYE Connection queue full
  after failed-AUTH saga — retry with cooldown); Neverest real sync pending.
  Route: inline/user. Status: pending.
  - T0.1 Herald `--demo` (zero creds) → TUI feel verdict.
  - T0.2 Himalaya TUI vs Disroot read-only (folders/list) → feel verdict.
  - T0.3 himalaya CLI: configure Disroot, read-only ops (list/envelope) → plumbing verdict.
  - T0.4 Neverest: local dry-run backup of one folder → feasibility verdict.
  - Confirm install commands from upstream READMEs at execution (prebuilt vs cargo).
- [x] **T1 — Daily-driver decision.** DECIDED 2026-10-12: **Himalaya** (CLI+TUI).
  Rationale: feel aprobado en trial, diseño de secretos superior (`password.command`
  vs literal en YAML — issue herald#77 abierto por esto), un solo stack/libs/TOML.
  Herald parked as fallback (demo visto; revivir solo si Himalaya TUI decepciona).
  Route: inline (decided from T0 evidence).
- [ ] **T2 — Neverest scheduled backup + restore test.** Route: inline (fallback noted
  above). Needs T0.4. Design decision first: CronJob vs node timer. Checks: scheduled
  run green + one real restore to scratch + docs line in backup runbook.
- [ ] **T3 — Agent ops: triage skill adapt.** Route: inline. Needs T0.3 (+T1 context).
  Adapt `email-inbox-triage` + himalaya connector to native tool names; dry-run on live
  inbox read-only; draft-never-send boundary. Checks: skill dry-run trace, no sends.
- [ ] **T4 — Cardamum/Calendula conditional.** Route: inline. ONLY if T0/T1 validates a
  real vault need (contacts/calendar in Obsidian). Else dropped with reason. If taken:
  author both skills (first consumer of transplanted authoring bar) + vault bridge proof.
- [ ] **T5 — Stalwart-compat checklist.** Route: inline. Protocol matrix (IMAP/SMTP/JMAP/
  CalDAV/CardDAV) of adopted tools vs Stalwart plan. No deployment. Needs T1–T3 done.
- [ ] **T6 — Mirador→ntfy.** PARKED unless an inbox pain defines the alert case. Not
  scheduled; reopen with evidence or drop at epic close.

## Log

- **L1 (verbatim):** "entonces, estos son bastantes tools, y nose donde quedo lo de hermes-agent. Asi que hace un summary. A: estas seguro que esta 'pimalaya stack' integration es worth-it para el long-term usage del homelab y me va a proveer mucha utilidad y beneficio en mi personal informaiton managemnt? B: deberia ser parte de un ODD separado en si? 'feat/pimalaya' o algo asi?"
- Hermes-agent: method only, no runtime — settled, see `docs/meta/agentic-learning.md`
  transplant section. Not revisited inside this epic.
- Analysis confidence (from prior session): Neverest high, himalaya+triage medium-high,
  Herald medium (demo decides), Cardamum/Calendula medium-low (need unvalidated),
  Mirador speculative. Long-term payoff conditional on Stalwart + real inbox pain.
- Next step: T0 trials (user). Then T1 decision unblocks T2/T3.
