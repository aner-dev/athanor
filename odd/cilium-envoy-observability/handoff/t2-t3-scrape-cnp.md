# Handoff T2+T3 — the scrape target and the egress lane

Date: 2026-11-11. Route: inline (parent), lane `disposable-full` (the diff edits a CCNP).

## T2 — `scrape-envoy.yaml`

New `VMServiceScrape` in `kube-system` selecting `k8s-app: cilium-envoy`, port `envoy-metrics`,
path `/metrics`, 30 s, plus the same relabel shape as `scrape-operator.yaml` (`job=cilium-envoy`,
`instance` from the pod name). Two deliberate choices:

- **Selector is `k8s-app`, not `io.cilium/app`.** Measured from the live Service selector
  (`{"k8s-app":"cilium-envoy"}`); `scrape-hubble.yaml` records the selector mistake that left it
  with zero targets, so this one is written against the measured value.
- **`metricRelabelConfigs` keeps a named family** (`envoy_cluster_upstream_{cx_none_healthy,
  cx_connect_fail,cx_total,rq_5xx,rq_timeout,rq_total}`, `envoy_server_{uptime,memory_allocated}`,
  `envoy_http_downstream_rq_xx`) instead of ingesting all ~700 Envoy series per cluster. The
  keep-list is exactly what the rules read plus the two liveness series; dropping the rest keeps
  this from becoming the largest tenant in VMSingle.

Registered in `base/observability/kustomization.yaml` next to `scrape-agent.yaml`.

## T3 — the egress lane

`ccnp-infra-observability-baseline.yaml` lane **3b (Host Control-Plane Scrapes)** gains
`port: "9964"` with the reason inline, next to agent `:9962`, operator `:9963` and hubble `:9965`.
That lane is `toEntities: [host, remote-node]` — the same lane the other Cilium metrics already
ride — so this adds one port to an existing allowlist rather than opening a new peer class. No
namespace label, no new lane, no widening.

## Checks

- `scripts/validate-kustomize.sh infrastructure/controllers/core/networking/cilium infrastructure`
  → `PASS: 110 | FAIL: 0 | SKIP (empty): 4`.
- `scripts/validate-kubeconform.sh infrastructure/controllers/core/networking/cilium infrastructure`
  → `1425 resources, Valid: 1225, Invalid: 0, Errors: 0, Skipped: 200`;
  `PASS: 110 overlays | SKIP (build): 1 | SKIP (empty): 3`.

## Deliberately not claimed

The scrape is proven to *render and validate*. Whether vmagent actually receives series is a
post-merge fact: it needs Flux to reconcile the scrape object and the CCNP, then
`count(envoy_cluster_upstream_cx_total) > 0` in VictoriaMetrics with the same positive control used
to prove the gap. That is the acceptance check for T6, and it cannot be claimed from a worktree.
