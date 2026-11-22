---
name: functionality-audit
description: "Trigger: functionality audit, capability audit, functionality gap, service ROI. Produce a capability inventory with gap verdicts and conditional ROI, read-only."
license: Apache-2.0
metadata:
  author: "gentleman-programming"
  version: "1.0"
---

# Functionality audit

## Activation Contract

Activate on an explicit functionality/capability audit, a suspected "functionality gap", or an ODD task that must decide whether a service earns its deployment cost. Not for documentation coverage (`documentation-audit`) or workload WHAT verdicts (`workload-decision-review`).

## Hard Rules

- Read-only: no manifests, no cluster/kubectl, no secret values, no commits.
- State current system boundaries by name only (human vault vs machine-material SSOT).
- Never invent a need: mark multi-device/sharing/licensing as conditional until evidenced.
- Mark version-dependent claims "verify against deployed version"; cite primary URLs or file:line.
- Separate capability from trigger: a feature existing is not a reason to deploy.
- Technical artifacts in English.

## Decision Gates

| Situation | Verdict |
|---|---|
| Existing tool already supplies it | `Covered locally` |
| Real friction, fixable without a server | `Client-side gap` |
| Value only with an unproven trigger | `Conditional` |
| Deliberately owned by another system | `Not a goal` |
| Upstream does not ship it | `Not shipped` |

## Execution Steps

1. Read the ODD spec/deployment intent up to `## Log`; record the user's exact trigger string.
2. Inventory baseline systems and SSOT boundaries; list no values.
3. Build capability areas from primary docs, not marketing pages.
4. For each capability return: gives / does NOT give / current alternative / gap verdict.
5. Check shipped-vs-planned status for auth, passkeys and policy features.
6. Model ROI with explicit assumptions and a break-even formula; no invented measurements.
7. Write `docs/audits/<DOMAIN>_FUNCTIONALITY_AUDIT_YYYY-MM-DD.md`; self-review every linked S#.

## Output Contract

Return the report path, gap counts by verdict, the conditional trigger statement, the ROI break-even with assumptions, open questions, and which specs were covered. No secret material, no implementation proposal beyond a clearly labelled outline.

## References

- `.agents/skills/workload-decision-review/SKILL.md`
- `.agents/skills/documentation-audit/SKILL.md`
- `docs/conventions/deployment-intent.md`
- `docs/audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md`
