---
name: observability-query
description: "Trigger: query metrics/logs/traces/alerts in repo dialect, MetricsQL/LogsQL help, check what is firing, discover labels/fields. Curl-based querying of vmsingle/VictoriaLogs/VictoriaTraces/Alertmanager through house endpoints and CNP-safe paths. Adapted from upstream VictoriaMetrics/skills query plugin (attribution inside); house-authored parts are endpoints, auth, and lanes only."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

# Observability Query

Curl-based, read-only querying of the four house backends. Adapted from
upstream [`VictoriaMetrics/skills`](https://github.com/VictoriaMetrics/skills)
query plugin (`victoriametrics-query`, `victorialogs-query`,
`victoriatraces-query`, `alertmanager-query` + `api-reference.md`
pattern; Apache-2.0): the **shape** (env-var base URLs, curl-config-file
auth with `curl -q`, per-backend skill-to-API mapping) is upstream's;
the **endpoints, auth refs, and CNP lanes** are house-authored in
`references/endpoints.md` (house rule below stays stricter than upstream:
upstream documents an AM-down fallback to the metrics API). MCP is 0-active here — every check is curl.

## Activation Contract

Use when an agent or human needs rows/series, not manifests: run a
MetricsQL/LogsQL/trace/alert query, discover labels/fields, check what
is firing, or back an `observability-audit` cell with by-effect evidence.

## Hard Rules

- Read-only. No silences, no rule edits, no data writes. Upstream
  `alertmanager-query` can manage silences — here that path stays gated
  behind an explicit human order, named workload + duration.
- Auth via curl config file (`$VM_CURL_CONFIG`, mode 0600), never `-H`
  on the CLI, never printed values. Local ClusterIP access leaves it
  unset (upstream default `/dev/null`); remote/gateway access uses the
  house secret ref named in `references/endpoints.md` (name only).
- Base URLs via env vars (`$VM_METRICS_URL`, `$VM_LOGS_URL`,
  `$VM_TRACES_URL`, `$VM_ALERTMANAGER_URL`). House rule: one backend per
  env var, with the two named exceptions in `references/api-reference.md`:
  vmalert rules via the metrics path, and the upstream AM-down fallback
  (metrics `/api/v1/alerts`).
- Endpoints in `references/endpoints.md` carry a status
  (`proven-live` + date, or `manifest-only`). If `manifest-only`, run
  the query but report the result as `UNPROVEN-ENDPOINT` alongside —
  that is T4's job to promote, not this query's to assume.
- Never invent URLs. Prefer ClusterIP + `kubectl port-forward` or the
  documented CNP-safe client path; gateway hostnames only where the
  endpoint file names them.

## Execution Steps

1. Pick the backend by signal (metrics / logs / traces / alerts) and
   load its env var + endpoint row from `references/endpoints.md`.
2. Build the curl from `references/api-reference.md` (instant/range,
   LogsQL select, Jaeger trace search, AM alerts list) with
   `curl -q --config "$VM_CURL_CONFIG"` (or `/dev/null` local).
3. Run, capture HTTP status + trimmed body; on empty, run the
   discovery variant first (labels/fields/services) to separate "no
   data" from "wrong filter".
4. Return: exact query, endpoint used, row/series count, one-line
   reading. On error return status + body excerpt + the next hop
   (`observability` triage) instead of retrying blindly.

## Output Contract

Return per query: backend, full URL path (base + endpoint), result
count, sample (≤5 lines/series), and endpoint status
(`proven-live`/`manifest-only`). No secret material, ever.

## Cilium Envoy upstream counters (ready-to-run MetricsQL)

Three counters discriminate which arc failed behind a Gateway `503` —
mechanism and the measured incident in
`docs/til/2026-11-11-which-counter-proves-which-arc.md`:

```promql
# EDS had no healthy host: no connection was attempted at all
sum(rate(envoy_cluster_upstream_cx_none_healthy[5m]))

# A connection was attempted and did not complete
sum(rate(envoy_cluster_upstream_cx_connect_fail[5m]))

# Connected, but the reply missed its deadline
sum(rate(envoy_cluster_upstream_rq_timeout[5m]))
```

Reading: `none_healthy` ⇒ discovery/readiness arc (EndpointSlice, pod
readiness); `connect_fail` ⇒ the Envoy→pod socket; `rq_timeout` ⇒
request/reply. A flat `rq_timeout` next to a climbing `none_healthy` is
explicitly NOT the pod→VIP hairpin arc (that one is a deterministic 5.0 s
timeout). Names here are the **scraped** spelling; the Envoy admin dump prints
`cx_none_healthy` (see
`docs/til/2026-11-02-envoy-metrics-colon-vs-underscore.md`).

**These series are NOT scraped in this cluster today, so an empty result is
the expected outcome — not a health signal.**
**Historical note, closed 2026-11-11 (PR #381).** Until that merge the scrapes
directory (`scrape-agent.yaml`, `scrape-operator.yaml`, `scrape-hubble.yaml`,
`scrape-hubble-relay.yaml`) contained **no `cilium-envoy` scrape** while
`infrastructure/controllers/core/networking/cilium/base/observability/alerts-rules/cilium-rules.yaml` already referenced `envoy_*` series, so
those rules could not fire. It now contains `scrape-envoy.yaml`
(`k8s-app: cilium-envoy`, port `envoy-metrics`, 9964) and the merged rules live
in `infrastructure/controllers/core/networking/cilium/base/observability/alerts-rules/envoy-upstream-rules.yaml`. Read an empty `envoy_*` result as
"the scrape is broken" — never as "Envoy is healthy" — and check
`up{job="cilium-envoy"}` first: `CiliumEnvoyScrapeDown` pages on its absence
after 10m.

## References

- `references/endpoints.md` — house endpoints + how to reach them.
- `references/api-reference.md` — adapted query constructs with house examples.

## Attribution

Query shape, env-var + `curl -q` curl-config auth pattern, and skill-to-API
mapping adapted (modified/condensed) from `VictoriaMetrics/skills` (Apache-2.0,
https://github.com/VictoriaMetrics/skills, snapshot 2026-11; no NOTICE to retain):
`plugins/query/skills/victoriametrics-query`,
`victorialogs-query`, `victoriatraces-query`, `alertmanager-query`,
and their `references/api-reference.md`. House endpoints, auth refs,
CNP lanes, Tempo subset, `manifest-only`/`proven-live` gate, no-silences gate,
and all examples are original to this repo.
