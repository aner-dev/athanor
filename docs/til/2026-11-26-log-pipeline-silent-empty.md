# A log pipeline that produces nothing looks exactly like one that works

**Rule.** When you suspect the log pillar, do not look at the workload and do not look at the
dashboard. Ask the **store** two questions: *how many insert requests have I actually received*,
and *how many rows do I hold*. A pipeline with a wrong host, a wrong path or an unreadable file
answers `200` and stores zero, so every downstream view is empty for a reason no view can show.

```bash
# 1. is anything arriving at all?  (the counter that told the truth)
curl -s http://<victorialogs>/metrics | rg 'vl_http_requests_total'
# 2. does it hold anything?
curl -s -G 'http://<victorialogs>/select/logsql/query' \
     --data-urlencode 'query=_time:1h | stats count()'
```

If (1) is zero, the problem is upstream of the store and the workload is innocent. If (1) is
non-zero and (2) is zero, the store is rejecting or dropping — a different hunt.

**The second half of the rule: permissions beat configuration.** A sidecar-less file log collector
reads `/var/log/pods` from the host. On this node that directory is `drwxr-x--- root root`, so any
non-root collector cannot even traverse it — no error in its logs, no line in any dashboard, just a
silent zero. Check the two things together, always:

```bash
stat -c '%A %U:%G %n' /var/log/pods
kubectl -n <collector-ns> get pod -o jsonpath='{.items[0].spec.securityContext}'
```

**Measured 2026-11-26**, three independent defects stacked on one leg, each hidden by the previous
one: the exporter host did not exist; then the path was doubled (`otlphttp` appends `/v1/logs`, so
`/insert/opentelemetry/v1/logs` became `/insert/opentelemetry/v1/logs/v1/logs`); then the collector
could not traverse the host log tree. Each fix moved the symptom not at all, which is why the
sequence took three PRs (#995, #998, #1000).

**Corollary for the reader of a dashboard.** An empty log panel is not evidence that a workload is
quiet. Confirm the pipeline is alive first, then read the silence.

Related: `docs/conventions/scrape-contract.md` §7 (the same lesson for probes, where the
`probe_duration_seconds` fingerprint separates a local reject from a dead endpoint),
`docs/guides/simplex-relay.md` §8 (the per-pillar verdict that produced this),
ADR-096 Amendment 2026-11-26 (the collector's security context and why it needs group 0).
