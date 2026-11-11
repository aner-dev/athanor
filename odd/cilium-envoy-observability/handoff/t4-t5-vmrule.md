# Handoff T4+T5 — the rules, the README, and the guard that makes them honest

Date: 2026-11-11. Route: delegated writer (VMRule + README) with a parent-added guard.

## T4 — `alerts-rules/envoy-upstream-rules.yaml`

`VMRule/cilium-envoy-upstream-alerts`, group `cilium.envoy.upstream.rules`, four alerts:

| Alert | Expr | Window / for | Why that threshold |
|---|---|---|---|
| `CiliumGatewayUpstreamNoneHealthy` | `rate(envoy_cluster_upstream_cx_none_healthy[3m]) > 0` | 3m / 5m | A refusal is never normal, so the tolerance is zero and the rollout-noise protection lives in window-vs-`for`: a ~60 s EDS settling burst leaves the 3m window before the 5m pending timer completes |
| `CiliumGatewayUpstream5xxRateHigh` | `rate(envoy_cluster_upstream_rq_5xx[3m]) > 0.005` | 3m / 5m | ≈2 failing requests per window, ~4 before paging: one bad probe decays out, a backend that keeps erroring does not |
| `CiliumGatewayUpstreamConnectFail` | `rate(envoy_cluster_upstream_cx_connect_fail[3m]) > 0.005` | 3m / 5m | Same number for the same reason; the 2026-02-11... (the 2026-11-02 TIL records this alert as the one that never existed) |
| `CiliumEnvoyScrapeDown` | `up{job="cilium-envoy"} == 0 or absent(...)` | — / 10m | **Parent addition.** Without it the collection defect that started this feature is silent again: no `up` series means no `envoy_*` series, and an unevaluable rule looks identical to a healthy Gateway |

Cluster scope is `envoy_cluster_name=~"ingress-cluster(-tls)?|.*/cilium-gateway-.*"` (Gateway path only;
egress/policy clusters excluded).

Routing was **matched, not invented**: group label `alertgroup: networking` + `severity: warning` hits
route 2 of `alerts-manager-ntfy.yaml` → `ntfy-system` → `athanor-system?priority=3`. `severity: critical`
would be captured by route 1 first and divert to `athanor-critical`, which is a routing decision, not a
label tweak.

## T5 — `base/observability/README.md`

42 lines: which components are scraped and through which object kind, what each rule means for the
human, and the lesson — `count(envoy_cluster_upstream_cx_total)` returned 0 against a positive control
of 8 `cilium_agent_*` series, so an empty `envoy_*` panel was being read as health. An empty result is
a collection defect.

## The guard (parent, closes the writer's finding)

- `tests/observability/expected-targets.yaml`: new `cilium-envoy` entry, `required: true`, `target:
  serviceScrape/kube-system/cilium-envoy-scrape`, notes naming the trap (`k8s-app`, not
  `io.cilium/app`).
- `tests/observability/unknown-allowlist.yaml`: `kube-system-cilium-envoy-scrape` with the live
  binding verification (selector + `envoy-metrics:9964`), so the UNKNOWN is proven debt, not blindness.
- `kustomization.yaml`: the rule file is registered, so L2/L3 actually render it.

## Gates

- `check-vmrules.sh` → 125 rules / 32 files / **52 required inventory jobs** (was 51: the envoy entry
  registered), 0 NEW, 0 stale.
- `check-scrape-labels.sh` → PASS (15 UNKNOWN, chart-convention debt, not counted as OK).
- `validate-kustomize.sh` → `PASS: 110 | FAIL: 0`.
- `validate-kubeconform.sh` → `1433 resources, Valid: 1233, Invalid: 0, Errors: 0, Skipped: 200`
  (up from 1425/1225 before registration, i.e. the new rule object is inside the bundle).

## Decisions a reviewer must not "fix"

`severity: warning` is load-bearing for `athanor-system`. The deliberately accepted blind spot: a
~1 min self-healing `none_healthy` recurrence does not page (it stays readable in the series); only
≥5 min of continuous refusals does. Rate thresholds are reasoned from incident counts and probe
cadence, not from measured rates — the first live firing is the calibration.
