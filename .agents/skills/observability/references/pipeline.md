# Pipeline: hop order and by-effect checks

Walk in order. Stop at the first failing hop.

## Logs: app stdout → filelog DaemonSet → VL

1. Workload pods produce stdout (`kubectl logs <pod>` shows lines).
   Effect: pod Running, log lines exist at the edge.
2. filelog DaemonSet ships node log files to VL.
   Effect: DaemonSet pods Ready on every node.
3. VL stores and serves.
   Effect: VL pods Ready, HelmRelease True, log query in Grafana/VL returns lines.

## Metrics: OTLP → collector → vmsingle:8428

1. Workload exports OTLP (baseline per Log L3: zero OTLP in `apps/` —
   absence of exporter config IS a finding, not a pipeline failure).
   Effect: exporter configured (pull `/metrics` vs OTLP push declared).
2. Collector receives and forwards.
   Effect: collector pods Ready, HelmRelease True.
3. vmsingle ingests on `:8428`.
   Effect: vmsingle pods Ready, query returns series.

## Traces: OTLP → collector → VT:10428

1. Workload samples (10% head default + per-workload override via values).
   Effect: spans emitted at the expected sample rate.
2. Collector forwards OTLP to VT `:10428`.
   Effect: collector pods Ready, no exporter errors in collector logs.
3. VT stores; Grafana/Jaeger-primary reads.
   Effect: VT pods Ready, traceID query returns spans.

## Generic by-effect gates (every hop)

- `kubectl get pods` → Ready.
- ESO ExternalSecret → SecretSynced (name it, never print its value).
- Flux HelmRelease → True before blaming the backend.
