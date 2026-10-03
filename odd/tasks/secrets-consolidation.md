# Feature: Secret-management consolidation + stubs removal

**Route:** direct inline (sequential; no multiagents — sequential low-risk docs work, delegation unavailable).
**Authorized by:** user 2026-10-03 (merge secrets guiding docs; delete the 5 empty stubs, confirmed LLM leftover with no content).
**Rationale (brief, sufficient):** one story in 4 fragments → single consolidated guide for the 3 current-state pieces (how it works / how identity is proven / how it is governed); the Backlog roadmap stays in future-improvements/ (current vs future must not mix) with a cross-link. No extensive rationale needed: pure transplant, no rewriting, author knows the topic cold and reviews the diff.
**TDD:** disabled (docs). Checks: links resolve, `git status`, word-count sanity.
**Delivery strategy:** `single-pr` — 2 work-unit commits (stubs deletion, consolidation).
**Scope constraint:** sequential inline. AGENTS.md/opencode.json untouched.

## Checklist

- [x] S1 — 5 empty stubs deleted (ad34aba).
- [x] S2 — Consolidation (dc92e47): 49 lines transplanted verbatim (headings demoted), 1 glue sentence, roadmap cross-link. No rewriting.
