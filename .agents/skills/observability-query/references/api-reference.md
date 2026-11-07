# API reference — adapted constructs with house examples

Adapted from upstream `VictoriaMetrics/skills`
`plugins/query/skills/*/references/api-reference.md` (Apache-2.0). Auth
and base URLs follow the upstream shape (`$VM_*_URL` +
`curl -q --config "$VM_CURL_CONFIG"`); paths and examples are house-local.
House rule: one backend per env var, with two named exceptions: vmalert
rules via `$VM_METRICS_URL` (below) and the upstream AM-down fallback.

## Metrics — MetricsQL on vmsingle (`$VM_METRICS_URL`)

Instant: `GET $VM_METRICS_URL/api/v1/query?query=<expr>`

```bash
curl -q --config "${VM_CURL_CONFIG:-/dev/null}" -G \
  "$VM_METRICS_URL/api/v1/query" \
  --data-urlencode 'query=up{job="headscale"}'
```

Range: `GET $VM_METRICS_URL/api/v1/query_range?query=<expr>&start=<RFC3339>&end=<RFC3339>&step=1m`

```bash
curl -q --config "${VM_CURL_CONFIG:-/dev/null}" -G \
  "$VM_METRICS_URL/api/v1/query_range" \
  --data-urlencode 'query=sum(increase(llm_usage_spend_usd_total[24h]))' \
  --data-urlencode "start=$(date -u -d '24 hours ago' +%FT%TZ)" \
  --data-urlencode "end=$(date -u +%FT%TZ)" \
  --data-urlencode 'step=5m'
```

Discovery: `/api/v1/label/__name__/values`, `/api/v1/label/<name>/values`,
`/api/v1/series?match[]=<selector>`, `/api/v1/metadata`.

House starters: `up{job="headscale"}` (T4Workshop: expect 1),
`probe_success{job="blackbox-global-http-2xx"}`,
`slo:current_burn_rate:ratio{sloth_service="portfolio-site"}`.

## Logs — LogsQL on VictoriaLogs (`$VM_LOGS_URL`)

Select: `GET/POST $VM_LOGS_URL/select/logsql/query?query=<LogsQL>` — ALWAYS pass a `_time:` filter or `start`/`end`: omitting it scans ALL stored data (extremely expensive, upstream `victorialogs-query`).

```bash
curl -q --config "${VM_CURL_CONFIG:-/dev/null}" -G \
  "$VM_LOGS_URL/select/logsql/query" \
  --data-urlencode 'query=* _time:5m headscale'
```

Stats/facets: `.../select/logsql/stats_query`, `.../select/logsql/facets_query`,
field values: `.../select/logsql/field_values?field=<name>&query=<LogsQL>`,
hits: `.../select/logsql/hits?query=<LogsQL>`.

House starters: `* _time:5m headscale`, `level:error _time:1h`,
`_time:5m | stats count() by (_stream)`.

## Traces — Jaeger API on VictoriaTraces (`$VM_TRACES_URL`)

Base is the Jaeger path: `$VM_TRACES_URL=<jaeger-url>`
(`…/select/jaeger`). Services: `GET $VM_TRACES_URL/api/services`;
search: `GET $VM_TRACES_URL/api/traces?service=<svc>`; one trace:
`GET $VM_TRACES_URL/api/traces/<id>`.

```bash
curl -q --config "${VM_CURL_CONFIG:-/dev/null}" \
  "$VM_TRACES_URL/api/services"
curl -q --config "${VM_CURL_CONFIG:-/dev/null}" -G \
  "$VM_TRACES_URL/api/traces" \
  --data-urlencode 'service=headscale'
```

Tempo subset (`…/select/tempo`, house addition — no upstream equivalent): `/api/search?service.name=<svc>`.
Note: headscale ships no spans — expect `[]`/empty here (N/A, not error).

Search units (upstream `victoriatraces-query`): `start`/`end` = Unix microseconds, deps = milliseconds, `minDuration`/`maxDuration` = duration strings (e.g. `500ms`); 404 rides in the `errors` array; out-of-retention returns plain text. Never re-add `/select/jaeger` — it lives in the base URL.

## Alerts — vmalert + VMAlertmanager (`$VM_ALERTMANAGER_URL`)

Firing: `GET $VM_ALERTMANAGER_URL/api/v2/alerts`;
silences (read): `GET $VM_ALERTMANAGER_URL/api/v2/silences`.
Writing silences is HUMAN-GATED (see SKILL.md) — read shape only here.

```bash
curl -q --config "${VM_CURL_CONFIG:-/dev/null}" \
  "$VM_ALERTMANAGER_URL/api/v2/alerts" | jq '.[:5]'
```

vmalert rules/groups: `GET $VM_METRICS_URL/api/v1/rules`
(served by vmalert through the metrics path, not AM).

## Curl-config auth file (mode 0600)

```
# $VM_CURL_CONFIG — header "header \"Authorization: Bearer <ref>\""
# Local ClusterIP: leave VM_CURL_CONFIG unset (curl reads /dev/null).
# Remote/gateway: point at a 0600 file naming the house secret ref
# (name only, e.g. grafana-metrics/token); the VALUE never lives here.
```

House rule: `--config "${VM_CURL_CONFIG:-/dev/null}"` on every call so
local and remote share one shape.
