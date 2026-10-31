---
name: newsletter-triage
description: "Trigger: unsubscribe newsletter, newsletter volume, List-Unsubscribe, too much promo mail, inbox triage. Newsletter triage lane: himalaya CLI groups by sender and samples the unsubscribe mechanism, the human unsubscribes 1:1 in Betterbird. Draft-never-click-auto boundary, zero deletes without confirmation."
license: Apache-2.0
allowed-tools: "himalaya read-only verbs (envelope list/search, message read) · jq pipes · Betterbird UI (human)"
metadata:
  author: athanor-homelab
  version: "1.0"
---

# Newsletter Triage — CLI groups, human unsubscribes

You build the triage table. The human clicks. Nothing in this lane unsubscribes,
deletes, or moves mail by itself — there is no `unsubscribe` verb in himalaya,
and that is a feature, not a gap.
Builds on `.agents/skills/email-triage/SKILL.md` (hygiene + JSON shape).

## Step 1 — Snapshot and group (CLI, read-only)

```bash
himalaya envelope list -m inbox --json > /tmp/inbox.json   # one ~1.7s call, pipe locally
jq -r '.envelopes[] | [.from[0].email, .subject] | @tsv' /tmp/inbox.json \
  | sort | uniq -c | sort -rn                              # volume by sender
himalaya envelope search from <sender> -m inbox --json \
  | jq '{count: (.envelopes|length)}'                       # per-sender volume
```

Work from `/tmp/inbox.json`, not from repeated CLI calls. Numbers only leave
this lane — sender addresses stay in the session, never in git.

## Step 2 — Sample the mechanism (1–2 messages per sender)

```bash
himalaya message read <id> -m inbox
```

Read the `List-Unsubscribe` / `List-Unsubscribe-Post` headers and classify:

| Mechanism | Meaning | Recommended action |
|---|---|---|
| `https://...` 1-click + `List-Unsubscribe-Post: List-Unsubscribe=One-Click` | RFC 8058 one-click | Betterbird 1-click, human |
| `https://...` link only | landing page with confirm | human clicks, confirms |
| `mailto:...` | email-based | human sends from Betterbird, or keep filtering |
| none | no mechanism | Betterbird filter, or keep; never bulk-delete |

Never assume the mechanism from the sender name. Verified 2026-10-31: himalaya
exposes no unsubscribe verb, and the DSL has no verified `List-Unsubscribe`
header search — `message read` is the identification path.

## Step 3 — The table, then STOP

Produce exactly this table and stop. No action follows without per-item human OK:

| Sender | Count | Mechanism | Recommended |
|---|---|---|---|
| <sender> | N | 1-click / link / mailto / none | unsub-1:1 / filter / keep |

## Boundaries (hard)

- **Draft-never-click-auto:** the agent never clicks, sends, deletes, or moves.
  Bulk moves/deletes need per-item confirmation even after the table is approved.
- **Recruiter spam is not newsletters:** it gets reviewed, not auto-filtered —
  a real offer hides in the noise exactly once.
- **Betterbird owns the 1:1:** 1-click unsubscribe, mailto unsub, filters for
  cleaned senders. CLI owns the census.

## Pointers

- `.agents/skills/email-triage/SKILL.md` — session hygiene, JSON shape, secrets.
- `docs/guides/professional-human-manual.md` — newsletter lane (human side).
