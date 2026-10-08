# ADR-068: Judgment Day Configuration with Dual-Model Judges (Free Tier Only)

## Status
Accepted

## Context
We want to configure the Judgment Day skill to use two different language models for the blind judges to increase diversity of analysis and reduce correlated errors, while ensuring all configured models are 100% free tier (no paid models) to avoid unintended costs. The skill provides two independent judges (A and B) that run concurrently. By default, both judges use the same model, which may lead to similar blind spots.

## Decision
We will configure:
- Judge A (`jd-judge-a.md`) to use `openrouter/nvidia/nemotron-3-super-120b-a12b:free`
- Judge B (`jd-judge-b.md`) to use `openrouter/inclusionai/ling-3.0-flash-sante:free`

Both models are available in the agent's `models.json` and are explicitly marked as free (`:free` suffix). This ensures heterogeneous reasoning while strictly adhering to the free-only requirement.

## Consequences
### Positive
- Increased likelihood of catching diverse classes of issues due to different model strengths and training data.
- Reduced risk of systematic bias from a single model.
- Zero cost as both models are free tier.
- Compliance with the requirement to use only :free models for automated skills.

### Negative
- Slightly increased complexity in managing two separate model configurations.
- Potential for inconsistent severity scoring between models; however, the judgment day process merges findings and escalates only those surviving two rounds, mitigating this risk.

## Implementation
Updated the following files:
- `/home/aner/.gentle-shell/agent/agents/jd-judge-a.md`: set `model: openrouter/nvidia/nemotron-3-super-120b-a12b:free`
- `/home/aner/.gentle-shell/agent/agents/jd-judge-b.md`: set `model: openrouter/inclusionai/ling-3.0-flash-sante:free`

No changes to chains or settings were required; the skill invokes the configured agents directly.

## Related
- Judgment Day skill (`gentle-ai-judgment-day`)
- Model selection in `models.json`
