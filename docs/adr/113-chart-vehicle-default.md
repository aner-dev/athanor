# ADR-113: Chart Vehicle Default (native vs app-template vs raw)

Status: Proposed
Date: 2026-11-09
Scope: every workload onboarded after this ADR; existing 6+6+4 split is grandfathered, migrations incremental.

## Context

ADR-085 standardised workload identity for app-template consumers; `app-template-values-subset.md` gates the values subset; the `values-subset` CI job vets keys. None of them selects the vehicle for greenfield without a chart: `workload-decision-review` has 11 decision rows and zero on chart vehicle, and the only two-lane table lives in `.opencode/skills/` which the harness never loads. Result: 6 app-template + 6 native + 4 raw (incl. `headscale` operator-managed) with no doctrine admitting or forbidding the third lane.

## Decision

Adopt `docs/conventions/chart-vehicle.md`: vendor chart → native; no chart → bjw-s app-template; raw ONLY for CronJob/static-route class with recorded reason. ADR-085 governs identity, NOT vehicle selection.

## Consequences

- `workload-decision-review` gains a Chart vehicle row; `helmrelease-baseline` + `app-template-workload` are ported to `.agents/skills/`.
- `deployment-intent.md` gains a `Chart vehicle?` field; AGENTS.md gains one Non-Negotiable bullet.
- Follow-up (not this ADR): fail-closed `check-chart-vehicle.sh` gate (every `apps/*/base` resolves a vehicle or a `# vehicle: raw — reason` marker).
