# ODD — Observability Docs: Logs & Traces Rationale + Demands (PLAN ONLY)

Two-line header: audit current observability docs against the demand list,
recover every recorded rationale (chosen + rejected) with RECORDED-vs-ABSENT
honesty, resolve the live-vs-decided drifts, and write the new-workload
observability standard. Execution lives in a `feat/observability-docs`
worktree (human-born via `wt`); this document travels there as a new plan
file alongside the prior docs-closure ODD (`observability-docs.md`, whose T8
rebase+PR may still be pending — reconcile with it in T0, do not duplicate
its T1–T7). PLAN ONLY: no push/PR/merge without operator order.

## Specs

- **S1**: Rationale report (assemble, honesty-ruled): VictoriaLogs
  (RECORDED: local-disk-first, VM idioms, Grafana plugin, 7d/10Gi —
  landed with NO soak gate, mark that); VictoriaTraces (RECORDED: dual
  Jaeger+Tempo API, 7d+10GiB cap, day-0 `b4959e38` 2026-10-26, verdict due
  **2026-11-02**, `rate(vt_rows_dropped_total[5m])==0` + RSS/disk + TraceQL
  checklist, triggers Jaeger-v2→Tempo); OTel Collector (RECORDED: vanilla
  contrib, DaemonSet agent NOT gateway, filelog+OTLP in, VL/VMSingle/VT
  out, memory_limiter→batch, traces 10% probabilistic; gateway deferred;
  ROI PARTIAL — precedent-cost argument only, no measured numbers);
  rejections per ADR-096 one-liners (Loki cardinality-cost, OpenObserve
  one-UI rule, GreptimeDB trigger-open, Tempo fallback-2, Jaeger-v2
  fallback, Alloy one-collector, Quickwit most-evidenced) — each marked for
  depth of evidence.
- **S2**: Honest gaps the report must NOT fill with invention (CREATE-as-
  measurement or mark ABSENT): (a) Loki-vs-VL RAM/cardinality NUMBERS —
  absent, no benchmark in repo (ADR-062 numbers compare Quickwit, not
  Loki); (b) VL retention conflict — 7d LIVE vs 30d DECIDED
  (`observability-docs.md` L6 + convention) — resolve + disk evidence;
  (c) OTel ROI measured (Trickster-style) or keep PARTIAL explicitly;
  (d) Engram-only rationales (IDs 1155/1159/1160) — re-verify from files
  in execution, never cite blind.
- **S3**: Demand audit vs current docs (each COVERED/PARTIAL/MISSING with
  locator): collector role/processors/sampling (COVERED, pinned lines);
  VM self-monitoring + 7 alerts (COVERED, sufficiency unevaluated →
  PARTIAL); retention (PARTIAL — metrics 3M + VT recorded, VL conflict
  open); Grafana org/datasources/one seed dashboard (PARTIAL — no
  key-metrics catalog, no embedded docs, no per-workload dashboards);
  signal-flow diagram (COVERED mermaid; logs/traces legs PARTIAL);
  troubleshooting (PARTIAL — skill is the checklist, guides link weakly →
  CREATE unified "no telemetry" page promoting skill content).
- **S4**: New-workload standard (assemble + CREATE the undecided):
  scrape-kind lanes (VMServiceScrape / VMPodScrape / declared-absence),
  stdout-only logs, traces opt-in (SDK + 10% default + 100% debug
  override), CNP/DNS lanes, PSS, storage/backup lanes, probes, dashboard
  ownership-or-reason — e.g. navidrome/audiobookshelf (usually no
  `/metrics` → declare + README note). CREATE: dashboard-as-code standard
  (three stories today: ADR-062 ConfigMaps vs chart file-provisioned vs
  convention author-owned — decide ONE), JSON-inventory SIGNAL gate status,
  RustFS OTLP wiring (deferred to own ODD), `athanor.io/log-format` flip
  owner.
- **S5**: Visuals + guards: up to 3 D2 diagrams (sources in
  `docs/diagrams/` + SVG, both committed): end-to-end 3-signal flow;
  sampling decision tree; new-workload onboarding swimlane. TDD off
  (docs/diagrams/yaml — verify by effect: CI, soak queries, `d2` render,
  link checks); publishability per secret-management redaction page;
  base `forgejo/main` + `check-base-integrity.sh --base forgejo/main
  --all`; ask-on-risk. NOTE: VT soak verdict 2026-11-02 may land DURING
  execution — T-task owns recording it.
- **S6**: Route: delegated direct. Rationale report + demand audit +
  standard + diagrams = separable units; scouts return file:line evidence;
  workers read this doc through `## Log`.

## Tasks

- [ ] **T0** — Reconcile: fresh session, `mem_context` + `mem_search` +
  read this doc through Log; re-verify Engram-only rationales from files;
  record base SHA + VT-soak clock state.
- [ ] **T1** — Rationale report (S1+S2): recorded rationales + marked gaps.
- [ ] **T2** — Demand audit + CREATEs (S3): per-demand verdicts,
  troubleshooting page, key-metrics/SLO catalog.
- [ ] **T3** — Standard (S4): new-workload lanes + dashboard-as-code
  decision + gap owners.
- [ ] **T4** — Diagrams (S5): `.d2` + SVG pairs, render-verified.
- [ ] **T5** — Close: full applicable checks (incl. VT verdict if due),
  L-entries, commit evidence, report + next step.

## Log

- **L1 (user verbatim, 2026-10-29)**: "ahora observability. Que tan optima
  esta la current docs? crea un informe de 'logs & traces implementation
  rationale' y busca en .md ntoes y engram los rationales de esa decision.
  Porque descartamos jaeger, el 'test' de 1 semana de VcitriaLogs o VTraces
  que esta corriendo, porque rechazamos openobserve, greptimedb, tempo,
  loki (resources), etc. porque elegimos OTel collector, el ROI de
  desplegarlo. luego: estandares? que flujo estructurado y estandares debe
  seguir un workload nuevo del cluster con respecto a la observability?
  e.g. navidrome server o audiobookshelf. aca te va un prompt de 'questions
  demands obs documentation': [full demand list: collector role/processors/
  sampling; VM self-monitoring/alerts/retention; Grafana org/metrics/
  embedded docs; GitOps location; signal-flow diagram; no-data checklist]"
