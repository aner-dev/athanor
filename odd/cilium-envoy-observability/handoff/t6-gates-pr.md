# Handoff T6 — gates, PR and the post-merge acceptance

Date: 2026-11-11. Route: inline (parent), lane `disposable-full`. PR **#381**, merged as `27c68db8`.

## Pre-merge gates (observed, not asserted)

- `validate-kustomize.sh infrastructure/controllers/core/networking/cilium infrastructure` → `PASS: 110 |
  FAIL: 0 | SKIP (empty): 4`.
- `validate-kubeconform.sh` → `1433 resources, Valid: 1233, Invalid: 0, Errors: 0, Skipped: 200`
  (1425/1225 before the rule file was registered — the delta is the proof the new object entered the bundle).
- `check-vmrules.sh` → 125 rules / 32 files / 52 required inventory jobs, 0 NEW, 0 stale.
- `check-scrape-labels.sh` → PASS.
- `check-base-integrity.sh --base forgejo/main --all` → ancestry PASS, tree-drift PASS.
- `check-odd-plan.sh` → PASS.

## Post-merge acceptance (the part no worktree can claim)

Measured after `27c68db8` landed, in this order:

1. `VMServiceScrape/cilium-envoy-scrape` and `VMRule/cilium-envoy-upstream-alerts` reconciled within
   **15 s** (Flux was still converging layers when first checked; the objects appeared without
   intervention).
2. `count(envoy_cluster_upstream_cx_total)` went **0 → 25 series** ~60 s later — the keep-list, not all
   ~700 Envoy series.
3. `up{job="cilium-envoy"}` = **1** (`instance=cilium-envoy-b2259`, `endpoint=envoy-metrics`,
   `service=cilium-envoy`).
4. vmalert `/api/v1/rules`: group `cilium.envoy.upstream.rules`, **4 rules, `health: ok`,
   `state: inactive`**, interval 30 s; the previously dormant `cilium.envoy.rules` group
   (`CiliumEnvoy5xxRateHigh`) evaluates too.
5. Nothing has fired. That is honest but incomplete: with no sustained fault since the merge, the
   `> 0.005` rate thresholds remain calibrated by reasoning. The first live firing is the calibration,
   and it has not happened.

## Two empty readings discarded before they became conclusions

- `/api/v1/rules` queried against **vmsingle** (which does not serve rules) → empty. The rules API lives
  on **vmalert** (`vmalert-central-vmalert:8080`).
- `port-forward … 8080:8080` bound to an occupied local port and served a **SearXNG** page (HTML, 404 on
  `/health`). Re-run on `18080` returned the real API. Non-default local port + verify the payload is
  what you asked for.

## Documentation follow-up

PR **#382** (`43a8777d`) corrects the three artifacts that still said the gap was open.
