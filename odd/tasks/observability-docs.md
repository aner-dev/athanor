# observability-docs — foundational logging/tracing docs + skills + gates

Human + agent docs are the foundation blocks of deployments, not a weak leg.
Branch: docs/observability-closure (base 2e6f079c). Live state: VL/VT/otel Running,
soak day-0 2026-10-26, converge+audit green.

## Specs

- S1 (retention): user answered "1: B" → document VL 30d / VT 7d.
- S2 (log format): user answered "2: B, pero no deberiamos crear un 'gate' igual? para saber cuales workloads dan JSON y cuales no?" → JSON preferred (plain tolerated), PLUS an inventory SIGNAL gate reporting which workloads log JSON vs not (no block).
- S3 (sampling): user "sigo tu recomendacion" → 10% head default + per-workload override via values; teach why in T1 (traces cost × volume; 10% keeps tail-latency signal + bounded disk; override exists for low-traffic debug).
- S4 (skill): user "si, creá la skill" → new `.agents/skills/observability/` triage skill, built per skill-creator protocol.
- S5 (decision flow): user asks extend workload-decision-review vs new skill → RECOMMENDATION: extend `.opencode/skills/workload-decision-review/` with an observability section (logs/traces/OTel shapes); one onboarding flow, no fragmentation. Worker verifies by reading the skill; if impractical, report gap, do not fork unilaterally.
- S6 (rustfs): user "rustfs NO expone metrics/, su docs menciona que es 100% OTel collector oriented. Asi que es un pending step esa integracion" → T7 wires rustfs OTLP metrics into the collector pipeline in this ODD; the workload-analysis section (T5) + inventory thinking cover "gate/SKILL for OTel analysis": the skill ASKS the shape (pull /metrics vs OTLP push vs neither), a signal-gate VERIFIES declaration vs reality.

## Tasks

- T1 (writer A): `docs/guides/logging-tracing-convention.md` — 3 tiers (logs auto / metrics declarative / traces opt-in, zero-OTLP-in-apps evidence), onboarding DoD checklist, PSS decision tree, dashboard ownership, S1/S2/S3. Route: delegated.
- T2 (writer B): `docs/guides/observability-stack.md` NOW update — VL/VT/otel live, Grafana deployed, Jaeger-primary + Tempo-trial, soak day-0. Disjoint from T1. Route: delegated.
- T3 (inline, me): ADR-096 completion (S1 retention, S3 sampling, S6 rustfs note) + INDEX row. Small surgical edit on base.
- T4 (writer C): `.agents/skills/observability/` triage skill via skill-creator SKILL.md (read it first); scope: no-telemetry-arriving triage (pipeline, bao preflight, PSS). Route: delegated.
- T5 (writer D): extend `.opencode/skills/workload-decision-review/` with observability section (S5/S6 shapes). Disjoint from T4. Route: delegated.
- T6 (writer E): JSON-inventory SIGNAL gate (report-only, `continue-on-error`, promotion condition written next to it) + convention reference. Route: delegated.
- T7 (writer F): rustfs OTLP metrics integration (discover rustfs OTLP surface, wire collector pipeline, verify). Route: delegated.
- T8 (me): review all, work-unit commits, single PR.

## Log

- L1: user request verbatim — "ok, entonces estamos listos para abrir una rama nueva de docs? ... planéa el thorough ODD para el docs/observability-closure worktree" + questions A/B/C + "tira un sub-agent explore si es necesario".
- L2: user decisions verbatim — "1: B" / "2: B, pero no deberiamos crear un 'gate' igual?..." / "3: ... sigo tu recomendacion. Pero explicame el porqué." / "4: si, creá la skill..." / "5: no deberiamos crear otra skill... o quiza extender la current de workload-decision-review?" / "6: rustfs NO expone metrics/... queres añadirlo como extra step del nuevo worktree ODD?"
- L3: explore evidence (task mvqmz6v7): zero OTLP in apps/, zero observability skill, ADR-096 absent on main, log-format reserved-pending.

## Log append (2026-10-27, parent review)

- L4: T1/T6 content VERIFIED (convention 3 tiers + S1/S2/S3 + DoD + gaps; inventory script exit 0, 14 rows 2/2/10). T2/T4/T5 diffs reviewed and approved (T2 52+/5- metrics intact; T4 skill protocol-shaped; T5 +33/-0 additive).
- L5: T7 REDISPATCHED as discovery-only (mvqnv10h): pinned chart cloudpirates/rustfs 0.10.6 values.yaml (fetched upstream tag rustfs-0.10.6) contains NO obs_endpoint and NO metrics key — values-only wiring impossible; minimum chart version + blast radius + drafts requested, NO bump without human authorization (rustfs = S3 backend for everything).
- L6: DRIFT recorded (not fixed here): VL live retentionPeriod 7d (helm-release.yaml:17-18) vs S1 decision VL 30d. Convention declares S1 wins + drift report. Values bump 7d→30d is a manifest change needing 48h disk evidence — tracked as soak follow-up, NOT this ODD.
- L7: REBASE required in T8: docs worktree base predates #154/#156 (otel ns still reads restricted in-tree; live is privileged). T1 citations (otel ns :9-12, collector helm-release lines) were written against the stale tree — MUST re-verify/fix after rebase onto forgejo/main (c81b071a+). Order: commit units C1(docs T1+T2) C2(skills T4+T5) C3(signal T6), rebase, fix citations, run gates (check-adr, check-namespaces, check-label-taxonomy, bash -n, base-integrity), single PR.

## Log append (2026-10-27, T7 verdict — parent decision: DEFER, record)

- L8: T7 discovery COMPLETE (mvqnv10h, zero writes). Findings: (1) NO cloudpirates/rustfs tag 0.10.6→0.12.1 carries obs_endpoint (helm show values pulled clean, 0 hits; separate lineage, flat config:) — minimum upstream rustfs chart 0.0.86 (current 1.0.4) via PR rustfs/rustfs#2160 merged 2026-03-14. (2) NEW: collector exposes NO Service (daemonset mode renders SA+ConfigMap+DS only; receiver binds ${MY_POD_IP}:4318) — rustfs push needs a NEW headless Service otel-collector-agents + CNP egress (rustfs egress fully commented = default-deny; collector ingress half already admits cluster). (3) Blast radius: chart-source switch = lineage migration on the S3 backend (backups+registry, 100Gi PVC Retain; upstream defaults 4-replica distributed — must pin single-node; reconcile may briefly break S3).
- L9: DECISION: S6 wiring DEFERRED out of docs-closure ODD — becomes its own future staged ODD (chart switch + Service + CNP + maintenance window), NOT a drive-by in the docs slice while the soak runs. Docs (T1/T5) already encode rustfs as "OTLP-push only, integration pending" — consistent, no doc change needed. /metrics scrape stays untouched (only rustfs signal).
