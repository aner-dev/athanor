# victoriatraces (base)

VictoriaTraces single-node — the traces leg of the observability stack
(ODD `odd/tasks/victoriatraces.md`, spec **S1**). Mold: `apps/observability/ntfy/base`.

- **Chart:** `victoria-traces-single` **0.1.12** (OCI `ghcr.io/victoriametrics/helm-charts`,
  verified exists 2026-10-26 via `crane ls` + `helm show values`). No operator —
  the chart is the simplest single-node path per S1.
- **Retention mapping:** `server.retentionPeriod: "7d"` → `-retentionPeriod=7d`;
  `server.retentionDiskSpaceUsage: "10GiB"` → `-retention.maxDiskSpaceUsageBytes=10GiB`.
  NEVER set the percent-cap alongside the byte-cap (mutually exclusive).
- **Storage:** chart-managed PVC via `volumeClaimTemplates` (10Gi,
  `longhorn-strict-local`) — hence **no** `base/storage/` dir. Verified with
  `helm template`: a `PersistentVolumeClaim` renders from the chart itself.
- **Names:** `server.fullnameOverride: victoriatraces` avoids the doubled
  `<release>-vt-single-server` names; selector labels stay `vt-single`.
- **Network:** OTLP ingest `:10428` from the OTel Collector (lane aligned
  in T3 to namespace `otel-collector`, pods `opentelemetry-collector` —
  both verified live 2026-10-26). Metrics scrape intentionally left to the
  cluster-wide CCNP (no local duplicate, ntfy verdict). No S3, no gateway.
- **Security:** no `base/security/` dir — no credentials by design (S1).

## Post-merges (NOT this task — double freeze, S4)

- **T3** (after `feat/victorialogs` merges): rebase, traces pipeline + head-based
  sampling in the Collector config, align the CNP OTLP lane, no gateway.
- **T4** (after both merges): rebase, Grafana datasources (Jaeger primary at
  `/select/jaeger`, Tempo trial), correlation verification with gap list.

## T3+T4 landed (S2+S3)

- **T3:** Collector `traces` pipeline `otlp → memory_limiter,
  probabilistic_sampler(10%), batch → otlphttp/victoriatraces`
  (`http://victoriatraces.victoriatraces.svc.cluster.local:10428/insert/opentelemetry/v1/traces`).
  Collector egress lane `:10428` added; VT ingress pin corrected.
- **T4:** Grafana `VictoriaTraces-Jaeger` (primary, `/select/jaeger`) +
  `VictoriaTraces-Tempo` (trial, `/select/tempo` — VT serves the Tempo
  HTTP API subset there, docs-verified 2026-10-26). Dashboard standard goes
  to whichever passes the soak.

## Correlation gaps (S3 — UNKNOWN until live soak, tracked in T5)

- trace→metrics (exemplars): UNKNOWN — no live traffic yet.
- trace→logs (derived fields): UNKNOWN — no live traffic yet.
- Tempo-trial TraceQL set: UNKNOWN — repo has no typical TraceQL queries
  (traces greenfield); ad-hoc TraceQL during the soak decides Jaeger-vs-Tempo.
