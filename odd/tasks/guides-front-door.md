# Feature: Guides front-door + networking filename consolidation

**Route:** direct inline (sequential; delegation unavailable).
**Authorized by:** user 2026-10-03 ("si hacelo" — guides README with evaluator/operator tracks + network overlap merge).
**Verification first (this tracker doubles as the answer):** grepped odd/tasks for unchecked boxes — the ONLY unchecked items are in `adr-054-audit-standard.md`, a STALE tracker from 2026-09-30 (its work was completed through other commits; boxes never ticked). Nothing approved this session was skipped EXCEPT the TIL plan: approved conversationally ("dale"), never written to a tracker, never executed — still queued, still valid.
**TDD:** disabled (docs). Checks: links resolve (`grep`), `mise tasks` unaffected, `git status`.
**Delivery strategy:** `single-pr` — 2 work-unit commits (README, network consolidation).
**Scope constraint:** sequential inline. 5 empty architecture stubs + secret-management cluster left untouched (flagged as follow-up, not authorized). AGENTS.md/opencode.json untouched.

## Checklist

- [x] G1 — `docs/guides/README.md` (0b10854): two doors, all 12 links verified resolving.
- [x] G2 — Network overlap (0b10854, same commit): `homelab-networking.md` was EMPTY so no merge needed; deleted it + renamed ipam file into the name. Single commit is CORRECT (README links the renamed file — splitting would break the per-commit consistency rule).
