# Feature: Traefik → Cilium reference migration (docs + 1 comment)

**Route:** direct inline (sequential; delegation unavailable).
**Authorized by:** user 2026-10-03 ("dale" to: fix live comment + living-docs rewrite, TILs intact, draft ADR-055 for history completion).
**Rules (binding):** TILs dated 2026-06-24 stay untouched (historical record); accepted ADRs never rewritten (ADR-053/054) — migration recorded in new ADR-055 (Proposed) superseding ADR-011 only (013/022 supersession UNVERIFIED — flagged, not claimed).
**TDD:** disabled (docs + 1 comment). Checks: `grep -ri traefik` residual only in TILs + superseded ADRs (expected), links intact, `git status`.
**Delivery strategy:** `single-pr` — commits per area (manifest comment, guides, conventions+READMEs+snippet, ADR-055 draft).
**Scope constraint:** sequential inline. No GatewayClass/behavior changes (none found — live manifests already Cilium). AGENTS.md/opencode.json untouched.

## Reverted 2026-10-03

R3 (ADR-055 + INDEX + 011 flip, was e869879) REVERTED at user request — user is reconfiguring ADR/ in another worktree. Method: soft-reset HEAD (was exactly that commit, adr-only), discarded adr worktree changes, deleted 055 file. docs/adr/ verified clean; AGENTS.md/opencode.json mods preserved. Redo R3 from this tracker + Engram when the other worktree lands.

- [x] R1 — headscale comment (126deb4).
- [x] R2 — Living docs (b00b017 guides incl. gateways rename; ecaf094 conventions+READMEs+snippet). TILs untouched. Guesses flagged in report.
- [x] R3 — ADR-055 Proposed (e869879) + INDEX row + 011 status flip. 013/022 NOT superseded (unverified). Owner TODOs inside.
