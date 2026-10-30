# Demand Audit — Observability Documentation vs Workload Demands

- **Status:** Recorded 2026-10-29 (ODD `odd/tasks/observability-rationale.md` T2)
- **Method:** each demand from L1 gets COVERED / PARTIAL / MISSING with a
  file:line locator. Sufficiency judgments are marked UNEVALUATED where no
  measurement exists — never invented.

## 1. Collector role / processors / sampling — COVERED

- Role: DaemonSet **agent, not gateway** —
  `apps/observability/otel-collector/base/helm-release.yaml:21`
  (`mode: daemonset`).
- Receivers/processors/exporters: `filelog` + `otlp` in; `memory_limiter` →
  `batch` order; `otlphttp` out to VL `:9428` / VMSingle `:8428` / VT
  `:10428` — same file, `:104-176` (traces leg `:156-176`).
- Sampling: 10% probabilistic head, day-one rationale (tail-latency signal
  preserved, chatty-span discipline) — same file `:156-161`;
  `docs/guides/logging-tracing-convention.md:100-115`.

## 2. VM self-monitoring + alerts — COVERED, sufficiency PARTIAL (unevaluated)

- Self-monitoring: stack scrapes + blackbox-probes itself —
  `docs/guides/observability-stack.md` "What is scraped" table (Self row);
  rules engine picks up any `VMRule` labeled `athanor.io/rule: "true"`.
- The "7 alerts": exactly 7 in
  `infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/victoriametrics-self-rule.yaml`
  (DB down, queue drops, engine down — each layer watches the one below).
  Plus VL 2 (`victorialogs-rules`: Down + ProbeFailed), VT 2
  (`victoriatraces-rules`: Down + ProbeFailed), and 18 + 11 + 7 + 5 + 1 in
  the sibling rule files (synthetic-probe, platform-substrate,
  plane-coverage, llm-usage, heartbeat-watchdog).
- PARTIAL because: no recorded evaluation that 7 is *enough* (miss-rate,
  alert-fatigue, and the VL/VT `vt_rows_dropped_total` soak gate live
  outside the rule files). Sufficiency UNEVALUATED — the soak verdict
  (2026-11-02) is the first empirical input.

## 3. Retention — PARTIAL

- Metrics: 3M, VMSingle 20Gi —
  `infrastructure/controllers/extended/observability/victoriametrics/base/observability/databases/metrics-db-vmsingle.yaml`
  (via stack.md "Central engine" table). COVERED.
- Traces: 7d + 10GiB dual cap, RECORDED (ADR-096 §Decision-2, live
  `apps/observability/victoriatraces/base/helm-release.yaml:28-29`). COVERED.
- Logs: **conflict OPEN** — 7d LIVE
  (`apps/observability/victorialogs/base/helm-release.yaml:18`) vs 30d
  DECIDED (`observability-docs.md` L6 + convention S1). Owner needed (T3).
  PARTIAL.

## 4. Grafana org / datasources / dashboards — PARTIAL

- Datasources COVERED: VM default + VL (plugin `victoriametrics-logs-datasource`)
  + VT-Jaeger **primary** + VT-Tempo **trial** —
  `apps/observability/grafana/base/helm-release.yaml:71-110`.
- Seed dashboard PARTIAL: exactly ONE file-provisioned VM overview (Phase C,
  `dashboardProviders` same file `:113+`). No key-metrics catalog, no
  embedded docs, no per-workload dashboards — convention declares
  author-ownership with opt-out (`logging-tracing-convention.md:170-179`)
  but provisioning is undecided (see T3 dashboard-as-code).
- Org: single org (`orgId: 1`), no recorded multi-org decision. MISSING as a
  demand answer — default accepted silently, now recorded explicitly.

## 5. Signal-flow diagram — COVERED (metrics), PARTIAL (logs/traces)

- Mermaid flowchart `docs/guides/observability-stack.md:61-85` covers the
  **metrics leg end-to-end** (targets → vmagent → vmsingle → vmalert →
  VMAlertmanager → ntfy, + Flux lane + S3 backup).
- Logs/traces legs: present as prose tables ("Logs + traces engines", same
  file) but **absent from the diagram** — no filelog→collector→VL/VT path
  drawn. PARTIAL. (T4 D2 end-to-end diagram closes this.)

## 6. Troubleshooting — PARTIAL, CREATE landed

- The skill IS the checklist: `.agents/skills/observability/SKILL.md` (57
  lines, hop-by-hop by effect, hard rules against secret dereference).
- Guides link weakly: `observability-stack.md` defers failure modes to
  `alerts-pipeline.md:199` (metrics/alerts lane only); no logs/traces
  troubleshooting page existed.
- **CREATE:** `docs/guides/no-telemetry.md` — unified "no telemetry"
  human page promoting skill content (pipeline order, per-signal hop
  tables, safe commands). Skill stays the agent checklist; the page is the
  human front door and links the skill, not vice versa.
- **CREATE:** `docs/guides/key-metrics-catalog.md` — inventory of RECORDED
  alerts/rules per layer with explicit SLO ABSENT marking (no burn-rate or
  SLO content exists anywhere; only a p99 mention in the sampling
  rationale, `logging-tracing-convention.md:107-108`).

## Verdict table

| Demand | Verdict | Locator |
|---|---|---|
| Collector role/processors/sampling | COVERED | otel `helm-release.yaml:21,104-176`; convention `:100-115` |
| VM self-monitoring + alerts | PARTIAL (sufficiency unevaluated) | self-rule 7 alerts; VL/VT 2+2; soak 2026-11-02 |
| Retention | PARTIAL (VL conflict open) | metrics 3M; VT 7d+10GiB; VL 7d-live vs 30d-decided |
| Grafana org/datasources/dashboards | PARTIAL | 4 datasources live; 1 seed dashboard; org default |
| Signal-flow diagram | PARTIAL (logs/traces legs) | stack.md `:61-85` metrics-only |
| Troubleshooting | PARTIAL → page CREATED | skill + `no-telemetry.md` |
| Key-metrics/SLO catalog | MISSING → catalog CREATED (SLOs ABSENT) | `key-metrics-catalog.md` |
