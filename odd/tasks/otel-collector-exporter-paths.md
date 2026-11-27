# otel-collector-exporter-paths — repair the dead OTLP export legs

Found during the `pilot/ci-job-metrics` live L6 (after PR #342 merged): the CI sampler pushes OTLP correctly, the collector receives it, and **nothing reaches VMSingle**. The cause is not the pilot — every OTLP metric in the cluster has been dropped since the exporter was written.
Branch: `fix/otel-collector-exporter-paths` from `forgejo/main@f9c32d5c`. Worktree: `~/workspaces/homelab.fix-otel-collector-exporter-paths`.
TDD: n/a (no test runner for collector config). Verification is measurement-based against the live plane: scrape the collector's own counters before/after and query the backend for the series.
Delivery: single PR (one file, one leg repaired, two legs documented).

## Specs

- S1 (user decision, verbatim option label): "Arreglar exporter + auditar logs y traces" — repair the metrics exporter, audit the logs and traces exporters for the same defect.
- S2 (measured defect, 2026-11-09): the `otlphttp` exporter **appends** the signal path (`/v1/metrics`, `/v1/logs`, `/v1/traces`) to `endpoint`. The repo wrote the FULL ingest path as `endpoint`, so the two were concatenated:
  - metrics: `…:8428/opentelemetry/api/v1/push` + `/v1/metrics` → `…/push/v1/metrics` → VMSingle: `unsupported path requested`
  - logs: `…:9428/insert/opentelemetry/v1/logs` + `/v1/logs` → `unsupported path requested` (and the host is wrong: repo has `victorialogs-victoria-logs-single-server`, the live headless Service is `victorialogs-victorialogs-victoria-logs-single-server`)
  - traces: `…:10428/insert/opentelemetry/v1/traces` + `/v1/traces` → `unsupported path requested`
  - Collector counters at the time: `otelcol_receiver_accepted_metric_points` 580,050 · `otelcol_exporter_sent_metric_points` **0** · `otelcol_exporter_send_failed_metric_points` **564,364**.
  - Path probes (port-forward, curl): VMSingle accepts `/opentelemetry/v1/metrics` (400 = encoding only, i.e. path valid) and rejects the concatenated one; VictoriaLogs accepts only `/insert/opentelemetry/v1/logs`; VictoriaTraces only `/insert/opentelemetry/v1/traces`.
- S3 (scope boundary): this PR repairs the **metrics** leg only. It is the one that blocks the CI pilot and whose effect is measurable immediately (counters flip, real series appear, the `ForgejoCiSamplerSilent` alert stops being permanent). Enabling the logs and traces legs floods VictoriaLogs/VictoriaTraces with data that has never flowed, which is a change window of its own — the exact fix is recorded in the Log instead.
- S4 (fix form): set `endpoint` to the common prefix so the exporter's own suffix produces the measured-good path (metrics: `…:8428/opentelemetry`). No new exporter options, no guessed flags — the resolved path is one that was probed live.

## Tasks

- [ ] T1 (route: direct-inline): tracker + branch. Commit: this commit.
- [x] T2 (route: direct-inline): `otlphttp/vmsingle` endpoint → `…:8428/opentelemetry`, with a comment stating the append rule and the measurement that proved it. Commit: this commit.
- [x] T3: validate — kustomize build + kubeconform green; `helm template` of chart 0.177.0 (the pinned version, from the local cache) renders the collector config with `otlp_http/vmsingle: endpoint …:8428/opentelemetry` and no `/api/v1/push` leftover. Commit: this commit.
- [x] T4: post-merge live verification — reconcile, then counters (`sent` > 0, `failed` stops climbing) and the CI series (`forgejo_ci_job_cpu_cores`, heartbeat) actually queryable in VMSingle; dashboard panels non-empty; `ForgejoCiSamplerSilent` back to inactive. Commit: this commit (evidence in Log L4).

## Log

- L1 (2026-11-09, request verbatim, option chosen): "Arreglar exporter + auditar logs y traces" — answer to the L6 finding that VMSingle had 0 series while the sampler logged a successful push.
- L2 (2026-11-09, audit result for the two legs left out of scope): both are broken by the same append rule. Logs needs two edits — endpoint to `http://victorialogs-victorialogs-victoria-logs-single-server.victorialogs.svc.cluster.local:9428/insert/opentelemetry` (prefix + corrected Service host; the repo host does not exist) — and traces needs `http://victoriatraces.victoriatraces.svc.cluster.local:10428/insert/opentelemetry`. Both resolved paths were probed live and answer. Not applied here: turning them on changes how much telemetry the cluster stores (VL/VT have never received OTLP data), which is its own decision with retention and volume consequences.
- L3 (2026-11-09, offline validation): `kustomize build apps/observability/otel-collector/production` green; kubeconform strict over the built manifest = 7 resources, 0 invalid; `helm template` with the pinned chart 0.177.0 renders the agent config ConfigMap (`relay`) with `otlp_http/vmsingle: endpoint http://vmsingle-…:8428/opentelemetry` and zero occurrences of `/opentelemetry/api/v1/push`. Note the chart normalizes the component id to `otlp_http/vmsingle`, which is exactly the label the live exporter counters already carry — so the counter I measure against post-merge is the same series. Semantic validity of the collector config (whether the collector accepts the resolved path at runtime) is only provable live: an invalid config crashloops the DaemonSet immediately, which is the loud failure mode this change relies on rather than guessing.
- L4 (2026-11-09, T4 post-merge proof, measured after #352 merged): exporter counters `sent` +7574/5m (> 0, was 0 at diagnosis), `send_failed` +0/5m (flat, was 564,364 cumulative); `forgejo_ci_job_cpu_cores` 13 series queryable in VMSingle alongside heartbeat; `ForgejoCiSamplerSilent` inactive (heartbeat present, `absent()` empty, no ALERTS series). The metrics leg is repaired end to end. Logs/traces legs stay off-scope per L2 (retention/volume decision, unchanged).
