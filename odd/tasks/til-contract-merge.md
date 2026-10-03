# Feature: TIL contract + troubleshooting merge + date backfill

**Route:** direct inline (sequential; user approved "dale, hacelo").
**Authorized by:** user 2026-10-03 (TIL plan: contract README + merge troubleshooting/ + git-birth-date backfill + index + delete empty vendoring.md).
**TDD:** disabled (docs). Checks: `ls` dirs, link/grep refs, `git status`.
**Delivery strategy:** `single-pr` — 3 work-unit commits (merge, backfill+delete, README with final index).
**Scope constraint:** sequential inline. NO content edits — renames/moves only (slugs preserved, date prefix prepended from git birth date). Undated keep original slug (no semantic renaming without reading). AGENTS.md/opencode.json untouched.

## Checklist

- [x] T1 — Merge (fe2b985): troubleshooting/ dissolved into til/.
- [x] T2 — Backfill (ecce227): 11 renames + vendoring.md deleted. 0 content lines changed.
- [x] T3 — README contract + index (f79c6a4): 35 files indexed.

## Acceptance criteria

- `ls docs/` has no troubleshooting/; `ls docs/til` all dated except README.md.
- No refs to old paths (grep). `git status` shows renames only + 1 new + 1 delete.
