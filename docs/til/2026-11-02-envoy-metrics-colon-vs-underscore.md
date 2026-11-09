# Envoy admin metrics use `:` where Prometheus exposition uses `_` — translate before you grep

## Context

`cilium-dbg envoy admin clusters` prints canonical Envoy stat names
(`cx_connect_fail`, `rq_success`, `health_flags::healthy`), while the
same numbers scraped into VictoriaMetrics/Prometheus arrive with
sanitized names (dots/colons folded to `_`, `::` collapsed).

## Surprise

A stat name copied verbatim from the Envoy admin dump matches NOTHING
in vmui/Grafana, and a PromQL name pasted into an admin-dump grep
matches nothing either. The 2026-11-02 triage compared
`ingress-cluster cx_connect_fail=142` (admin) against scraped
`envoy_cluster_upstream_cx_connect_fail` (metrics) — same counter, two
spellings. Grepping either surface with the other surface's spelling
reports "no such metric" for a counter that is very much there.

## What to do next time

- Admin dump → metrics: `envoy_cluster_upstream_` prefix, `.`/`:`/`::`
  become `_`. Metrics → admin: strip the prefix, restore the original
  punctuation from `config_dump` if unsure.
- When recording a threshold ("alert on cx_connect_fail"), record BOTH
  spellings plus which surface each belongs to.

## Related

- `docs/til/2026-11-02-cilium-l7-proxy-outage.md` — design item 4
  (alert on `envoy_cluster_upstream_cx_connect_fail{ingress-cluster}`).
