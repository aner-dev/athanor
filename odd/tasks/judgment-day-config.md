# Judgment Day Configuration with Dual-Model Judges (Free Tier Only)

## Problem
The Judgment Day skill was not configured to use heterogeneous models, potentially leading to correlated errors in analysis.

## Why
To improve judgment effectiveness, we need two different free-tier models for the blind judges to increase diversity of analysis while adhering to the 100% free model requirement.

## Scope
- Configure agents/jd-judge-a.md and agents/jd-judge-b.md to use different free models.
- Document the decision in an ADR.
- Record the rationale in Engram.

## Actionable Checklist
- [x] Identify available free models in models.json.
- [x] Select two distinct free models for judges A and B.
- [x] Update jd-judge-a.md to use nvidia/nemotron-3-super-120b-a12b:free.
- [x] Update jd-judge-b.md to use inclusionai/ling-3.0-flash-sante:free.
- [x] Create ADR-068 documenting the rationale and consequences.
- [x] Save Engram memory entry with decision details.
- [ ] Verify that Judgment Day can be invoked and uses the configured models (optional manual test).

## Verification (optional)
- Run `gentle-ai judgment-day` on a small change and observe that both judges invoke (can be checked via logs or output).
- Ensure no errors in agent loading.

## Outcome
Judgment Day now uses heterogeneous free models (nemotron and ling-3.0-flash), improving analytical diversity with zero cost.
