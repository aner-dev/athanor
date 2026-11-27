# Deployment Intent (Pre-Context Questionnaire)

Paste this block at session start when onboarding a workload. If present, the `workload-decision-review` skill (`.agents/skills/workload-decision-review/SKILL.md`) Q-1 trusts it and skips rediscovery. If absent, the skill runs the full evidence chain.

```markdown
## Deployment Intent
- Stateless? yes/no (no PVC and no backup when yes)
- Data source? new-empty / existing-path:<path> / nas:<server>/<share>
- Canonical data? sqlite-db / media-library / cache-queue / postgres-cnpg / multi-writer
- Chart vehicle? native:<chart> / app-template / raw:<reason> (ADR-113)
- Exposure? internal-only / lan / external
- Core intent (one line)? <what this workload is for>
```

Rules: cite evidence (chart values key or docs link) where known. Unknowns stay explicit, never assumed.

## Required step when a workload consumes a secret

A workload that needs a secret is not onboarded until its payload is **declared**, not typed by
hand: add the contract entry to `contracts/contract.yaml`, run `mise run bao:converge`, then land the
`ExternalSecret` whose target name and mount-relative key match the contract, and confirm
`mise run bao:audit --live` passes. The standard is
[external-secrets-contract.md](external-secrets-contract.md) (ADR-088).
