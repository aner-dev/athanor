---
name: grafana-screenshots
description: "Trigger: screenshot grafana, dashboard PNG para portfolio, docs/media dashboard, kiosk grafana."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

# Grafana Screenshots (portfolio media, CLI only)

## Activation Contract

Use when dashboard PNGs are needed for portfolio-site or docs. Screenshots
render provisioned dashboards (skill `grafana-dashboards` owns their
existence); this skill owns capture only. Deployed workloads first — pending
ones (jellyfin, navidrome, simplex-chat, …) wait for their own rollout.

## Hard Rules

- Prove data before capture: the panel signal must return series in VMSingle
  (`count(<metric>) > 0` via port-forward + `/api/v1/query`). Never screenshot
  a known-empty dashboard (`llm_usage_*` == 0 on 2026-10-30: host-side, stays empty).
- Capture by stable `uid` in kiosk mode (`/d/<uid>/…?kiosk`), pinned time range.
- Auth via Grafana service-account token (appendix A5 gap: no pattern recorded
  yet — whoever needs it first records it in `references/`). Never print the
  token or admin password; pipe credentials, never echo.
- Output to `docs/media/`, link from the guide/README that ordered them
  (`docs/guides/observability-stack.md` "Next step" owns the SLO set).

## Decision Gates

| Need | Action |
| --- | --- |
| Which dashboard | Lowest UID with live data first (`slo-portfolio-site`: probe 46 + SLO 1 series verified) |
| Renderer | See `references/render-pipeline.md`, cheapest available that runs headless here |
| Freshness | Mark pre/post soak verdict (VT verdict 2026-11-02) in the caption, not the pixels |

## Execution Steps

1. Pick UID, verify its signals return series (port-forward VMSingle, exact panel exprs).
2. Render per `references/render-pipeline.md`; save PNG to `docs/media/<uid>-<date>.png`.
3. Link the image from the ordering doc with date + verdict state.
4. Record renderer choice + auth vehicle back into `references/` (first-pattern duty).

## Output Contract

Return: UID + time range + PNG path, series-count evidence per panel signal,
renderer used, doc link added, any auth-vehicle pattern recorded.

## References

- `references/render-pipeline.md` — renderer options and the SA-token gap.
