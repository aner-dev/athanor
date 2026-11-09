---
tags: [RSS]
---

# My CPU fan filed the observability ticket

## Context

Days of CI jobs with a silent machine. Then two symptoms at once, on equally
busy days: the CPU fan spinning up during CI runs, and the polybar CPU readout
pinned at 100%. No dashboard fired. No rule existed. A fan curve and a bar
widget did the monitoring — the physical world alerted before the stack did.

## Surprise

The contrast — same workload, new noise — was the actual finding, and the
investigation showed why nothing had fired: Forgejo runner jobs execute as
host podman containers, outside every scrape. Service-scrape and probe are
intentionally empty (headless daemon), cAdvisor cannot see host-podman
containers, and zero series anywhere carry CI job identity (no run id, no job
name, no dashboard). The 99% spikes were invisible **by construction**. What
followed turned "my computer sounds wrong" into attributed signal: a wasted
`mise install` on skipped path-gated jobs (fixed, PR #338), a postmortem TIL,
a scoped audit proving the gap by effect (job-CPU query returns `[]`), and a
pilot comparing emission vehicles — personalized observability for one runner
and one local CI.

## Next time

When the symptom is physical (noise, heat, a widget), ask first what *should*
have fired and didn't — the missing alert is the finding, not the noise.
Record baseline numbers (10–12 s Setup per job) *before* changing anything;
without them the improvement is a story, not a measurement. And check the
runner's own docs for staleness first: a README digest and a capacity comment
were both wrong, and either could have sent the investigation down the wrong
hole.

## Operator's words

[ ]
