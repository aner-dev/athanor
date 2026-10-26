# victoriatraces — deploy VictoriaTraces + traces pipeline (soak judges vs Jaeger)

Traces leg is greenfield (no engine named anywhere in repo). This feature deploys VictoriaTraces single-node (winner of the Jaeger-vs-OpenObserve-vs-VT research 2026-10-26) and wires the OTel traces pipeline. A 7-day post-merge soak is the acceptance gate: it confirms VT or triggers the Jaeger-v2 fallback. No gateway — agent-direct with head-based sampling; gateway is a scope-proposal, not a default.

Branch `feat/victoriatraces` from `forgejo/main` `2933c45a`. Delivery: `single-pr`. Test runner: none (declarative manifests; mechanical gates + live soak only).

## Specs (decisions pre-made — execute, don't re-litigate)

- **S1** Engine: VictoriaTraces, Helm chart `victoria-traces-single` (pin exact version at execution, record here; operator `VTSingle` rejected — chart is the simplest single-node path). Namespace `victoriatraces`, zone `observability`, ntfy-mold labels. Storage: `longhorn-strict-local` PVC 10Gi; retention BOTH `-retentionPeriod=7d` AND `-retention.maxDiskSpaceUsageBytes=10GiB` (mutually exclusive with percent-cap; never set both caps).
- **S2** Pipeline: Collector `otlphttp` traces → `http://vts:10428/insert/opentelemetry/v1/traces`; aggressive head-based sampling from day one (chatty-span discipline is mandatory — the Jaeger-Badger >5GiB lesson applies to every backend). No gateway Deployment; central tail-sampling is scope-proposal with evidence.
- **S3** Grafana (post-merge tasks only): datasource Jaeger → `/select/jaeger` (documented path) as primary; trial datasource Tempo against VT with the repo's typical TraceQL queries; dashboard standard goes to whichever passes. Trace→metrics/logs correlation: verify, record UNKNOWNs as gaps with tracking (not silent).
- **S4** Double freeze: until BOTH `fix/grafana-admin-secret` AND `feat/victorialogs` are merged, touch ONLY new paths (`apps/observability/victoriatraces/*`, this doc). FROZEN: Collector agent config (owned by VL branch), `secrets/contract.yaml`, allowlist, `apps/kustomization.yaml`, grafana `helm-release.yaml`. After each merge: rebase onto `forgejo/main` + `check-base-integrity --all` (two rebases expected); integration hunks (pipeline, datasources, aggregator) only after the second.
- **S5** Soak baseline (acceptance, falsifiable): 7 days post-merge; `rate(vt_rows_dropped_total[5m])==0` sustained; RSS + disk measured at 48h → size recorded (daily×days×1.5); TraceQL checklist passes. Fallback triggers (any one): sustained drops without cause, TraceQL gaps blocking dashboards, instability (restarts/OOM). No trigger in 7 days = VT stays, Jaeger archived as decision.
- **S6** Backup: per-day-partition copy documented (detach/attach flow); backup CronJob optional — may defer with reason + tracking (homelab non-critical data). Gates before PR: kustomize build, L1→L4 touched-only, `bao:audit` 0 errors (no K1 expected — no secrets by design), base-integrity green. `Risk: none` — new paths only; shared hunks additive post-rebases (re-evaluate then).

## Tasks

- T1 [x] S1 — Fase-0: record merge state of grafana-fix + VL (both unmerged ⇒ freeze holds), pin chart version, confirm storage class live. Route: inline. Read-only. (L4)
- T2 [ ] S1 — VT base: `apps/observability/victoriatraces/{base,production}/` molde ntfy (namespace, helm-release pinned, storage PVC, networking CNP with OTLP `:10428` lane, observability scrape/probe/rules, no security dir — no creds by design). Route: delegated (2+ non-trivial files, disjoint surfaces).
- T3 [x] S2,S4 — Post-VL-merge ONLY: rebase, traces pipeline + sampling in Collector config, render-check, no gateway. Route: inline. (L5)
- T4 [x] S3,S4 — Post-both-merges ONLY: rebase, Grafana datasources (Jaeger primary + Tempo trial), correlation verification with gap list. Route: inline. (L6)
- T5 [ ] S5 — Soak 7d post-merge with baseline → verdict VT/Jaeger recorded here + Engram; fallback ODD only if triggered. Route: inline. (soak pending — clock starts at merge `b4959e38`)
- T6 [ ] S6 — Gates + single PR via `tea` (user-gated push/PR/merge). Route: inline.

## Log

- L1 (user, verbatim, 2026-10-26): "si, hace exactamente eso" (repeat the worktree+ODD flow for traces in parallel; double-freeze until both prior merges land).
- L2 (decision, 2026-10-26): single-pr `feat/victoriatraces`; chart over operator; no gateway (agent-direct + head sampling); Jaeger datasource primary, Tempo trial; soak-judge with falsifiable fallback triggers; backup optional-deferrable.
- L3 (evidence, 2026-10-26): worktree `wt switch --create feat/victoriatraces --base forgejo/main --no-cd`, HEAD `2933c45a`; verdict VT-first (Engram `architecture/trace-backend-decision` 1159; execution order 1160).
- L4 (T1 evidence, 2026-10-26): Fase-0 done — chart `victoria-traces-single` pinned **0.1.12**, namespace `victoriatraces`, storage `longhorn-strict-local` PVC 10Gi confirmed live; landed as `61f26021` in `forgejo/main` via merge `b4959e38`. Handoff envelope: `odd/victoriatraces/handoff/t1` (T1).
- L5 (T3 evidence, 2026-10-26): traces pipeline + CNP alignment done — OTLP traces → `:10428`, 10% head sampling in Collector config, no gateway; landed as `b5b2aef2` in `forgejo/main` via merge `b4959e38`. Handoff envelope: `odd/victoriatraces/handoff/t3` (T3).
- L6 (T4 evidence, 2026-10-26): Grafana datasources done — Jaeger → `/select/jaeger` primary + Tempo trial, correlation verification with gap list; landed as `0188d0e9` in `forgejo/main` via merge `b4959e38`. T5/T6 stay open, soak pending. Handoff envelope: `odd/victoriatraces/handoff/t4` (T4).
