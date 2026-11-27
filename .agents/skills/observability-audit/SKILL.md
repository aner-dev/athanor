---
name: observability-audit
description: "Trigger: is workload X fully observed?, workload onboarding, pre-road/pre-prod gates, same observability questions for another workload. Pre-incident completeness audit per pillar: emit, collect, parse, alert, dashboard — with explicit N/A reasoning. Companion to observability (post-incident triage); uses observability-query for live checks."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

# Observability Audit

Pre-incident completeness audit: for one workload, answer per pillar
(metrics / logs / traces) whether the signal is emitted, collected,
parsed, alerted, and dashboarded — or explicitly N/A with a reason.
Triage (`observability`) owns post-incident repair; this skill owns the
pre-incident question and never repairs pipelines itself.

## Activation Contract

Use when someone asks whether a workload is fully observed, when
onboarding a workload, or as a pre-road / pre-prod gate. One workload per
run; name it first (namespace + app label). For "same questions for
another workload", rerun with the new workload name — do not generalize
from the previous run.

## Hard Rules

- Verify each pillar **by effect** via `observability-query` (live query
  returns rows/series). Manifest presence alone proves nothing: a
  `VMServiceScrape` existing ≠ data flowing.
- N/A is a first-class verdict with a reason (no instrumentation point,
  single-node scope, not-yet-needed), never a gap to fix silently.
- Never print secret values, SOPS-encrypted content, or live `Secret`
  `.data`. Secret names/refs only.
- Boundary: breakage found during audit routes to `observability`
  triage with the failing hop + observed effect. This skill reports
  completeness; it does not edit pipelines, silencios, or rules.
- Endpoints come from `.agents/skills/observability-query/references/endpoints.md`
  only. Never invent URLs; if the endpoint file flags an entry as
  unproven, mark the dependent pillar `UNKNOWN (endpoint unproven)`
  instead of auditing it.

## Execution Steps

1. Resolve the workload identity (namespace, `app.kubernetes.io/name`,
   Service + ports) and the five stages per pillar from
   `references/checklist.md`.
2. For each pillar (metrics → logs → traces), walk emit → collect →
   parse → alert → dashboard, checking each stage by effect through
   `observability-query`. Record the query + result shape per cell.
3. Where the signal cannot exist, record N/A with the reason from
   `references/na-catalog.md` (or a new reason with the same fields:
   which stage, why impossible/irrelevant, what would change it).
4. Emit the verdict table (one row per pillar, one column per stage:
   `OK / GAP / N/A / UNKNOWN`) plus the gap list ordered by
   pre-incident value (missing alert > missing dashboard > missing
   parse label).

## Output Contract

Return: workload identity, verdict table (3 pillars × 5 stages),
per-cell evidence (query run + rows/series or N/A reason), gap list
with the cheapest check that would close each gap, and any triage
handoff (failing hop + observed effect) if breakage was found.

## References

- `references/checklist.md` — per-pillar questions + evidence shapes.
- `references/na-catalog.md` — known N/A cases with reasons.
