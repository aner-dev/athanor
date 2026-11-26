# A throttled CFS period does not mean the workload needs more CPU

## Context

Auditing whether a row of `200m` CPU requests could drop to `100m`, two workloads
showed up as already throttled: `forgejo` on **12.18%** of CFS periods and
`openbao` on **5.65%**, at quotas of 1000m and 500m. The obvious reading was
"these are under-provisioned, the limit is the problem", and the obvious fix was
to double the limits.

Both readings were wrong, and the measurement that settled it was not the one
that raised the alarm.

## Surprise

The throttling is real — `container_spec_cpu_quota / container_spec_cpu_period`
confirms 1000m and 500m, so no hidden limit — but the sustained need is nowhere
near it:

| | `forgejo` | `openbao` |
| --- | --- | --- |
| periods throttled | 12.18% | 5.65% |
| peak 1-minute usage, 24h | **410m** | **34m** |
| minutes above the limit, 24h | **0** | **0** |

A container with a 100ms period and a 1000m quota can spend at most 100ms of CPU
inside one period. Want 120ms in a slice and sit idle for the rest of the second,
and the kernel throttles you while the minute average stays at 410m. That is the
cgroup-v2 CFS quota behaviour, and 12% of periods throttled buys **micro-stalls,
not degradation**. Raising the quota does not remove the artifact, it scales it.

The second surprise is the metric itself. Summing
`container_cpu_cfs_throttled_seconds_total` with `increase()` over a long window
produced numbers *larger than the window* — 852482s inside 48h — because pod names
recycle across ReplicaSet revisions and the sum spans containers. Those numbers
are unusable as magnitudes; only their zero/non-zero reading survives.

## What to do next time

- Read throttling as `rate(container_cpu_cfs_throttled_periods_total) /
  rate(container_cpu_cfs_periods_total)`, per container, and never as a sum of
  throttled seconds.
- Before concluding "it needs more CPU", ask for the **sub-minute peak against the
  quota**, not the p95. A sustained overrun and a burst that outruns its slice look
  identical in every average-based metric and are different problems with opposite
  remedies.
- Do not gate CI on the throttle ratio. On an idle node it is non-zero by
  construction, so such a gate is red forever and teaches people to double limits
  to silence it.
- A 5-min or 1-min average can never show a 100ms artifact. When a number and the
  kernel disagree, believe the kernel and go find the resolution that shows it.
