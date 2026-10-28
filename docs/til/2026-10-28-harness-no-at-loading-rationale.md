# Harness Triggers on State, Not on @ — No-At-Loading Rationale

Date: 2026-10-28. Engram: `harness-no-at-loading` id 1218.

## Decision

`@skill` loads context; it never guarantees a transition. The harness triggers
phase 1→2 on plan state (`Status: Active` + valid `Lane:` + valid slug, enforced
by `scripts/check-odd-plan.sh` rule 7), not on the human remembering an
invocation. `@harness` remains as a manual override/alias, never as the wiring.

## Why

- Human memory fails in parallel sessions (3 worktrees, one forgotten `@` =
  rewriting the step-to-step the trigger was supposed to save).
- Precedent S6: the handoff obligation is guaranteed by a check that fails
  (`[x]` without a `## Log` handoff-envelope citation), not by repeating the
  paragraph in 95 plans. Same mechanism, new rule.
- Skills already self-activate on description match; the missing piece was the
  transition gate, now a mechanical rule with negative probes (missing/invalid
  `Lane:` fails).

## Rule for future `@` ideas

Ask one question: does this `@` load context (valid use) or guarantee a
transition (misuse — route to state + check instead)? Teach and correct all
future `@`-loading proposals against this criterion.
