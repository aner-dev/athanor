# Feature: Mise task hygiene fixes

**Route:** direct inline (sequential; user authorized all deletes/fixes via "Sí, ejecutá todo").
**Authorized by:** user 2026-10-03 (question "Fix de tasks" → "Sí, ejecutá todo": delete echo, resolve rage/age, diagnose FLUX_KEY, drop buildctl:login declaration if script absent — verified absent via repo-wide grep).
**TDD:** disabled (task scripts, no runner). Checks: `mise tasks` (no WARN, no echo), dry-run JSON unchanged, `git status`.
**Delivery strategy:** `single-pr` — 3 tiny work-unit commits. No lock changes expected (no selector touched).
**Scope constraint:** sequential inline. AGENTS.md + opencode.json untouched (later rationale). bao:seed-all duplicate + podman shadowing noted, not fixed (informational/by-design).

## Checklist

- [x] H1 — Delete `mise/tasks/echo` (792a9b4; `mise tasks` clean, no WARN).
- [x] H2 — rotate-unseal: `age-keygen -y` + placeholder guard, syntax-ok (27b501f).
- [x] H3 — Removed `[tasks."buildctl:login"]` block (d90f646; lock untouched, dry-run 0).

## Acceptance criteria

- `mise tasks` lists no `echo`, no WARN about missing files.
- `mise lock --bump --dry-run --json` output identical to before (no selector changes).
- 3 separate commits, only intended files staged.
