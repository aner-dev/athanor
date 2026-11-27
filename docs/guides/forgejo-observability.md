# Forgejo observability — what it is, why it looks like this

How a ~10-second Gateway stall turned into series, alerts, and panels — and the
one-line label that stalled the Forgejo HelmRelease along the way. Written so a human
can re-derive every decision without prior session context.
Machine-precise companion (exact paths, verbatim evidence, copy-paste checks):
`docs/guides/forgejo-observability-agent.md`.

## The story in one paragraph

Forgejo sometimes refused connections for ~10 seconds with
`upstream connect error ... reset reason: connection timeout`, then healed on retry.
The app was always healthy; the telemetry was blind — nothing recorded which leg of the
path failed, and nothing paged because nothing fired. Two PRs fixed that: #410 gave the
stall a name (new Envoy timeout series, alerts, and dashboard panels, plus a fixed
scrape and probe for Forgejo itself), and #413 fixed the fix (#410's label briefly
wedged the HelmRelease, and the probe timeout learned to tell "blocked" apart from
"healthy"). Today a stall leaves a trace you can read, and silence means healthy.

## Concepts first (read this before the files)

- **Scrape vs probe.** A *scrape* asks the app "give me your numbers" (`up{job="forgejo"}=1`
  means the numbers flow). A *probe* asks from the outside "can a user reach you"
  (`probe_success{job="blackbox-forgejo"}=1` means yes, via the blackbox exporter through
  the Gateway path). You need both: the scrape can be green while the path is broken.
- **Why a 10s stall never pages.** Alerts use `rate[3m]` with `for: 5m`: a 10-second event
  is mathematically invisible to them, on purpose. Short events land in 1-minute
  *recording rules* and on the dashboard instead — queryable history, not pages.
  If the dashboard's timeout panels are empty *and* the heartbeat panel is alive,
  that means "no timeouts", not "broken telemetry".
- **Labels are policy here.** Cilium only lets the blackbox prober reach pods carrying
  `athanor.io/scrape-target`. No label, no probe packets — and a blocked probe looks
  exactly like a dead app unless you know to check the duration (~5s timeout vs milliseconds).
- **Selectors are forever.** A Deployment's `spec.selector.matchLabels` cannot change after
  creation. The Forgejo chart renders one values map (`deployment.labels`) into the selector,
  so that map can never carry a new label. The label is therefore injected *after* rendering,
  onto pod labels only, via a kustomize `postRenderers` patch. Same mold as Longhorn's.

## Component tour (what each piece answers)

| Piece | File | Question it answers |
|-------|------|---------------------|
| Scrape, plain HTTP | `apps/forgejo/base/observability/scrape-service.yaml` | Are Forgejo's own numbers flowing? (`up{job="forgejo"}`, `forgejo_*`) |
| Probe, content check | `apps/forgejo/base/observability/probe.yaml` | Can a user actually load Forgejo? (`probe_success`, `probe_duration_seconds`) |
| Pod enrollment | `apps/forgejo/base/helm-release.yaml` (`postRenderers`) | Is the prober *allowed* to reach the pod? (the label) |
| Timeout series | `infrastructure/controllers/core/networking/cilium/base/observability/scrapes/scrape-envoy.yaml` (keep-list) | Do we even *collect* the counters that name a stall? |
| Alerts + records | `infrastructure/controllers/core/networking/cilium/base/observability/alerts-rules/envoy-upstream-rules.yaml` | Who gets woken (5m+ events only), and where is the 1-minute history? |
| Dashboard | Grafana `gateway-envoy-upstream` (from `apps/observability/grafana/base/helm-release.yaml`) | What does the last 6h look like, per cluster? Panel exprs equal the rule exprs by construction. |

## Reading the dashboard like the author

1. Start at the **heartbeat** panel (`up{job="cilium-envoy"}`). Dead or empty → stop, every
   Envoy panel above it is blind; the `CiliumEnvoyScrapeDown` alert owns that case.
2. **Refused / 5xx / connect-fail / reply-timeout / connect-timeout**, in that order — each
   names a different guilty leg (no healthy endpoint → backend error → SYN never completed →
   connected but late → connect attempt timed out). An empty panel next to a live heartbeat
   is a clean bill of health for that leg.
3. **Timescale is 6h** deliberately: the ~1-minute incident class this was built for stays
   visible without zooming.

## The selector lesson (the expensive one)

#410 put the enrollment label in `deployment.labels`. Helm happily rendered it — into the
Deployment's *selector*. Kubernetes rejected the upgrade (immutable field), the HelmRelease
went `Stalled`, and the pod never got the label, so the brand-new probe timed out at 5s
proving nothing. The tell was `probe_duration_seconds` stuck at ~4.5–5.0s: the signature
of "blocked", not "slow". #413 moved the label to a post-render patch (pod labels only),
the selector stayed byte-identical, the upgrade went through (v21), and the probe dropped
to ~0.004s. Rule of thumb for this chart (17.3.2): **nothing new ever goes in
`deployment.labels`** — if a label must reach pods, it goes through `postRenderers`.

## Verify by hand (healthy looks like this)

In Grafana or `vmui`: `probe_success{job="blackbox-forgejo"}` is 1 and
`probe_duration_seconds{...}` is milliseconds; `up{job="forgejo"}` is 1;
`envoy_cluster_upstream_cx_connect_timeout` and `..._rq_time_bucket` return series;
Alertmanager shows no `*Timeout` alert firing. After any rollout, `up{...}` may be
briefly absent (discovery gap) — wait minutes and re-check before worrying.

## What's deliberately NOT here (explicit next steps, not oversights)

- A Gateway-hostname watcher, per-service SLOs, and a status-page vehicle (the T5 NEXT):
  they need an external vantage point / new deployment, i.e. a product decision, not a fix.
- The visual dashboard check itself (needs a human Grafana session).
- The same 5s/5s probe-timeout ambiguity in *other* probes repo-wide — only Forgejo's was fixed.
