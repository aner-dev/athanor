# Pimalaya Ops — functional router (intent → tool)

**Status:** doctrine. **Companion:** `pimalaya-stack.md` (why + doctrine), ODD
`odd/tasks/feat-pimalaya-pim.md` (adoption track). This file answers only:
*given what I want to do, which tool, with what command shape?*
**Privacy rule:** this file holds NO addresses, NO account names, NO secrets.
The account inventory lives in the private Obsidian vault, never in git.

## The rule (memorize this, nothing else)

- **Daily ops = himalaya CLI** (questions, scripts, batch) **+ the chosen TUI**
  (reading, composing). Herald or Himalaya TUI per T1 — interchangeable here.
- **neverest = scheduled infrastructure.** You type `sync`/`check`/`drain` only to
  debug; its normal state is a timer you forget. Never for reading, searching,
  or sending — it has no such verbs.

## Intent router

| I want to… | Tool | Shape |
|---|---|---|
| List folders / see what's there | himalaya | `mailbox list` |
| Read a message / thread | himalaya or TUI | `envelope list -m inbox`, `message read <id>` / TUI navigate |
| Search mail | himalaya | `envelope search <dsl>` (its query grammar; `--json` for pipes) |
| Flag / move / copy | himalaya | `flag add`, `message copy/move` |
| Download attachment | himalaya | `attachment download <id>` |
| Compose / reply / forward | TUI (daily) or himalaya (scripted) | TUI compose / `message compose --to … --send` |
| Check sync health | neverest | `check -a <acct>`, `conflict list -a <acct>` |
| Force a sync / apply queue | neverest | `sync -a <acct>`, `drain -a <acct>` |
| Restore deleted mail | neverest store | pimdir retained items (backup posture: nothing truly deletes) |
| Work offline | neverest replica + Maildir-capable frontend | sync first, then read local |
| Watch for new mail | mirador (PARKED) or IMAP IDLE in TUI | no polling loops by hand |

## Account wiring checklist (per account, once)

1. Standard IMAP (Disroot & co.): wizard or hand TOML → `account check` → green.
2. Proton: Bridge running FIRST (local IMAP/SMTP endpoint), then same as (1)
   against `127.0.0.1` ports. Bridge password via `pass`, never the web password.
3. Tuta: NOT supported (no IMAP protocol) — do not attempt; mail stays in Tuta
   clients. Only its SimpleLogin aliases matter (see below).
4. Neverest: separate TOML, same credentials pattern, `init` once, INBOX-filtered
   trial first, widen only deliberately.

## Aliases (SimpleLogin) — not accounts

Aliases forward INBOUND to a real mailbox: configure the mailbox, never the alias
as an account. OUTBOUND identity is per-alias only for aliases you send from
(`--from` / compose identity); pure-receiving aliases need zero config. Keep the
alias→mailbox map in the private inventory, not here.

## Secrets recap (binding)

- Automation store: `pass` (+ gpg-agent, unlock once per session).
- Reference as `password.command` (array form preferred, no shell).
- KeePassXC Secret Service: interactive-human use only, never CLI automation
  (per-process confirmations).
- Verify by byte count / exit code. Never print values, never commit them.
