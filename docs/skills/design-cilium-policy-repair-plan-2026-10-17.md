# Repair plan — design-cilium-policy payload (T1)

Date: 2026-10-17 · Repo SSOTs only; no external-repo content imported.

## What changes in `.opencode/skills/design-cilium-policy/`

| Path | Action | Rationale |
| ---- | ------ | --------- |
| `references/analysis-checklist.md` | **AUTHOR** | Phase 1 is MANDATORY; checklist is the phase's substance. |
| `references/cnp-schema.md` | **AUTHOR** | Phase 2's authoring surface is the largest block; keeps SKILL.md readable. |
| `references/validation.md` | **DELETE declaration** | SKILL.md:57-59 already lists the 3 commands inline. |
| `references/ccnp-cached.yaml` | **DROP declaration** | Committed snapshot of live cluster state rots silently; contradicts net-probe/SKILL.md:26-29 ("static evidence never concludes a verdict"). Phase 0.5 becomes a hard STOP on cache-miss. |

## SSOTs the authored content must reflect

1. **Athanor naming conventions and label taxonomy** — SKILL.md:51 already instructs this;
   `references/analysis-checklist.md` operationalizes it with the namespace-prefixed
   matchLabels rule (ADR-040).
2. **CCNP overlap/conflict cross-reference against Phase 0 baseline** — SKILL.md:43.
3. **Network-zone tagging** — per `docs/conventions/` naming convention.
4. **net-probe doctrine** — enforced at Phase 3 DoD, not duplicated here.

## What content must NOT come from

- Generic Cilium docs (docs/ tree of cilium/cilium).
- External skill repos (`VincentChuWaiChow/vanguard-frontier-agentic`, any other).
  That content is **cited** (upstream stance ref: cilium/cilium#43656 not_planned),
  never copied. The severity-ladder taxonomy is ported in T2 with attribution.
