# Feature: Docs curation — relocate content/, dissolve logs/

**Route:** direct inline (sequential; delegation unavailable — free-tier restriction, disclosed previously).
**Authorized by:** user 2026-10-03 ("Debería hacer un 'mv' al ~" + "debemos hacer un 'filtering audit' en logs/ y mover... y finalmente eliminar logs/?"). TIL plan approved ("dale") — queued after this.
**TDD:** disabled (docs moves). Checks: `git status`, file existence at destinations, `ls docs/` (no content/, no logs/), no dangling references (grep).
**Delivery strategy:** `single-pr` — 2 work-unit commits (A relocation, B triage). B moves are pure renames, no content edits.
**Scope constraint:** sequential inline. AGENTS.md + opencode.json untouched. docs/media stays (internal diagram asset). DEVLOG.md untouched (not in scope).

## A — Relocate content/ to home

`mv docs/content ~/homelab-content/` (named dir avoids ~ clutter; decide final home later). Stage deletions, commit: `chore(docs): relocate content drafts out of infra repo`. Why: public-draft material (blog/video/thumbnails) must not live beside SOPS-adjacent infra docs — leak footgun + git bloat + audience mismatch (repo is declarative-infra-only per AGENTS.md).

## Done 2026-10-03

- A: `3fb10cc` — content/ → ~/homelab-content/, no dangling refs.
- B: `e8cdbd0` — 11 til (dated via git birth), 12 guides (+1 future-improvements), 4 deleted (3 empty + 1 one-line link). decision-log → guides/vault-bridge-configmap-decision.md, NOT ADR-055: ADR creation is a governed process (ADR-053 lifecycle, 5 sections, Proposed status), not a file move. ADR-055 candidacy noted for later.

Read all 28 notes under docs/logs/ (+ observability/ subdir), classify each:
- decision + reasoning → docs/adr/ (new ADR number or link; decision-log.md is first candidate)
- issue/surprise + lesson → docs/til/ (dated name via git birth date) or troubleshooting/ (only if kept — pending TIL merge decision... note: TIL plan merges troubleshooting INTO til/, so issues go to til/)
- durable reference → docs/guides/
- superseded by git history / empty → delete (explicit per-file, listed below before executing)
Then `git mv` each, `rmdir logs/`, one commit: `chore(docs): dissolve logs into adr, til, guides`.

## Acceptance criteria

- `ls docs/` shows neither content/ nor logs/.
- Every triaged file exists at its new home; `git status` shows renames only (+ deletions explicitly listed).
- No references to docs/content or docs/logs remain (grep).
