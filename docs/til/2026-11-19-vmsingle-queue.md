# A 2-slot query engine and a 5-minute default step: why vmsingle kept restarting

**Date:** 2026-11-19
**Domain:** observability (VictoriaMetrics)

## Context

`vmsingle-athanor-metrics-db` restarted 37 times in 27 days (start 2026-10-22,
`~1.4/day`), each time with `lastState.terminated.reason: Unknown`,
`exitCode: 255` and **no** `OOMKilled` — an eviction, not a limit breach.
Working set was 640Mi against a 1Gi request. The `--previous` container log
showed what the engine was doing when it went: `maxConcurrentRequests=2`,
alert queries that "did not start" within a 10s queue budget, and slow-query
lines of 5-11 s.

Nothing was wrong with the data, the retention, or the disk. The TSDB was
fine and the *queries the monitoring plane aims at it* were not.

## Surprise

Three defaults stacked into that queue, and none of them is visible in the
manifests that looked "sized":

1. **The CPU limit picked the concurrency.** VictoriaMetrics derives its CPU
   budget from the cgroup quota, so a `1000m` limit reports one CPU and the
   default `-search.maxConcurrentRequests` (VM's own ceiling is
   `min(16, 2*CPUs)`) lands at **2**. The number in the log is not a tuning
   decision anyone made — it is the side effect of a resource request.
2. **vmalert's `-datasource.queryStep` default is 5m**, and that is precisely
   the `step=300s` in the log. The datasource stores at
   `dedup.minScrapeInterval: 30s`, so every rule evaluation expanded a grid 10x
   denser than the data it had.
3. **The alert fan-out was larger than the engine.** ~40 rules ticked every
   30 s across the plane's own rule files. Two slots, multi-second queries, a
   30 s arrival window: queue depth grows without bound by arithmetic, and the
   10 s `-search.maxQueueDuration` default then throws evaluations away —
   which reads downstream as *alerting errors*, not as "the query engine is
   saturated".

The trap: **the memory symptom pointed at the victim.** Reading "evicted, no
OOMKilled, 640Mi" invites "raise the limit". The 640Mi was the resting set; the
spike that crossed the 1Gi request was per-query buffers from a queue nobody
had bounded. Same reflex as `2026-10-21-vmsingle-scrapes-by-default.md`: the
problem was a *default* that generated load, not a resource that was too small.

The cost was also invisible at a glance because vmsingle logged it as
*slow queries* (5-11 s), and 5 s is `-search.logSlowQueryDuration`. Those
"slow queries" were mostly queue wait, not scan time — three weeks earlier the
same engine had recorded `vm_slow_queries_total: 0` with p99 at 1.9 ms
(`2026-10-30-trickster-rejected-no-roi.md`). Nothing about the TSDB changed in
between; the query shape and the slot count did.

## What to do next time

- **Read the queue, not the limit.** For a VictoriaMetrics pod that restarts
  without `OOMKilled`, the first question is `maxConcurrentRequests` and
  `maxQueueDuration` in the startup log plus `vm_slow_queries_total` — not the
  memory request.
- **Pin concurrency explicitly.** Leaving `-search.maxConcurrentRequests` at its
  default makes query capacity a function of a *resource limit*; changing the
  CPU limit silently re-tunes the engine. Declare the flag.
- **Set `-datasource.queryStep` to the dedup/scrape interval** on vmalert. The
  5m default is a Prometheus-era assumption, not a measurement.
- **Alert tick rate is not coverage.** Coverage is `for:` plus the `absent()`
  arm. A `for: 10m` rule evaluated every 60 s instead of 30 s detects at most
  30 s later and halves the arrival rate. Evidence over instinct: this changed
  intervals on 4 groups / 31 rules and deleted nothing. (The 3 self-rule groups
  stayed at 30s: six of their rules carry `for: 2m/3m`, caught by the verifier.)
- **Ask where the query load comes from before adding capacity.** In this repo
  the plane monitors itself, so the alert rules are also a vmsingle client; a
  rule sweep is a capacity decision.
- **Post-merge proof (T4):** 72h with no restarts, `top_queries` with nothing
  above 10 s, and `vm_slow_queries_total` flat. If memory still climbs without
  the queue, then (and only then) the next lever is
  `-search.maxMemoryPerQuery`, which bounds a single query instead of the fan-out.
