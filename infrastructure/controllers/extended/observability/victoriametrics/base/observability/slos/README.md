# SLO specs (Sloth) — portfolio-site availability

This directory holds the Sloth SLO **specs**. The specs are the source of
truth; the VMRule that vmalert loads is **generated** and committed at
`../rules/slo-portfolio-site.yaml` (wired into `../kustomization.yaml`).

## Generate

```bash
./scripts/slo-generate.sh
```

This runs `sloth generate` (Sloth v0.16.0, via `mise exec -- sloth`) for
every spec in this directory with the lane labels
`athanor.io/rule=true` and `alertgroup=observability`, then post-processes
the output into a VMRule with `yq`.

## Why the CLI generator, not the Sloth operator/controller (S3)

The controller is additive — it never deletes orphaned rules — and would add
a second operator to the cluster for no benefit. `sloth generate` in GitOps
produces a versioned, reviewable VMRule with no runtime component.

The only k8s transform plugin built into Sloth v0.16.0 emits a PrometheusRule
and cannot emit a VMRule, so the `PrometheusRule` → `VMRule`
(`operator.victoriametrics.com/v1beta1`) conversion is a deterministic `yq`
post-processing step inside the script, not a plugin.

The spec's plugin chain runs the `validate_victoria_metrics` plugin first
with `overridePrevious: true`, replacing the default PromQL validator so
that queries invalid in MetricsQL fail generation instead of shipping.

## Drift check

```bash
./scripts/slo-generate.sh --check
```

Regenerates to a temp file and diffs against the committed VMRule, exiting
non-zero on drift. Run it before committing any spec change. (No CI gate is
wired for this; the check is manual.)
