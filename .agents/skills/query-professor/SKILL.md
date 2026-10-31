---
name: query-professor
description: "Trigger: MetricsQL query help, vmui empty panel, instant vs range confusion, rollup window choice, last_over_time vs bare selector, vmui vs vmagent UI routing, starter queries for VictoriaMetrics. Teaches MetricsQL on the athanor VictoriaMetrics plane with live-tested queries."
license: Apache-2.0
allowed-tools: "kubectl port-forward (read-only) · curl GET against /api/v1/query, /api/v1/query_range, /api/v1/label/*/values (LAN host only) · read-only manifest inspection"
metadata:
  author: athanor-homelab
  version: "1.0"
---

# Queries Professor — MetricsQL on the Athanor VM Plane

## Trigger list (activate when ANY matches)

- "Why is my vmui panel / Grafana panel empty?"
- "Instant or range query? Query or Raw Query?"
- "What window do I put in `rate(...[...])` / `avg_over_time(...[...])`?"
- "`last_over_time` vs bare selector — which one?"
- "Where do I debug this: vmui or vmagent UI?"
- "Give me a starter query for …"

## Step-0 scripts (run first, cheapest evidence first, read-only)

```bash
# 0a. vmui API alive? (least cost — one instant query)
curl -sk -m 15 -G https://vmui.athanor.local/api/v1/query \
  --data-urlencode 'query=up' | head -c 200; echo
# 0b. What jobs exist? (bounds every later selector)
curl -sk -m 15 -G https://vmui.athanor.local/api/v1/label/job/values; echo
# 0c. UTC bounds for every ranged read in this session:
date -u +%FT%TZ
```

Rules: GET only. No `kubectl run` test pods, no cluster mutation.
`kubectl port-forward` + `curl` from a LAN host is allowed.
Never print secret values. All times UTC.

## Step 1 — Route the question: connection map (what lives where)

| Question | UI | Backend : port | State |
|---|---|---|---|
| "What is stored / query it" (graphs, Explore, Top queries, Query Analyzer trace) | vmui `https://vmui.athanor.local` | vmsingle `:8428` (Service alias; container listens `:8429`) | LIVE |
| "What is scraped / is my target up / what did discovery find" (`/targets`, `/service-discovery`) | vmagent UI `https://vmagent.athanor.local` | vmagent `:8429` | LIVE (verified post-merge 2026-10-31: `/targets` → 200, 84 active targets = `up` n=84; `/service-discovery` Discovered empty by design, see next table) |
| "Why is a series missing" | vmui Raw Query + `absent_over_time` | vmsingle | LIVE |

**What's-empty-where-and-why (memorize this table):**

| Empty where | Why (by design) | Confirm with |
|---|---|---|
| vmagent `/service-discovery` Discovered targets empty | By design: `-promscrape.dropOriginalLabels=true` drops `__meta_*`/discovered labels (memory/GC tradeoff on single-node, upstream [#9952](https://github.com/VictoriaMetrics/VictoriaMetrics/issues/9952)); relabel debug lives in `/api/v1/targets?state=dropped` instead | `discoveredLabels:{}` in active targets; revisit (dedicated slice setting the flag `false` + memory before/after) only if a missing target is in NEITHER active NOR dropped |
| vmagent `/targets` shows a target DOWN / missing | Scrape failed or relabel dropped it — this is scrape-side | `up{job="<job>"} == 0` in vmui; check vmagent UI `/targets` last-error column |
| `up{job="<job>"}` empty in vmui | No such job scraped (typo, or discovery never found it) — NOT a query bug | Step-0b job list; `count(up) by (job)` |
| Instant query returns a point, range graph has gaps | Staleness: no raw sample inside a step bucket; rollup had nothing to aggregate | Raw Query for the raw samples; widen window or use `default` gap-fill |
| `rate()` / `increase()` first point missing or flat | Lookbehind window extends before the first sample; rate needs ≥2 points in `[d]` | Extend range start earlier; check `absent_over_time(m[d])` |
| Counter `rate()` drops to 0 after restart | Counter reset — VM handles it (no PromQL-style spike), but a too-short `[d]` straddles the gap | Window ≥ 2× scrape interval |

## Step 2 — MetricsQL must-knows (the whole course in 6 rules)

1. **Instant vs range.** `/api/v1/query` evaluates at ONE timestamp (vmui
   Query tab pins it to range-end). `/api/v1/query_range` evaluates every
   `step` between `start` and `end` (graphs). Debugging order: instant first
   (does the series EXIST?), range second (what SHAPE?), Raw Query third
   (what did storage actually HOLD?).
2. **Bare selectors auto-wrap.** `up`, `up + foo`, `count(up)`,
   `abs(temperature)` are implicitly `default_rollup(up)` etc. —
   staleness-aware (marks stale series, avoids ghost points).
   `last_over_time(m[d])` is the PLAIN alternative: literally the last raw
   sample in `[d]`, no staleness logic. Prefer bare selectors; reach for
   `last_over_time` only when you want the raw last value (e.g. gauge
   "current value" single-stats).
3. **Omitted `[d]` is auto-set, not an error.** Missing window becomes the
   query `step` (`1i` in MetricsQL, `$__interval` in Grafana) — EXCEPT
   `default_rollup` and `rate`, which use `max(step, scrape_interval)` so
   graphs don't gap when step < scrape interval. Still: ALWAYS write `[d]`
   explicitly in saved queries/dashboards (explicit ≥ 2× scrape interval).
4. **`rate`/`increase` look BACK.** `rate(m[5m])` at time T uses samples in
   [T-5m, T]. No extrapolation (unlike PromQL), NaN results are stripped.
   Needs ≥2 points in the window: window < 2× scrape interval ⇒ flaky gaps.
5. **Names survive meaning-preserving funcs; `keep_metric_names` fixes the
   rest.** Aggregates drop `__name__` (grouped series); if two results would
   collide, add `keep_metric_names` modifier.
6. **Gap-fill without PromQL equivalent:** `q default 0` (fill empty with 0),
   `q1 if q2` / `q1 ifnot q2` (conditional keep). `absent_over_time(m[d])`
   returns 1 where the window has NO samples — the "prove it's missing" tool.

Sources (paraphrased, not quoted): MetricsQL docs `Implicit query
conversions` section (verified 2026-10-31 from upstream master:
missing `[d]` → `step`/`1i`; `default_rollup`+`rate` → `max(step,
scrape_interval)`; bare selector → `default_rollup(...)`; missing subquery
step → `1i`; non-selector inside rollup → `[1i:1i]` subquery); MetricsQL
`rate`/`increase` semantics; KeyConcepts series/cardinality vocabulary.
Security posture note (vmauth `#security`, verified same date): backends in
isolated private network, TLS on listeners, `authKeys` on `/-/reload`,
`/flags`, `/metrics`, `/debug/pprof` — internal-only exposure stays the
rule (see ADR-107).

## Step 3 — Live-tested starter queries (every one returned data)

Probed 2026-10-31 ~15:22 UTC via `GET /api/v1/query` on vmui.athanor.local
(+ one `/api/v1/query_range`, `start=-1h end=now step=5m`). Paste, run,
adapt the `{job=...}` value from Step-0b.

| # | Question it answers | Query | Live result |
|---|---|---|---|
| Q1 | "Is anything scraped at all?" | `up` | vector n=84 |
| Q2 | "Is MY job scraped?" | `up{job="vmagent"}` | vector n=1 |
| Q3 | "What's down right now?" | `up == 0` | vector n=10 |
| Q4 | "Down per job?" | `count(up == 0) by (job)` | vector n=9 groups |
| Q5 | "All jobs at a glance?" | `count(up) by (job)` | vector n=57 groups |
| Q6 | "5-min smoothed state (gap-tolerant)?" | `avg_over_time(up[5m])` | vector n=84 |
| Q7 | "Raw last value, no staleness logic?" | `last_over_time(up[5m])` | vector n=84 |
| Q8 | "Request rate into storage?" | `sum(rate(vm_http_requests_total[5m]))` | vector n=1 |
| Q9 | "Prove this selector matches nothing?" | `absent(up{job="nonexistent-job-xyz"})` | vector n=1 (i.e. confirmed absent) |
| Q10 | Range shape over 1h? | `avg_over_time(up[5m])` via `query_range`, `step=5m` | matrix n=84 series × 13 pts |

Implicit-conversion demo (ran live): `rate(vm_http_requests_total)` with
NO window succeeded (n=102) — the `[d]` was auto-set from step. Write the
window anyway (Rule 3).

## Step 4 — Anti-patterns (do NOT do these)

1. **Window < 2× scrape interval** in `rate`/`[d]` — flaky gaps, then
   "the query is broken" (it's the window). Our scrape interval: check the
   job's `scrape_interval`; default to `[5m]` unless you know better.
2. **Range-querying high-cardinality selectors in Grafana without step
   discipline** — queries are the expensive part (cardinality), not the UIs
   (embedded in binaries, ~zero cost). Aggregate first (`sum by (job)`),
   narrow labels, keep `step` coarse.
3. **Reading `up == 0` as "cluster broken"** — 10 down-targets on a healthy
   day is normal (blackbox probes for absent services, drained jobs). Group
   by job (Q4) before paging anyone.
4. **Public exposure of vmui/vmagent UI** — config/flag leak surface;
   internal-only via gateway+CNP (ADR-107). Share screenshots or the official VictoriaMetrics playground link, not the URL.
5. **Assuming the job name** — Step-0b first. `up{job="vmsingle"}` is EMPTY
   (the job is `victoriametrics` + `vmsingle`-backed series); the empty
   result is correct, the guess was wrong.

## Report template (answer format for investigations)

```text
Q: <one-line question>
Route: <vmui instant | vmui range | vmui Raw | vmagent UI /targets>
Query: <exact MetricsQL + UTC start/end/step>
Result: <n series/points + one-line reading>
Verdict: <data bug | scrape bug | query bug | empty-by-design + rule #>
Follow-up: <none | next query | vmagent UI check (post-T1)>
```
