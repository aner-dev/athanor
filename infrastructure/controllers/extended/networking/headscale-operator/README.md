# headscale-operator

Headscale operator (upstream `infradohq/headscale-operator`, chart `0.5.1` =
operator `v0.6.1`) in its own namespace with its own policy. Every controller
owns its namespace and its policy; the previous `flux-system` placement was
convenience (inherited `flux-operator-cnp` privilege), not architecture.

## What this stack owns

- Namespace `headscale-operator` (`base/namespace.yaml`): zone `infra`,
  `metrics-scrape: true` (scrape ingress via `ccnp-metrics-target-ingress`).
  No `s3-client` — the controller writes no S3.
- HelmRelease `headscale-operator` (`targetNamespace: headscale-operator`,
  chart OCI `ghcr.io/infradohq/headscale-operator`, tag `0.5.1`). CRDs managed
  via `install/upgrade.crds: CreateReplace`. Chart version bumps follow the
  tested-pair doctrine (separate track).
- Dedicated policy `base/networking/cnp.yaml`: sole explicit lane is egress
  to Headscale gRPC `:50443`. Probes + kube API come from
  `ccnp-infra-controllers` (this namespace is in its In-list), scrapes from
  the observability baseline, DNS from the global CCNP — none duplicated here.

## Placement history

- Until 2026-10-14 the controller ran in `flux-system`
  (`targetNamespace: flux-system`). Moved by flipping `targetNamespace`;
  Flux reinstalled the chart in `headscale-operator` (controller downtime
  window — data plane unaffected, tailnet stays up). CRDs are kept on
  reinstall; `Headscale`/`HeadscaleUser` CRs live under `apps/headscale/`
  (separate Flux tree) and are re-adopted, not pruned.
- The `:50443` ingress lane pin in `apps/headscale/base/networking/cnp.yaml`
  tracks the controller namespace and ships with the move, never before.

## Metrics status (live 2026-10-14 + upstream 2026-10-14)

No scrape object on purpose: the chart renders a `*-metrics` Service on
`:8443`, but nothing listens (port-forward dials inside the pod netns:
connection refused). Root cause is upstream, not our wiring —
`cmd/main.go` defaults `--metrics-bind-address` to `"0"` (disabled) and the
chart's default `args:` (`--leader-elect --health-probe-bind-address=:8081`)
never sets it; `metrics.enabled: true` only renders the port + Service.
Enable path lives in the follow-up track
`odd/tasks/headscale-operator-metrics.md` (upstream issue
`infradohq/headscale-operator#133`): append `--metrics-bind-address=:8443`
to HR `values.args` (keep the other two flags), then add the
`VMServiceScrape`. Note upstream defaults to secure serving with
authn/authz, so the scrape needs either RBAC + bearer token or
`--metrics-secure=false`. Upstream also ships `grafana/`
dashboards worth evaluating in that track.
