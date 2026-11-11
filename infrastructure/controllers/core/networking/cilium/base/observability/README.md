# cilium — observability

What this plane collects from Cilium, which rules read it, and where the alerts
land — mechanics in `docs/conventions/scrape-contract.md`.

## Scraped components

| Component | Vehicle | File | job label |
| --- | --- | --- | --- |
| `cilium-agent` | `VMPodScrape` | `scrapes/scrape-agent.yaml` | `cilium-agent` |
| `cilium-operator` | `VMServiceScrape` | `scrapes/scrape-operator.yaml` | `cilium-operator` |
| `hubble` | `VMServiceScrape` | `scrapes/scrape-hubble.yaml` | `hubble-metrics` |
| `hubble-relay` | `VMServiceScrape` | `scrapes/scrape-hubble-relay.yaml` | `hubble-relay` |
| `cilium-envoy` | `VMServiceScrape` | `scrapes/scrape-envoy.yaml` | `cilium-envoy` |

Only the agent is pod-scoped. The envoy scrape binds `svc/cilium-envoy`
(`k8s-app: cilium-envoy`), port `envoy-metrics` 9964, path `/metrics`, keeping
the upstream counters plus `envoy_server_*`; admin 9901 is debug-only.

## Rules

- `alerts-rules/cilium-rules.yaml` — agent liveness/maps/drops/endpoints,
  operator liveness/IPAM, Envoy **downstream** 5xx, hubble.
- `alerts-rules/envoy-upstream-rules.yaml` — the upstream leg: no healthy
  upstream (requests refused), upstream 5xx, upstream connect failures.

`alertgroup: networking` + `severity: warning` reaches route 2 of
`alerts-manager-ntfy.yaml` → `ntfy-system` → `athanor-system`; `critical`
matches route 1 first and lands on `athanor-critical`.

## An empty `envoy_*` panel is not health

`cilium-rules.yaml` referenced `envoy_http_downstream_rq_xx` and the 2026-11-02
TIL documented an alert on `envoy_cluster_upstream_cx_connect_fail`, while
nothing collected a single `envoy_*` series — no scrape selected
`svc/cilium-envoy`. Measured 2026-11-11: `count(envoy_cluster_upstream_cx_total)`
returned **0** series against a positive control of **8** `cilium_agent_*`
series on the same endpoint, so no rule could fire and the Gateway-only 503s of
2026-11-02 and 2026-11-11 stayed CLI-only debugging. An empty `envoy_*` query
is a **collection defect**, never a health signal: check
`up{job="cilium-envoy"}` and vmagent `/targets`, then the four scrape layers of
`scrape-contract.md` §1.
