# Audit checklist — per pillar, five stages

One row per pillar. Each cell needs a by-effect check via
`observability-query` (query + result shape), never a manifest cite alone.

## Metrics (vmsingle via vmagent/OTel)

| Stage | Question | By-effect check |
|---|---|---|
| Emit | Does the app expose `/metrics` (or OTLP)? | `curl` the port-path from a CNP-safe client; expect 200 + metric lines |
| Collect | Is it scraped (VMServiceScrape/VMProbe) or pushed (OTLP exporter)? | `up{job="<job>"}` returns 1 in vmsingle |
| Parse | Are labels useful (`job`, `instance`, namespace)? | `count by (job)({job="<job>"})` grouped correctly, cardinality sane |
| Alert | Do rules cover failure (VMRule)? | `ALERTS{alertname=~"<app>.*"}` exists, or documented absence |
| Dashboard | Does Grafana render it? | Panel query returns series through the `VictoriaMetrics` datasource |

## Logs (VictoriaLogs via OTel/filelog)

| Stage | Question | By-effect check |
|---|---|---|
| Emit | Does the app log to stdout/file? | Pod logs visible (`kubectl logs`) |
| Collect | Filelog/DaemonSet or OTLP → VL insert path? | `* _time:5m <app-filter>` returns rows in VL |
| Parse | Stream fields / labels extractable? | `LogsQL` field query groups by app/level correctly |
| Alert | Log-based alerts (error burst)? | Rule exists or absence recorded |
| Dashboard | Grafana `VictoriaLogs` datasource shows it? | Same query via Grafana returns rows |

## Traces (VictoriaTraces via OTel sampler)

| Stage | Question | By-effect check |
|---|---|---|
| Emit | Is the binary instrumented (OTLP exporter/sampler)? | SDK/env config present AND spans arrive |
| Collect | OTLP → VT insert path (`/insert/opentelemetry/v1/traces`)? | Tempo/Jaeger query returns spans for the service |
| Parse | Service/operation names useful? | `service.name` groups correctly |
| Alert | Latency/error-rate rules? | Rule exists, N/A, or absence recorded |
| Dashboard | Grafana Tempo/Jaeger datasource renders it? | Trace view loads a sample trace |

## Verdicts

- `OK` — by-effect check passed.
- `GAP` — stage should exist but does not (needs owner + check to close).
- `N/A` — signal cannot/should not exist; reason in `na-catalog.md`.
- `UNKNOWN` — endpoint unproven or check could not run; name the blocker.
