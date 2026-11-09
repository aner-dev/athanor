# N/A catalog — known not-applicable cases

Format per entry: workload + pillar/stage, reason (no instrumentation
point vs scope choice vs not-yet-needed), what would change the verdict.

## headscale / traces → N/A

- Workload: `headscale` (ns `headscale-system`).
- Verdict: traces N/A (all five stages).
- Reason: the headscale binary exposes Prometheus metrics (`:9090`
  `/metrics`, scraped as `job="headscale"`) but ships no OTLP trace
  instrumentation — there is no span source to collect, so VT stages
  cannot exist. This is absence of an instrumentation point, not neglect.
- Would change: upstream headscale gains OTel tracing, or a gateway-side
  span source (Envoy/Gateway API telemetry) is adopted for the lane.

## headscale / logs alert+dashboard → GAP (not N/A)

- Logs exist (stdout → VL path per pipeline) but no log-based alert or
  dashboard was found (`apps/headscale/` carries no `VMRule` or dashboard
  seed). Do not file as N/A: the signal exists, the stages are missing.

## headscale / metrics alert+dashboard → GAP (not N/A)

- Metrics flow (`up{job="headscale"}` expected 1) but no `VMRule` and no
  dashboard seed exist. Same as above: GAP, not N/A.

## Template for new entries

- Workload / pillar / stage:
- Reason (pick one): no instrumentation point / single-node scope /
  not-yet-needed (name the gate that would need it):
- Evidence (query run + empty result, or manifest absence + binary docs):
- Would change:
