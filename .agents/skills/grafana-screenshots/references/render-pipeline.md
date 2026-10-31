# Render pipeline (options, cheapest first)

Goal: deterministic full-page PNG of `/d/<uid>?kiosk&from=…&to=…` without UI clicking.

## Option A — Grafana image-renderer (plugin/service, server-side)

Upstream's own renderer. Needs plugin install or remote renderer service +
world egress for plugin download (grafana-cnp lane 3 covers `:443`).
Pros: no browser harness, shareable URL即可. Cons: plugin CVE surface on a
single node; render API still needs auth.

## Option B — headless Chromium via port-forward (no ingress dependency)

`kubectl -N grafana port-forward svc/grafana-grafana 13000:80`, then Playwright
(`gdudau/grafana-screenshot`) or container `lausser/grapshot` (Playwright in a
box, dashboards.yml + output mount) against
`http://127.0.0.1:13000/d/<uid>/…?kiosk&from=now-30d&to=now`. Works today with
repo tooling; independent of Gateway/CNP. Defensive 60s hard-kill timer so no
Chromium dangles on the server.

## Auth gap (first-pattern duty, appendix A5)

No service-account-token pattern is recorded in-repo (chart provisions
datasources/dashboards, NOT identities). First capture that needs auth must
record the vehicle here: SA + role via Grafana API (`/api/serviceaccounts`,
`/api/serviceaccounts/<id>/tokens`), token piped from stdin into the render
call, never echoed, never committed. Admin credential stays ESO-managed
(`grafana-admin`); read names only.

## Current evidence (2026-10-30)

- Render-ready: `slo-portfolio-site` (probe_success 46 series, SLO 1 series).
- Empty by design: `llm-usage` (`llm_usage_*` count 0 — no host exporter).
- Seed: `vm-seed-overview` (`up` 84 series).
- Soak verdict 2026-11-02 decides VT Jaeger-primary vs Tempo-trial; caption
  screenshots accordingly until then.
