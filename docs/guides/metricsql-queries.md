# MetricsQL Queries — Human Companion Guide

Same curated material as the `query-professor` agent skill, written for
humans. UIs: **vmui** `https://vmui.athanor.local` (live, queries stored
data) · **vmagent UI** `https://vmagent.athanor.local` (LIVE since PR #236 —
`/targets` → 200 post-merge; `/service-discovery` Discovered empty by design,
see §1).

All times UTC. All reads are GETs — nothing here mutates the cluster.

## 0. Is it up? (30 seconds)

```bash
curl -sk -G https://vmui.athanor.local/api/v1/query \
  --data-urlencode 'query=up' | head -c 200; echo
date -u +%FT%TZ   # bounds for every ranged read below
```

## 1. Which UI answers my question?

- **"What is stored?"** → vmui: Query tab (instant, pinned to range-end),
  Raw Query (raw samples as stored), Explore (top/active queries), Tools →
  trace checkbox → Query Analyzer.
- **"What is scraped? Is my target up?"** → vmagent UI `/targets` and
  `/service-discovery` (LIVE since PR #236 — verified `/targets` → 200 post-merge).
  Known limitation: `/service-discovery` Discovered targets are empty by design
  (`-promscrape.dropOriginalLabels=true` trades the relabel-debug view for lower
  memory/GC on single-node; debug drops via `/api/v1/targets?state=dropped`).
- **"Why is a series missing?"** → vmui Raw Query + `absent_over_time`.

## 2. Instant vs range (the #1 confusion)

- **Instant** (`/api/v1/query`): one timestamp. "Does this series EXIST?"
- **Range** (`/api/v1/query_range` with `start/end/step`): one point per
  step. "What SHAPE does it have?"
- Debug order: instant → range → Raw Query (what storage actually holds).

## 3. The six MetricsQL rules that matter

1. **Bare selectors auto-wrap** into staleness-aware `default_rollup(...)`.
   `last_over_time(m[d])` is the plain alternative (literally the last raw
   sample) — use it for "current value" single-stats only.
2. **Missing `[d]` is auto-filled** from step (`1i` / `$__interval`), except
   `default_rollup` and `rate` which use `max(step, scrape_interval)`.
   Write windows explicitly anyway — explicit ≥ 2× scrape interval.
3. **`rate`/`increase` look BACK** (`rate(m[5m])` at T reads [T−5m, T]),
   need ≥2 points in the window, no extrapolation, NaNs stripped.
4. **Names survive** meaning-preserving functions; add `keep_metric_names`
   when aggregates would collide.
5. **Gap-fill toolkit** (no PromQL equivalent): `q default 0`,
   `q1 if q2` / `q1 ifnot q2`, and `absent_over_time(m[d])` to prove a
   window has no samples.
6. **Queries cost, UIs don't.** Both UIs are embedded in their binaries
   (~zero resource cost). Cardinality is the expensive part: aggregate first
   (`sum by (job)`), narrow labels, keep Grafana `step` coarse.

## 4. Starter queries (all returned live data 2026-10-31 ~15:22 UTC)

| Goal | Query |
|---|---|
| Anything scraped? (84 series) | `up` |
| My job scraped? | `up{job="vmagent"}` |
| What's down? | `up == 0` |
| Down per job? | `count(up == 0) by (job)` |
| All jobs at a glance? (57 groups) | `count(up) by (job)` |
| Gap-tolerant state? | `avg_over_time(up[5m])` |
| Raw last value? | `last_over_time(up[5m])` |
| Request rate into storage? | `sum(rate(vm_http_requests_total[5m]))` |
| Prove a selector matches nothing? | `absent(up{job="nonexistent-job-xyz"})` |
| 1h shape (`step=5m`, 84×13)? | `avg_over_time(up[5m])` via `query_range` |

Get the job list first — never guess job names:

```bash
curl -sk -G https://vmui.athanor.local/api/v1/label/job/values; echo
```

## 5. Empty? Read this before "fixing" the query

- `up{job="<job>"}` empty → bad job name or undiscovered target (check §4
  job list), NOT a query bug. (E.g. `job="vmsingle"` is empty by design.)
- Instant has points but graph gaps → staleness: no raw sample in a step
  bucket. Widen the window or `q default 0`.
- `rate()` first point missing → window reaches before the first sample.
- A few `up == 0` (10 on probe day) is normal (blackbox probes, drained
  jobs) — group by job before paging anyone.

## 6. Don'ts

Window < 2× scrape interval · unaggregated high-cardinality range queries ·
public exposure of either UI (internal-only per ADR-107; share screenshots
or the official playground link) · guessing job names.

## Sources (paraphrased)

MetricsQL docs (`Implicit query conversions`, `rate`/`increase`
semantics), KeyConcepts (series/cardinality), vmui docs (Query/Raw/Explore/
Tools), vmauth `#security` (isolated backends, TLS, authKeys on `/-/reload`,
`/flags`, `/metrics`, `/debug/pprof`) — gap-fetch bodies verified
2026-10-31 from upstream `master` raw docs. Upstream repos checked
Apache-2.0 licensed (VictoriaMetrics, fluxcd/agent-skills); structure
imitated, no text copied.
