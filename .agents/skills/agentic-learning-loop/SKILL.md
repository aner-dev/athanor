---
name: agentic-learning-loop
description: >
  Run the project's meta-learning loop: session close-out distillation, lesson
  recall before big tasks, and doctrine promotion. Use when a session ends with
  substantive work, when the user asks to retrospective, distill learnings, review
  the loop itself, or how to use the meta-learning approach.
license: MIT
---

# Agentic Learning Loop — operator manual

You run the loop defined in `docs/meta/agentic-learning.md` (the doctrine — read it
first when starting a big task; it is one page). This skill is the *procedure*;
the doctrine is the *rules*; Engram topic `meta/agentic-learning` (scope `personal`)
is the *journal*. Never mix the three.

## Responsibility split (the human must not carry this)

- **You initiate, the human approves.** At session end with substantive work, OFFER the
  30-second distill in one line — never silently skip it, never force it, never block
  delivery or closing on it. Silence or "no" ends the matter.
- **You load doctrine silently** at the start of big tasks (one page, cheap) and say so
  in one line. The human never has to remember the integration exists.
- **You never ask the human to memorize** prompts, topics, or file paths. Quote the exact
  prompt you need answered instead of pointing at this file.

## Procedures

### Close (end of session, substantive work done)

0. `mem_search` existing topics FIRST; save only the delta. Blind saves duplicate
   (proven 2026-10-12: 9 saves, 2+ collided into revisions). Upsert, don't duplicate.
1. Distill 1–3 meta-learnings: prompting, delegation, or context calls — NOT domain
   facts (those go to project scope, not here). Numbered, standalone factual sentences,
   ≥20 chars each. Skip when there is genuinely nothing reusable.
2. Save to Engram topic `meta/agentic-learning`, scope `personal`.
3. Report the saved titles in one line. Done.

### Open (starting a big task)

1. Read `docs/meta/agentic-learning.md` doctrine.
2. `mem_search` topic `meta/agentic-learning` for lessons relevant to the task.
3. Apply before planning. Mention in one line what you loaded.

### Distill (user asks to distill, or journal clearly overgrown)

1. Review the journal topic. Promote to doctrine (`docs/meta/agentic-learning.md`)
   only lessons with 3+ corroborations or one expensive lesson.
2. Journal stays raw — never rewrite history, only append.
3. Full authoring-bar split trigger lives in the doctrine; honor it.

## Anti-patterns

- Journaling domain facts here (wrong scope — use project topics).
- Duplicating doctrine into the journal or vice versa.
- Prompt-loops: asking the human three follow-ups about the ritual. One offer, then stop.
- Recommending a new tool/runtime (Hermes or otherwise) from inside the loop —
  that decision lives in the doctrine's transplant section, already settled.
