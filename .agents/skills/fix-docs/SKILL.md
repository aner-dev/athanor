---
name: fix-docs
description: "Trigger: documenta, documentá, documentation, docs. Route post-fix raw material to the right docs (TIL, research, postmortem) plus Engram."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Use when a fix or diagnosis just landed and its raw material (commands, outputs,
hypothesis verdicts, what was NOT done) must become durable docs. Say `documentá`
and name the issue; this skill audits the raw data and writes only what each
surface requires. It never diagnoses (that is the incident skill's job) and never
writes generic documentation.

## Hard Rules

- Audit before writing: list every measured fact with its command + output, one
  verdict per hypothesis, and the discarded paths. Undocumented measurements rot;
  unmeasured claims never enter a doc.
- One idea per surface, linked not copied: TIL holds the reusable rule, the
  postmortem the incident timeline, research the mechanism depth. Cross-link, never
  duplicate paragraphs.
- `docs/research/INDEX.md` gets one row per new research doc, newest-first inside
  its chain section; incident chains stay together in timeline order.
- Every run ends with an Engram save (incident record, plus the reusable rule when
  one exists). No save, no close.
- A postmortem must contain timeline, root causes, actions, an **observability
  gap** and **declared unknowns**. Do not convert an unproven trigger into a root
  cause, and do not mount source PVCs for comparison unless the operator grants
  that exact scoped step.
- When a chain of PRs closed the incident, write a separate fixes catalogue
  (`docs/research/<date>-platform-and-gitops-fixes.md`) mapping issue → fix →
  PR/merge commit → proof, plus protected objects and explicit non-changes.
- Operator prose in Spanish; identifiers verbatim.

## Decision Gates

| Raw data contains | Write |
|---|---|
| One reusable rule (a future session would grep for it) | `docs/til/YYYY-MM-DD-<slug>.md`, one idea, rule first, evidence linked |
| Mechanism needing depth, precedents, or open threads | `docs/research/<slug>.md` + INDEX row + Engram topic note |
| Outage/incident with hypotheses, timeline, and a verdict | `docs/research/postmortem-YYYY-MM-DD-<slug>.md` + INDEX row |
| All three (incident taught a rule AND needed depth) | All of the above, each holding only its own layer |
| Multi-PR incident closeout | Fixes catalogue in `docs/research/` with PR/evidence map and preserved-object list |
| Nothing reusable (one-off, no lesson) | Engram incident note only, and say so |

## Execution Steps

1. Collect the raw: commands + outputs, verdict per hypothesis, negatives, SHAs/PRs.
2. Classify with the gates above; state what you will NOT write and why.
3. Write smallest first: TIL, then postmortem, then research. Keep each file to its layer.
4. INDEX row (research docs only): newest-first in its chain, verdict on one line,
   Engram topic where one exists.
5. `mem_save`: incident (`type: bugfix|discovery`, `topic_key: <slug>-<date>`) and,
   when a rule exists, the rule itself (`type: pattern|discovery`).

## Output Contract

Return: files created, INDEX rows added, Engram topics saved, and which surfaces
were deliberately skipped with the reason.

## References

- `docs/research/INDEX.md` — one-row-per-doc, chain order, Engram mirror notes.
- `docs/research/postmortem-2026-11-17-komga-pod-stall.md` — worked example (all three layers from one incident).
- `docs/guides/testing-and-validation.md` — what counts as evidence before documenting.
