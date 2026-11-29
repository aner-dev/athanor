# Availability promise — portfolio site

**Status:** availability is measured and alerted on; the latency and error-rate
targets below are declared but not yet instrumented. This is a curated
statement for readers. It intentionally contains no internal hostnames,
addresses, raw telemetry, tool versions or infrastructure topology.

## Why promise anything

This site runs on a single home node behind a free outbound tunnel. It is a
demonstration of operating a public service, not a hosted product with a
contract. An availability objective is useful precisely because it is
uncomfortable: it puts a number on the downtime the author accepts and makes
every incident measurable instead of anecdotal.

## Service level indicators

| Indicator | Target | Window | Status |
|---|---|---|---|
| Availability — share of successful public HTTP checks | **99.5%** | rolling **30 days** | Measuring and alerting |
| Error rate — failed checks as a share of all checks | **≤ 0.5%** | rolling **30 days** | Derived from the same checks; no separate application errors exist on a static site |
| Time to first byte, 95th percentile | **< 500 ms** | rolling **7 days** | Declared only: the current static server does not expose request latency, so no result is claimed |

The availability check is a plain external-style HTTP request to the public
site: a successful response counts as good, a failure or timeout counts as bad.
The success ratio over the window is the indicator; the complement is the error
budget consumed. A 99.5% objective over 30 days allows roughly 3.6 hours of
failure per month. That is deliberately honest for one node: a five-nines
claim here would be theatre.

## Error-budget policy

- Fast burn (a short, steep run of failures) **pages**: stop shipping changes
  to the site and restore service first.
- Slow burn (a smaller failure rate over a longer period) **opens a ticket**:
  schedule the fix, do not stack new surface on top of it.
- If most of the period budget is gone, non-critical changes to the workload
  are frozen until the budget recovers or the objective is revised in writing.
- If the measurement system itself goes quiet, that is not health. A missing
  signal is treated as an unknown, never as a success.
- The objective is reviewed monthly against observed data. Three comfortable
  months may justify tightening it; repeated node-related burns justify
  lowering it instead of adding exceptions.

## What is deliberately not claimed

- No uptime guarantee and no service credit. This is a measured ambition.
- No latency result until request timing is actually collected.
- No claim that the last 30 days met the target. Outages stay in the history and
  are shown as they happened, including long ones.
- No claim that an in-cluster health check proves public availability. A
  separate, off-cluster prober is the trustworthy view; the in-cluster signal
  is only the internal debugging view.

The public history and the current number belong on the status page. Until the
off-cluster prober is deployed, this document states the contract and the
method, not a live reading.
