# Fixes catalogue — the observability logs pipeline, 2026-11-26

One row per defect, with the PR that closed it and the proof. The chain was three PRs because each
fix revealed the next defect; every one of them answered `200` while storing nothing.

## Defects → fix → proof

| # | Defect | Found by | Fix | Proof |
|---|--------|----------|-----|-------|
| 1 | OTel collector exported to `victorialogs-victoria-logs-single-server.victorialogs.svc`, a Service that does not exist. The Service is `vlogs-server` (chart `fullnameOverride: vlogs`) and had been renamed ~22 h earlier. | `kubectl -n victorialogs get svc` vs the exporter line | #995 — endpoint host corrected against the live object | VictoriaLogs answered `200` with an empty body for every query; `vl_storage_rows` = 0 in all tiers |
| 2 | With the host fixed, the endpoint still carried the full ingest path. `otlphttp` **appends** `/v1/logs`, so the URL became `/insert/opentelemetry/v1/logs/v1/logs`. | `vl_http_requests_total`: **zero** insert requests on any path, only `/select/logsql/query` non-zero (from the diagnosis itself) | #998 — endpoint reduced to the prefix `/insert/opentelemetry`, exactly what the sibling `otlphttp/vmsingle` block already documents | same counter, still zero, which is what proved there was a third defect |
| 3 | The `file_log` receiver produced no records at all: the collector runs as `uid/gid 65532` and `/var/log/pods` is `drwxr-x--- root root`, so it could not traverse the directory. | `stat -c %A /var/log/pods` on the node plus the pod's `securityContext` | #1000 — `supplementalGroups: [0]`, `runAsNonRoot` kept; ADR-096 Amendment 2026-11-26 | two throwaway pods, same hostPath: without the group `TRAVERSE: denied`, with it a real `0.log` line. Post-merge: `vl_http_requests_total{path="/insert/opentelemetry/v1/logs"}` = **615**, `_time:1h | stats count()` = **65 812**, `namespace:simplex` = **35** |

## Same-lane defects that were not about logs

| # | Defect | Fix | Proof |
|---|--------|-----|-------|
| 4 | The two simplex probes were live and green but absent from `tests/observability/expected-targets.yaml`, so they were not part of the contract | #995 | `check-scrape-labels.sh` PASS; `check-vmrules.sh` C5 then demanded an `up`-based down rule per job, added to `synthetic-probe-rule.yaml` |
| 5 | The alert group was named `simplex-relay-health`, not the house `<app>.alerts` shape | #995 | `check-vmrules.sh` PASS |
| 6 | A comment claimed `athanor.io/metrics-scrape` was a dead key. It is the ingress half of the scrape gate | #995 | probe path measured layer by layer (namespace key + pod key + static target) |
| 7 | A comment claimed the collector namespace enforces `restricted` and that "filelog only needs world-read bits". Neither was true | #1000 | `kubectl get ns otel-collector` → `enforce: privileged`; `stat` on the directory |
| 8 | **45 of 54** probe series read `0`, all with microsecond durations, none alerting because every synthetic down rule keys on `up` | #995 — `scrape-contract.md` §7, the `synthetic.coverage` rule group, a dashboard panel | `count(probe_success == 0)` = 45 at 2026-11-26; the debt is `odd/tasks/synthetic-probe-blindness.md` |

## Protected objects (inspected, not modified)

- VictoriaLogs and VictoriaMetrics PVCs: no volume, size or class change.
- The collector's `runAsUser`, `runAsGroup`, `fsGroup` and `seccompProfile`: unchanged; only a
  supplemental group was added.
- The relay's own manifests: untouched by the log work; the only simplex changes were a rule group
  name and a comment.
- `tests/observability/rule-baseline.yaml` and `unknown-allowlist.yaml`: not edited. No finding was
  silenced by widening a baseline.

## Explicit non-changes

- **No CNP change for otel → VictoriaLogs.** It was a suspect and it was not the cause; the lane
  already existed and the store received the traffic once the path was right.
- **No chart forking.** The collector keeps the upstream chart; the fix is values.
- **The chart has no config checksum annotation**, so a values change alone does not restart the
  DaemonSet. Not fixed here — a restart is an operator step and the annotation is its own decision.
- **ANSI colour codes reach the store.** `smp` writes `\u001b[0;0m\u001b[1;32m` prefixes; observed
  in the first collected line. Cosmetic, recorded, not fixed: the fix is a `NO_COLOR`/`TERM=dumb`
  env on the workload, which belongs to a workload slice, not to the pipeline.

## Declared unknowns

- Whether any line was dropped in transit between the collector and the store: the counters prove
  requests and rows, not per-line accounting.
- How much of the 65 812 rows/h belongs to the chatty `rustfs` pod (25 008 of them in a ten-minute
  sample): retention sizing for log volume was not evaluated here.
