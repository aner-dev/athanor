# Observability & `HelmRelease` Configuration

When I deploy the OpenTelemetry Collector, RustFS will not export telemetry directly to downstream stores like VictoriaMetrics or GreptimeDB. Instead, RustFS pushes unified OTLP telemetry to the OTel Collector, which routes signal data to its target backend:

```yaml
obs_endpoint:
  enabled: true
  # Root OTLP HTTP receiver endpoint on the otel-collector
  base_endpoint: "[http://otel-collector.monitoring.svc.cluster.local:4318](http://otel-collector.monitoring.svc.cluster.local:4318)"
  use_stdout: true # Keep stdout enabled so kubectl logs works too
  metrics:
    enabled: true # Routes to VictoriaMetrics via OTel exporter
  trace:
    enabled: true # Routes to GreptimeDB via OTel exporter
  logs:
    enabled: true # Routes to GreptimeDB via OTel exporter
  profiling:
    enabled: false
