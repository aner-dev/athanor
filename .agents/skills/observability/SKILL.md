---
name: observability
description: "Trigger: no llega telemetria, no llega telemetría, logs/metrics/traces missing in Grafana/VL/VT. Triage missing telemetry across the logging/tracing pipeline."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

# Observability Triage

## Activation Contract

Use this skill when telemetry does not arrive: empty Grafana panels, missing
logs in VL, or missing traces in VT. Diagnose hop-by-hop by effect, never by
reading secret values.

## Hard Rules

- Verify each hop by effect (pods Ready, ESO SecretSynced, HelmRelease True).
  Never print secret values, tokens, or dereferenced Secret payloads.
- Follow the pipeline order in `references/pipeline.md`; do not jump to the
  collector before the edge (app/filelog) is proven.
- Cite only evidence shapes in `references/failure-modes.md`. Do not invent
  manifest paths; known baseline per feature doc Log L3: zero OTLP in `apps/`,
  no prior observability skill, ADR-096 absent on main.

## Decision Gates

| Symptom | Action |
| --- | --- |
| No logs for one workload | Check app stdout, then filelog DaemonSet, then VL |
| No metrics in vmsingle | Check OTLP exporter config, then collector, then vmsingle |
| No traces in VT | Check sampler/override, then collector, then VT |
| ESO never syncs | Load bao preflight before touching manifests |
| Pods blocked at admission | Load PSS shapes before editing securityContext |
| Flux change never lands | Load cascade pattern before suspend/resume |

## Execution Steps

1. Classify the missing signal (logs / metrics / traces) and load
   `references/pipeline.md` for that hop order.
2. Walk each hop by effect: workload pods, DaemonSet/collector pods, backend
   (VL, vmsingle, VT), then Grafana datasource.
3. On auth/sync failure load `references/failure-modes.md` bao preflight;
   on admission refusal load PSS shapes; on stuck rollout load flux cascade.
4. Report the first failing hop with its observed effect and the fix.

## Output Contract

Return: failing hop + observed effect (Ready/Synced/True state), fix applied
or proposed, and any follow-up gate evidence.

## References

- `references/pipeline.md` — hop order and by-effect checks.
- `references/failure-modes.md` — bao 403, PSS shapes, flux cascade.
