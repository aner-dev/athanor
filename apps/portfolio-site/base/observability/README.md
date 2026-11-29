# T5 observability evidence — portfolio-site (internal)

Internal operational record for `odd/tasks/portfolio-site.md` T5. Not site
content: it names live metric series and is never published (S5).

## What exists today (verified 2026-11-29 against the live cluster)

- The blackbox series backing the product SLO is live:
  `probe_success{job="blackbox-global-http-2xx",instance=~".*portfolio.*"}`
  returned one sample with value `1` (in-cluster HTTP probe to the Service).
- The generated Sloth VMRule is live (`kubectl -n victoriametrics get vmrule
  slo-portfolio-site` → `operational`, 30d). No Sloth operator runs in the
  cluster: `scripts/slo-generate.sh` generates the VMRule from the Sloth spec.
- All 14 `slo:*` series are present in VMSingle, including
  `slo:sli_error:ratio_rate5m` (`0` now) and
  `slo:period_error_budget_remaining:ratio` (`-180.97` now). All five Grafana
  panel expressions in the provisioned `slo-portfolio-site` dashboard returned
  one series each when queried through VMSingle.
- The 30d history is honest and ugly: probe success averaged `0.0903` over the
  window, with a continuous zero run from 2026-10-30T18:20Z to
  2026-11-26T19:05Z. The 99.5% target is an objective, not a claim about the
  last 30 days. Current fast burn is `0`; the period burn is far above `1`
  because the window still contains that outage.
- The SWS `/metrics` scrape does NOT work: the pinned static-web-server has
  `SERVER_METRICS` default false, so `/metrics` is a 404 page and
  `up{job="portfolio-site"}` is `0`. This is a scrape-configuration gap, not a
  site outage. Enabling `SERVER_METRICS=true` in
  `apps/portfolio-site/base/helm-release.yaml` is the minimal fix; that file
  was outside T5's allowed edit surfaces, so the gap is recorded, not patched.

## Deliberate alert test (replay, no live mutation)

Nothing was scaled, deleted or failed over; the public site stayed up. The
test replays the committed alert expressions against real recorded telemetry at
a time when the probe was down.

1. Pick a timestamp inside the recorded outage where a sample exists:
   `2026-11-25T19:05:00Z` (epoch `1795633500`), `probe_success = 0`.
2. Read the expressions straight from the generated VMRule (do not retype
   them):

   ```bash
   yq -r '.spec.groups[] | select(.name=="sloth-slo-alerts-portfolio-site-availability") | .rules[] | select(.alert=="PortfolioSiteAvailabilityPage") | .expr' \
     infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/slo-portfolio-site.yaml
   ```

3. Evaluate at that time through VMSingle (port-forward `18428:8429`):

   ```bash
   curl -sG 'http://127.0.0.1:18428/api/v1/query' \
     --data-urlencode "query=$EXPR" --data-urlencode "time=1795633500"
   ```

Observed result: both `PortfolioSiteAvailabilityPage` and
`PortfolioSiteAvailabilityTicket` returned a non-empty vector with value `1`
and labels `sloth_service="portfolio-site"`, `sloth_slo="availability"`;
`slo:sli_error:ratio_rate5m` and `ratio_rate1h` were both `1` at that instant.
The vmalert `/api/v1/alerts` list has no portfolio alert now (the site
recovered), which confirms the firing was tied to the failure window and not
to a stuck alert.

Limit of this test: it proves the expression and recording chain fire on real
failure data. It does not prove notification transport (vmalertmanager → ntfy);
that remains an explicit gap until a real incident or an authorized,
time-boxed live failure is exercised.

## Where things are owned

- SLI/target/objective spec:
  `infrastructure/controllers/extended/observability/victoriametrics/base/observability/slos/portfolio-site-availability.yaml`
- Generated VMRule (do not hand-edit):
  `infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/slo-portfolio-site.yaml`
- Grafana dashboard: `apps/observability/grafana/base/helm-release.yaml`
  (dashboard uid `slo-portfolio-site`)
- Public-facing statement: `docs/portfolio/slo-portfolio-site.md`
- Operational policy/runbook: `docs/conventions/slo-policy.md` and
  `docs/guides/slo-portfolio-availability-runbook.md`
