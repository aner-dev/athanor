# Feature: ADR-054 Audit Standard + ADR-053 Amendment

**Route:** delegated direct (writer trigger: 3 non-trivial doc files; brief is self-contained).
**Authorized by:** user, via `/tmp/opencode/adr-054-brief.md` ("ejecutalo … aplica ese cambio").
**Source of truth for requirements:** the brief at `/tmp/opencode/adr-054-brief.md`.
**TDD:** disabled (docs-only change; no test runner applies).
**Delivery strategy:** `single-pr` — forecast ~250–400 authored changed lines (docs only). No commits by agent: repo AGENTS.md forbids `git commit`/`git apply`; human owns commit + delivery.
**Scope constraint:** all writes sequential through ONE writer. No parallel writers.

## Objective

Create ADR-054 (complementary, NOT superseding ADR-053), apply limited in-place fixes to ADR-053, rename 053 to lowercase slug, and update `docs/adr/README.md` to point at 053+054 as SSOT.

## Checklist

- [ ] T1 — Preflight: verify brief evidence (file counts, empty files, dup numbers, 053 defects, README state). ✅ verified 2026-09-30: 54 numbered ADRs + README; 053 is staged-new; README still raw Nygard.
- [ ] T2 — Writer: create `docs/adr/054-adr-audit-and-enforcement-standard.md` (sections + Rules 1–5 + `### Tech Debt` in Consequences).
- [ ] T3 — Writer: rename `053-ADR-lifecycle-standard.md` → `053-adr-lifecycle-standard.md` + in-place fixes (§7 fence, filename casing, broken `[](...)` links, Related ADRs reconciliation — single section, no substantive changes).
- [ ] T4 — Writer: update `docs/adr/README.md` (point to 053+054 as SSOT; state raw Nygard template not used).
- [ ] T5 — Verification: Rule 5 checklist output matches brief baseline EXACTLY; `grep -rn "053-ADR-lifecycle" .` → zero; §7 renders as two closed fences. Any mismatch → report + STOP, no fixes.

## Acceptance criteria

All brief "Verification" checks pass verbatim. Baseline: dup `013`; empty `002`,`013-ip-pools`; title anomalies 27; missing status 5 (`002`,`004`,`010`,`013-ip-pools`,`016`); legacy separator 28; supersession claims `047`,`053`,`054`.

## Progress

- 2026-09-30: T1 done (preflight evidence confirmed). T2–T5 delegated to single writer.

## Route declaration

T1: inline (3 bounded reads/state checks). T2–T4: delegated (writer trigger — 2+ non-trivial files). T5: parent spot-check + writer-reported command output.
