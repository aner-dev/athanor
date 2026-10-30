# Logs & Traces Implementation Rationale

- **Status:** Recorded 2026-10-29 (ODD `odd/tasks/observability-rationale.md` T1)
- **Honesty rule:** every verdict below is marked **RECORDED** (file:line
  evidence exists) or **ABSENT** (measured as missing — never invented).
  Evidence depth per rejection: `deep` (multi-scout research 2026-10-26),
  `medium` (ADR one-liner + context), `thin` (one-liner only).
- **Supersession warning:** Engram 1155 (Tempo chosen, VT explicitly NOT
  chosen) was superseded **the same day** by Engram 1159 (VT first, Tempo
  fallback). This report presents the sequence, not a false consensus.

## 1. VictoriaLogs — RECORDED (deep)

- **Verdict:** VL first, single-node. Research 2026-10-26, Engram
  `architecture/observability-logs-traces-direction` (id 1155).
- **Recorded reasons** (`odd/tasks/victorialogs.md:9`):
  local-disk-first; same idioms as the settled VM plane (ADR-016/024/051);
  official Grafana plugin (`victoriametrics-logs-datasource`, wired in PR
  #151); LogsQL plus a LogQL converter.
- **Landed as:** `victoria-logs-single` chart 0.13.9 (app v1.52.0),
  `retentionPeriod: 7d` (`apps/observability/victorialogs/base/helm-release.yaml:18`),
  `longhorn-strict-local` PVC 10Gi (`helm-release.yaml:23-24`), no S3 hot
  path. Merged PR #151 onto `forgejo/main@6fd1f2e1`.
- **NO soak gate — RECORDED:** `odd/tasks/victorialogs.md` contains zero
  soak/verdict language (only mechanical gates: kustomize build, kubeconform,
  bao:audit, base-integrity — see L6). VL acceptance was merge-time static
  gates only. Contrast VT §2, which is soak-gated.
- **Backup follow-up — RECORDED:** vmbackup mirror proven inapplicable
  (upstream VL has no vmbackup path; per-partition snapshot + rsync only) —
  `odd/tasks/victorialogs.md:34`. Repo-idiomatic lane (Longhorn RecurringJob)
  tracked post-live, no instance exists in-repo.

## 2. VictoriaTraces — RECORDED (deep), verdict PENDING

- **Verdict:** VT first, Jaeger fallback, Tempo fallback-2. Three-scout
  research closed 2026-10-26, Engram `architecture/trace-backend-decision`
  (id 1159, supersedes the Tempo direction of id 1155).
- **Recorded reasons** (id 1159): v0.12.1 young but no corruption/leak
  signal; **dual Grafana API (Jaeger + Tempo)** — the deciding property;
  disk-cap retention ideal for small disk; stack-native, OTLP-native, single
  Helm chart; retention time+disk (10GiB cap); ~75MB/day per ~1M spans/day
  density estimate.
- **Landed as:** `victoria-traces-single` chart 0.1.12,
  `-retentionPeriod=7d` AND `-retention.maxDiskSpaceUsageBytes=10GiB`
  (`apps/observability/victoriatraces/base/helm-release.yaml:28-29`),
  OTLP `:10428`. Merged PR #152 (`b4959e38`, 2026-10-26).
- **Soak gate — RECORDED** (`odd/tasks/victoriatraces.md:3,22`, Engram id
  1160, ADR-096 §Decision-6): 7-day post-merge soak, day-0 2026-10-26,
  **verdict due 2026-11-02**. Falsifiable judges:
  `rate(vt_rows_dropped_total[5m])==0` sustained; RSS + disk measured at 48h
  (~2026-10-28) → sized via daily×days×1.5; TraceQL checklist passes;
  Grafana dual-datasource compare. Triggers (sustained drops, TraceQL gaps
  blocking dashboards, restarts/OOM) fall back to Jaeger v2, then Tempo.
- **Known UNKNOWNs — RECORDED (id 1159):** absolute VT idle/load RAM
  unknown (no reports — the soak closes this); TraceQL parity and
  trace→metrics/logs correlation unknown until live traffic.

## 3. OTel Collector — RECORDED (medium), ROI PARTIAL

- **Verdict:** vanilla-contrib Collector as DaemonSet **agent, NOT gateway**.
  Receivers `filelog` (container stdout, `app`/`namespace` mandatory) +
  `otlp` (`:4317`/`:4318`); exporters `otlphttp` logs → VL (`:9428`),
  metrics → VMSingle (`:8428`), traces → VT (`:10428`); `memory_limiter` →
  `batch` pipeline order; traces 10% probabilistic head sampling
  (`apps/observability/otel-collector/base/helm-release.yaml:156-161`).
  Pinned chart 0.177.0 / app 0.163.2.
- **Recorded reasons** (id 1155, `odd/tasks/victorialogs.md:9,14`):
  vendor-neutral router (OTLP ingest standard, backends swappable; lock-in
  lives in query/dashboards, not ingest); one OTLP/filelog agent replaces the
  undecided Promtail-vs-Alloy question; gateway deferred (agent-direct with
  head sampling; tail-sampling needs a gateway proposal, not a default).
- **ROI — PARTIAL, honestly:** the only recorded ROI argument is
  precedent-cost (one agent replaces per-backend shippers; avoids Alloy +
  Promtail duplication). **No measured numbers exist** (no Trickster-style
  before/after: no CPU/RAM/disk delta recorded anywhere in-repo). S2(c) gap
  stands: keep PARTIAL until someone measures agent overhead vs the
  no-collector counterfactual.

## 4. Rejections (ADR-096 one-liners + depth)

| Alternative | Verdict | Reason (recorded) | Depth |
|---|---|---|---|
| Loki (ex ADR-062 choice) | rejected | RAM/cardinality cost; label discipline load-bearing on one node; VM plane already proves Victoria idioms | medium — no VL-vs-Loki head-to-head numbers (see §5a) |
| OpenObserve | rejected | trace viz lives outside Grafana, splits the one-UI rule | medium (id 1159: forks needed) |
| GreptimeDB | trigger-open | logs second-class + SQL-only Grafana; revisit on datasource/Flux parity | deep (id 1155: vision yes / maturity no; FOSS parity Apache-2.0 both) |
| Tempo | fallback-2 | 4–8GB is starting-point not minimum; trial datasource judges it | deep (id 1159; demoted from 1155's winner by the same-day flip) |
| Jaeger v2 | fallback (not rejection) | v1 EOL 2025-12-31; chart experimental; Badger needs TTL discipline (>5GiB lesson applies to every backend) | deep |
| Alloy | rejected | one collector only, no Grafana coupling; vanilla contrib wins | medium |
| Quickwit | rejected | anti-single-node: 5 services + PostgreSQL metastore + S3, 8GB-minimum sizing | deep — most-evidenced (ADR-062: 40x–11000x search bench, 98% less query CPU, but 80% MORE ingest CPU than Loki) |
| Zipkin | rejected | persistent storage needs Cassandra or Elasticsearch, both out | thin |
| Central gateway now | deferred | agent-direct suffices; gateway is a scope-proposal with evidence | medium |
| Collector-first standalone | rejected | exporters need live backends (id 1155) | thin |

## 5. Honest gaps (NOT filled)

- **(a) Loki-vs-VL RAM/cardinality NUMBERS — ABSENT (nuanced):** ADR-062
  *does* record Loki numbers (single-binary <1GB) and a Quickwit-vs-Loki
  benchmark — what is absent is any **direct VL-vs-Loki** measurement on
  this node. The rejection rests on idiom-consistency + cardinality-risk
  reasoning, not a benchmark. Do not cite ADR-062 as a VL-vs-Loki bench.
- **(b) VL retention conflict — OPEN DRIFT:** 7d LIVE
  (`helm-release.yaml:18`) vs 30d DECIDED (`observability-docs.md` L6 +
  convention S1). Prior ODD deferred the 7d→30d bump as needing 48h disk
  evidence — that evidence has no recorded owner. Owner needed (T3 gap
  owners).
- **(c) OTel ROI measured — ABSENT:** see §3. Stays PARTIAL.
- **(d) Engram-only rationales — RE-VERIFIED 2026-10-29:** ids 1155/1159/1160
  all match file evidence (ADR-096 + `odd/tasks/victorialogs.md:9` +
  `odd/tasks/victoriatraces.md:3,22`) except the 1155→1159 same-day flip,
  now recorded as supersession in §4/§2. Never cite blind again — this file
  is the citable surface.

## References

- `docs/adr/096-observability-logs-traces-victoria-stack.md` (Proposed)
- `docs/adr/062-observability-logs-visualization-engines.md` (Loki-era, §logs superseded)
- `odd/tasks/victorialogs.md`, `odd/tasks/victoriatraces.md`
- Engram: `architecture/observability-logs-traces-direction` (1155),
  `architecture/trace-backend-decision` (1159),
  `architecture/observability-execution-order` (1160)
