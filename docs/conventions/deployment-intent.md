# Deployment Intent (Pre-Context Questionnaire)

Paste this block at session start when onboarding a workload. If present, `workload-decision-review` Q-1 trusts it and skips rediscovery. If absent, the skill runs the full evidence chain.

```markdown
## Deployment Intent
- Stateless? yes/no (no PVC and no backup when yes)
- Data source? new-empty / existing-path:<path> / nas:<server>/<share>
- Canonical data? sqlite-db / media-library / cache-queue / postgres-cnpg / multi-writer
- Exposure? internal-only / lan / external
- Core intent (one line)? <what this workload is for>
```

Rules: cite evidence (chart values key or docs link) where known. Unknowns stay explicit, never assumed.
