---
name: developer-cognitive-audit
description: "Trigger: cognitive audit, self review checklist, feynman check, do I understand this change. Human understanding checklist after a feature or change, opt-in only."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

# Developer Cognitive Audit

## Activation Contract

Load only on explicit human opt-in. The parent asks once per
feature or change: "Load developer-cognitive-audit, or skip as a
small fix?" Skip is valid, never a defect. Mechanical fixes skip by
default; features, `src/` changes, and contract/consumer touches
load on opt-in.

## Hard Rules

- The human answers, not the agent. Agent summaries are never evidence.
- Every answer anchors to `file:line` from the author's own diff.
- One unresolved question blocks the audit; a skipped audit blocks nothing.
- Never auto-load, never gate delivery, never duplicate `judgment-day`
  or the 4R lenses (they audit code; this audits understanding).

## Decision Gates

| # | Question | Fail means |
|---|---|---|
| 1 | Why does it work? Cause, not narrative. | Reread until the mechanism is statable. |
| 2 | Weird input: empty, huge, malformed. What breaks on contract violation? | Add the missing guard or test. |
| 3 | Who else consumes this? Selectors, scrapes, policies, secret refs, siblings. | Map every consumer first. |
| 4 | Test or vibe? Verifiable prediction, or just a feeling it "works great"? | Write the test; feeling is not evidence. |
| 5 | Feynman rebuild: redo it without AI, or with a context-free AI? | If chat history is required, it is not yours yet. |
| 6 | If it breaks tomorrow, where first? One place plus its signal. | Name the file and its log/metric/event. |
| 7 | Interview-ready with no agent summary? Account to a hirer unaided. | Rehearse until Q1 answers it. |

## Execution Steps

1. Confirm opt-in and state what is out of scope.
2. Walk Q1-Q7 in order; record pass/fail each with `file:line`.
3. On any fail, fix understanding first, then re-ask.
4. Close with the Output Contract; unresolved items stay named.

## Output Contract

Return: Q1-Q7 verdicts with `file:line`, the Q6 first-look location
and signal, the Q5 rebuild claim, and what was skipped.

## References

- `docs/conventions/external-secrets-contract.md` (ADR-088) — consumer map for secret refs (Q3).
- `AGENTS.md` secrets boundary — name secret payloads, never print them (Q2/Q3).
- Feynman: understanding is proven by reconstruction (Q5).
