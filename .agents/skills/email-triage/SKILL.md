---
name: email-triage
description: "Trigger: inbox triage, newsletter volume, recruiter mail, himalaya CLI, envelope search, List-Unsubscribe, draft reply. Agentic email ops on the homelab stack: himalaya CLI read-only triage over JSON pipes, pass-backed secrets, Betterbird for 1:1 actions, draft-never-send boundary."
license: Apache-2.0
allowed-tools: "himalaya read-only verbs (account check, mailbox/envelope/message read, envelope search) · jq pipes · Betterbird UI (human) · pass show + byte-count verify"
metadata:
  author: athanor-homelab
  version: "1.0"
---

# Email Triage — himalaya CLI + Betterbird

You triage mail with the CLI and hand every mutation to the human in Betterbird.
Adapted from the upstream OpenClaw `himalaya` SKILL to the homelab convention:
`pass` + gpg-agent secrets, role-only git, draft-never-send boundary.
Doctrine homes: `docs/guides/pimalaya-ops.md` (router), `docs/guides/email-strategy.md`
(WHAT), `docs/research/pimalaya-delta-analysis.md` (T1 verdicts).

## Step-0 hygiene (every session, cheapest first)

```bash
himalaya --version                                   # expect v2.x
timeout 25 himalaya account check                    # imap OK + smtp OK, or STOP
```

- Config: `~/.config/himalaya/config.toml` (v2 schema, hand-written TOML —
  the wizard hardcodes a keyring lookup that never matches, upstream himalaya#745).
- Secrets live in `pass`, referenced as `password.command` (array form, no shell).
  Verify by byte count / exit code (`pass show <path> | wc -c`). Never print values,
  never commit them. KeePassXC Secret Service is human-interactive only.
- Roles in git, values in Obsidian. No address, account name, or alias map in repo output.

## Read-only triage (the only verbs you run unasked)

```bash
himalaya mailbox list
himalaya envelope list -m inbox --json | jq '.envelopes | length'
himalaya envelope list -m inbox --json \
  | jq -r '.envelopes[] | [.from[0].email, .subject] | @tsv' \
  | sort | uniq -c | sort -rn | head -20          # volume by sender
himalaya envelope search from <sender> -m inbox --json   # per-sender volume (T2 lane)
himalaya message read <id> -m inbox               # headers (List-Unsubscribe) + body sample
```

- Real JSON shape: root key `envelopes` (array of `{id, message-id, flags,
  subject, from[{name,email}], to, date, size, has-attachment}`). Verified 2026-10-31.
- Each invocation costs ~1.7s (stateless TCP+TLS+SASL vs EU IMAP): batch, pipe JSON once.
- `message read` on 1–2 samples per sender is how a mechanism is identified
  (1-click URL vs mailto vs none) — never assume the mechanism from the sender name.

## Boundaries (hard)

- **Draft-never-send:** `message compose --send`, `reply`, `forward` run ONLY with
  the human's explicit per-item OK. Default output is a ready-to-paste draft.
- **No bulk deletes/moves:** `message move/copy/delete`, `flag add` need per-item
  confirmation. Propose the table, STOP, wait.
- **No unsubscribe automation:** identifying `List-Unsubscribe` is CLI work;
  clicking it is Betterbird 1:1 human work (T2 lane owns the table format).
- **Proton:** Bridge-gated and PARKED (negative ROI) — professional anchor stays
  on web; daily CLI is Disroot direct. Tuta has no IMAP path by design.

## Pointers

- `docs/guides/pimalaya-ops.md` — intent→tool router (what runs where).
- `docs/guides/professional-human-manual.md` — newsletter lane + LinkedIn flow (human side).
- `docs/research/mutt-wizard-analysis.md` — why neomutt/isync add nothing here.
