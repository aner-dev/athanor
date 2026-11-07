---
name: observability-audit
description: "Trigger: is workload X fully observed?, workload onboarding, pre-road/pre-prod gates, same observability questions for another workload. Pre-incident completeness audit per pillar: emit, collect, parse, alert, dashboard — with explicit N/A reasoning. Companion to observability (post-incident triage); uses observability-query for live checks."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "0.1-draft"
---

# Observability Audit — DRAFT SCAFFOLD

> Status: scaffold only. The fresh execution session authors this skill per
> `odd/tasks/observability-audit-skill.md` (T2). Do not treat this file as
> the skill until the DRAFT banner is removed.

## Intended activation contract

Use when someone asks whether a workload is fully observed, when onboarding
a workload, or as a pre-road / pre-prod gate. Answers per pillar
(logs / metrics / traces): does the workload EMIT the signal, is it
COLLECTED (scrape / filelog / sampler), PARSED/labeled usefully, ALERTED,
DASHBOARDED — or explicitly N/A with the reason (e.g. headscale binary
emits no traces: no instrumentation point, not neglect).

## Intended hard rules (to confirm at authoring)

- Verify each pillar by effect (live query via `observability-query`),
  never by manifest presence alone. Scrape object existing ≠ data flowing.
- N/A is a first-class verdict with a reason, not a gap.
- Never print secret values; follow house secret hygiene (curl-config auth).
- Boundary: breakage found during audit routes to `observability` triage;
  this skill reports completeness, it does not repair pipelines.

## References to write

- `references/checklist.md` — per-pillar questions + evidence shapes.
- `references/na-catalog.md` — known N/A cases with reasons (headscale
  traces, …).
