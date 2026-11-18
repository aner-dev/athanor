# House endpoints — query reachability (T1 manifest-level, T4 promotes)

Status legend: `manifest-only` = FQDN/port converge across manifests
(Grafana datasource ↔ OTel exporter ↔ CNP) but NOT yet proven by a live
query this session. `proven-live` = a T4-style curl answered (health 200 +
  data query HTTP 200, even with 0 rows/`[]` — endpoint responds; data
  absence is pipeline state, not endpoint fiction)

All secret refs are NAMES only (house hygiene). Live `Secret` `.data`,
SOPS payloads, and token values are never printed or stored here.

## Metrics — vmsingle (via VMAgent scrape + OTel push)

- Env: `$VM_METRICS_URL`
- Manifest value: `http://vmsingle-athanor-metrics-db.victoriametrics.svc.cluster.local:8428`
- Status: `proven-live 2026-11-07` (port-forward svc → `up{job="headscale"}`
  returned 2 series; endpoint answers. Converges: Grafana `VictoriaMetrics`
  datasource `apps/observability/grafana/base/helm-release.yaml`, OTel exporter
  `otlphttp/vmsingle …:8428/opentelemetry/api/v1/push`, CNP
  `infrastructure/controllers/extended/observability/victoriametrics/base/networking/cnp.yaml` allows grafana→8428/8429 + otel→8428).
- Container listens ONLY on 8429; svc 8428 is alias→8429 (CNP evaluates
  post-NAT: allow both 8428+8429 or query 8429 directly).
- CNP-safe clients: `grafana` ns pods (Grafana datasource path), any
  `victoriametrics` ns pod (intra-mesh), OTel collector (push only).
- Gateway: `https://vmui.athanor.local` → `vmsingle-athanor-metrics-db:8428`
  (`route-http.yaml` `vmui-http`); client arrives as `ingress` identity
  (CNP `fromEntities: ingress` lane).
- Auth: in-cluster none; `VMUser/grafana-reader` (ns `grafana`,
  `tokenRef grafana-metrics/token`) scopes Grafana paths
  (`/api/v1/query`, `/query_range`, `/label/*`, `/metadata`).
- Scrape path: `VMAgent/vmagent` (`vmagent-metrics-collector.yaml`)
  selects `athanor.io/scrape-target=service`; svc `vmagent-vmagent:8429`
  gateway `https://vmagent.athanor.local`.

## Logs — VictoriaLogs

- Env: `$VM_LOGS_URL`
- Manifest value: `http://victorialogs-victorialogs-victoria-logs-single-server.victorialogs.svc.cluster.local:9428`
- Status: `proven-live 2026-11-07` (port-forward svc → `/health` 200,
  `stats_query * _time:1h | stats count()` 200 with 0 rows — endpoint answers,
  pipeline moves nothing. Converges: Grafana `VictoriaLogs` datasource
  same doubled FQDN (single-prefix NXDOMAIN live, see values comment).
  DIVERGENCE (pipeline, not query): OTel exporter `otlphttp/victorialogs`
  still points at the single-prefix name (`apps/observability/otel-collector/base/helm-release.yaml`)
  — NXDOMAIN against the live doubled Service; fix belongs to `observability`
  triage, not to this skill).
- CNP-safe clients: `grafana` ns (`grafana-cnp` egress → `victorialogs:9428`),
  `victorialogs` ns intra-mesh, OTel collector (push).
- Auth: in-cluster none (URL only).

## Traces — VictoriaTraces

- Env: `$VM_TRACES_URL`
- Manifest values: Jaeger `http://victoriatraces.victoriatraces.svc.cluster.local:10428/select/jaeger`,
  Tempo `http://victoriatraces.victoriatraces.svc.cluster.local:10428/select/tempo`
  (both from Grafana datasources `VictoriaTraces-Jaeger`/`-Tempo`).
- Status: `proven-live 2026-11-07` (port-forward svc →
  `/select/jaeger/api/services` 200 with `[]` — endpoint answers, zero
  instrumented services. Converges with OTel exporter
  `otlphttp/victoriatraces …:10428/insert/opentelemetry/v1/traces`).
- CNP-safe clients: `grafana` ns (egress → `victoriatraces:10428`),
  `victoriatraces` ns intra-mesh, OTel collector (push).
- Auth: in-cluster none (URL only).

## Alerts — vmalert + VMAlertmanager

- Env: `$VM_ALERTMANAGER_URL`
- Manifest value: `vmalertmanager-vmalertmanager` (ns `victoriametrics`), port `9093`
  (`alerts-engine-vmalert.yaml:58`; engine `VMAlert/central-vmalert` (`alerts-engine-vmalert.yaml`);
  routing `VMAlertmanagerConfig/ntfy-channel-routing` (webhook auth ref
  `ntfy-webhook-auth`, lane → `ntfy:8080`).
- Status: `proven-live 2026-11-07` (port-forward svc → `/api/v2/alerts`
  returned firing alerts incl. `VictoriaTracesDown`. Endpoint answers).
- Rules live in `observability/rules/` (`victoriametrics-self-rule`,
  `heartbeat-watchdog-rule`, `plane-coverage-rule`,
  `platform-substrate-rule`, `slo-portfolio-site`, `llm-usage-rules`,
  `synthetic-probe-rule`): query via vmalert API, firing state via AM.
- CNP-safe clients: `victoriametrics` ns intra-mesh; `vmagent` scrapes
  `vmalert:8080` + `vmalertmanager:9093` (cnp-vmagent-scraper lanes 5).

## Collector — OTel (push paths, not query)

- OTLP ingress svc `otel-collector-agents` (ns `otel-collector`):
  gRPC `:4317`, HTTP `:4318` (`svc-agents.yaml`); CNP admits 4317/4318.
- Pipelines (`helm-release.yaml`): metrics→`otlphttp/vmsingle`,
  logs→`otlphttp/victorialogs`, traces→`otlphttp/victoriatraces`
  (endpoints above). Collector health `:13133`, self-scrape
  `apps/observability/otel-collector/base/observability/scrape-pod.yaml`.

## Grafana (render path, not a backend)

- Svc `grafana-grafana:80` (ns `grafana`), gateway
  `https://grafana.athanor.local` (`route-http.yaml grafana-http`).
- Datasources provisioned from values (URL only, no secrets):
  `VictoriaMetrics` (default), `VictoriaLogs` (plugin
  `victoriametrics-logs-datasource`), `VictoriaTraces-Jaeger`,
  `VictoriaTraces-Tempo`. Seed dashboards: `vm-seed-overview`,
  `llm-usage`, `slo-portfolio-site`.

## How T4 promotes an entry

From a CNP-safe client (or `kubectl port-forward` to the svc):
`curl -q --config "$VM_CURL_CONFIG"` the health + one data query per
backend (see `api-reference.md`); on the endpoint answering (both HTTP 200,
  even with 0 rows/`[]`), flip the
entry to `proven-live YYYY-MM-DD <client>` in this file.
