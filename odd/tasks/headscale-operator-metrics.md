# ODD follow-up: headscale-operator controller metrics (:8443)

**Parent:** `odd/tasks/headscale-operator-placement.md` (this PR ships only
move + policy + lane; metrics explicitly out per 2026-10-14 review).
**Upstream:** `infradohq/headscale-operator#133` (dead metrics `:8443` —
chart renders the `*-metrics` Service but nothing listens).
**Route:** delegated-direct when authorized (single bounded writer for
`helm-release.yaml` + scrape object + CNP lane). No live mutation without
the user present.

## Problem

- Chart `0.5.1` (= operator `v0.6.1`) renders a `*-metrics` Service on
  `:8443`, but `cmd/main.go` defaults `--metrics-bind-address` to `"0"`
  (disabled) and the chart's default `args:` (`--leader-elect
  --health-probe-bind-address=:8081`) never sets it.
- Live 2026-10-14: port-forward dials inside the pod netns → connection
  refused. Both READMEs document metrics as on-by-default (upstream bug).
- `metrics.enabled: true` only renders the port + Service; no listener.

## Enable path (own track — chart-values behavior change)

1. HR `values.args` re-declares the full flag list plus the metrics bind
   (`values.args` replaces chart defaults — keep all three):
   - `--leader-elect`
   - `--health-probe-bind-address=:8081`
   - `--metrics-bind-address=:8443`
2. Keep upstream secure serving (HTTPS + authn/authz); the scrape side
   needs RBAC + bearer token, or set `--metrics-secure=false` (decision
   with tradeoffs at execution time).
3. Add the `VMServiceScrape` (or `ServiceScrape` per `workload-decision-review`
   verdict at execution) ONLY after live verification post-merge (rule: no
   endpoint proof, no scrape) — `kubectl port-forward` + curl the endpoint,
   then wire the CNP scrape lane.
4. Evaluate upstream `grafana/` dashboards in the same track.

## Acceptance

- `:8443` listens live inside the pod netns; scrape object Ready; metrics
  flow to VictoriaMetrics.
- Scoped `kustomize build` + `check-namespaces` PASS; no new global failures.
- Upstream issue #133 updated with the outcome (fixed here vs still upstream).

## Out of scope

- Chart version bump (tested-pair doctrine, separate track).
- Grafana dashboard import beyond evaluation.
- Resource tuning from Step 0 restarts findings.
