---
name: adr-author
description: "Trigger: create ADR, new ADR, architecture decision record, supersede ADR, ADR status. Author or update homelab ADRs under lifecycle governance."
license: Apache-2.0
metadata:
  author: "aner"
  version: "1.0"
---

# ADR Author

## Activation Contract

Apply when creating a new ADR or flipping the status of an existing one. Output is a repo file plus an atomic INDEX update, never prose alone.

## Hard Rules

- **053 is lifecycle authority.** Valid statuses only: Proposed, Accepted, Deprecated, Superseded by ADR-NNN. New drafts start Proposed.
- **055 locks metadata.** Mandatory Title + Status + Date + Context + Decision + Consequences; recommended Deciders + Technical Domain; conditional Supersedes + Related ADRs + Last Reviewed only when applicable.
- **No YAML frontmatter in ADR files.** Thematic grouping lives in Technical Domain + INDEX.md.
- **Never rewrite Accepted content.** New decision = new NNN file (highest + 1, never reuse); old file gets only its status line flipped.
- **Bidirectional links or defect.** New file carries Supersedes, old file carries Superseded by. One direction alone fails `scripts/check-adr.sh`.
- **INDEX is a verified cache.** File is SSOT. Update file row + chain section together, never separately.

## Decision Gates

| Situation | Action |
|---|---|
| New decision, no predecessor | New NNN, Proposed, Related ADRs only |
| Reversal or refinement of a live ADR | New NNN with Supersedes + flip old status |
| Dead context, no successor | Flip to Deprecated + Deprecation Note |
| Audit findings or debt tables | Dated report file, never inside a standard |

## Execution Steps

1. Read ADR-053, ADR-055, INDEX.md maintenance section, and the highest NNN filename.
2. Write `docs/adr/NNN-slug.md` with the mandatory sections and file-first evidence.
3. Update INDEX.md domain row and chain section in the same change.
4. Run `scripts/check-adr.sh` and fix every failure before declaring done.

## Output Contract

Return files created or modified plus the check-adr.sh result. State the new ADR number, its status, and whether INDEX was updated atomically.

## References

- `docs/adr/053-adr-lifecycle-standard.md` — lifecycle authority.
- `docs/adr/055-adr-governance-standard.md` — governance lock.
- `docs/adr/INDEX.md` — cache discipline and maintenance rule.
