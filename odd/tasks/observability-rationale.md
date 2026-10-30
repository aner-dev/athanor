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

- [x] **T0** — Reconcile: fresh session, `mem_context` + `mem_search` +
  read this doc through Log; re-verify Engram-only rationales from files;
  record base SHA + VT-soak clock state.
  DONE 2026-10-29 (see L2).
- [x] **T1** — Rationale report (S1+S2): recorded rationales + marked gaps.
  DONE 2026-10-29: `docs/research/observability-logs-traces-rationale.md`
  (commit `a4b688e3`).
- [x] **T2** — Demand audit + CREATEs (S3): per-demand verdicts,
  troubleshooting page, key-metrics/SLO catalog. DONE 2026-10-29:
  `docs/research/observability-demand-audit.md` + `docs/guides/no-telemetry.md`
  + `docs/guides/key-metrics-catalog.md` (commit `02034459`).
- [x] **T3** — Standard (S4): new-workload lanes + dashboard-as-code
  decision + gap owners. DONE 2026-10-29:
  `docs/guides/new-workload-observability-standard.md` (commit `73663b6a`).
- [x] **T4** — Diagrams (S5): `.d2` + SVG pairs, render-verified.
  DONE 2026-10-29: `docs/diagrams/observability-{signal-flow,
  sampling-tree,onboarding-swimlane}.{d2,svg}` via
  `mise x aqua:d2lang/d2@0.9.0` (v0.9.0, 3/3 RC=0; commit `1026c0e3`).
- [x] **T5** — Close: full applicable checks (incl. VT verdict if due),
  L-entries, commit evidence, report + next step. DONE 2026-10-29 (see L3).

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

## Log append (2026-10-29, T0 reconcile)

- **L2 (T0 DONE)**: base `forgejo/main @d8b9e133`, HEAD `93acccba`
  (+1/−0), `check-base-integrity.sh --base forgejo/main --all` PASS
  (ancestry + tree-drift + stale SIGNAL no-overlap). Prior ODD
  `observability-docs.md` T1–T7 LANDED in main (closure commits
  `bc93412a/cbf5e1c8/227d65a5/69cde1d8` ancestors of base; T8 closed
  via merge — nothing pending, no duplication). Engram-only rationales
  re-verified from files: IDs 1155/1159/1160 match ADR-096 one-liners
  (`docs/adr/096-observability-logs-traces-victoria-stack.md`) with two
  honesty notes — (a) 1155 says "Tempo chosen, VT NOT chosen" but
  1159 (same day, later) flips to "VT first, Tempo fallback": report
  MUST present as superseded-sequence, not consensus; (b) S2(a) honest
  gap CONFIRMED with nuance: ADR-062 HAS Loki numbers (single-binary
  <1GB) and Quickwit-vs-Loki bench (40x–11000x search, 98% less query
  CPU, 80% more ingest CPU) but NO VL-vs-Loki head-to-head — the
  ABSENT item is the direct comparison, not all Loki numbers. Live
  verified: VL `retentionPeriod: 7d` (helm-release.yaml:18) vs S1-DECIDED
  30d — drift OPEN (S2b); VT 7d+10GiB caps live; collector 10% head
  sampling live. VT soak clock: day-0 `b4959e38` 2026-10-26, today
  2026-10-29 = day 3/7, verdict due 2026-11-02 PENDING (T5 owns it).
  Publishability ref: `docs/guides/homelab-secret-management.md` §6
  (name-only, verify-by-effect). Route note: S6 says delegated direct
  but this runtime exposes NO subagent mechanism — T1–T4 run INLINE,
  fallback recorded here per routing rules.

## Log append (2026-10-29, T1–T5 close — L3)

- **L3 (CLOSE)**: all tasks done, 8 commits on `feat/observability-docs`
  (base `forgejo/main @d8b9e133`): `22eec1c3` T0/L2 · `a4b688e3` T1
  rationale report · `9e0fffab` T1 evidence tick · `02034459` T2 audit +
  2 CREATEs · `73663b6a` T3 standard · T3/T4 evidence ticks +
  `1026c0e3` T4 diagrams (incl. ticks). Outputs: T1
  `docs/research/observability-logs-traces-rationale.md`; T2
  `docs/research/observability-demand-audit.md` +
  `docs/guides/no-telemetry.md` + `docs/guides/key-metrics-catalog.md`;
  T3 `docs/guides/new-workload-observability-standard.md` (dashboard-as-code
  DECIDED: chart file-provisioned + author-owned, ConfigMaps rejected);
  T4 `docs/diagrams/observability-{signal-flow,sampling-tree,
  onboarding-swimlane}.{d2,svg}`. Checks (TDD off, verify-by-effect):
  base-integrity PASS (9 ahead/0 behind, no overlap); d2 v0.9.0 3/3 RC=0
  via `mise x aqua:d2lang/d2@0.9.0` (no repo tool mutation); all new-doc
  internal links resolve (10/10); secret-material scan clean; CI pending
  (PLAN ONLY — no push/PR/merge without order). **VT soak verdict:
  PENDING, NOT due** — day-0 2026-10-26, today day 3/7, due 2026-11-02;
  T5 records the clock, a later step owns the verdict + the conditional
  `vt_rows_dropped_total` rule. Delivery note: the ~400-line slice warning
  fires on pre-existing accumulated branch history vs `origin/main`, not on
  this slice (8 small docs commits) — ask-on-risk: single PR on operator
  order. Next step: operator reviews + orders push/PR (or a follow-up
  session records the 2026-11-02 VT verdict).
