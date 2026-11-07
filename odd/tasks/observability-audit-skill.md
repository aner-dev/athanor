# ODD: observability-audit skill (+ query adapter)

**Branch:** `feat/observability-audit-skill` (from main).
**Route:** skill authoring (house `skill-creator` + `skill-registry` process).
**Status:** scaffold committed; execution happens in a FRESH session in this
worktree (`wt switch feat/observability-audit-skill`).

## Objective

Two house skills so every workload answers the same observability questions:
(1) `observability-audit` — pre-incident completeness per pillar
(emit → collect → parse → alert → dashboard, with explicit N/A reasoning);
(2) `observability-query` — query VL/MetricsQL/traces/Alertmanager in repo
dialect (curl-based; MCP is 0-active here). Triage skill untouched;
vmanomaly out; upstream patterns vendored with attribution, never reinvented.

## Specs

- S1 (user verbatim): "no deberiamos encapsular este 'observability-audit'
  dentro de una SKILL.md para cargar frente a cualquier workload? ya que haré
  las mismas preguntas en muchisimos mas workloads ademas de headscale."
- S2 (user verbatim): "hace un explore thorough del repo, y tambien fetchea
  internet sobre agentic skills de OTel collector,
  victorialogs-traces-metrics, inclusive grafana, y demas."
- S3 (user verbatim): "creo que acabamos encontrar un 'agentic observability
  functional gap' que merece su propio y thorough worktree!"
- S4: `observability-audit` = pre-incident completeness; `observability`
  (existing) = post-incident triage. Names encode the phase; no overlap.
- S5: query adapter follows upstream `VictoriaMetrics/skills` query-plugin
  shape (curl + `VM_*_URL` + curl-config-file auth, mode-0600 — compatible
  with house no-secret-values hygiene), with house endpoints/CNP lanes.
- S6: skill-registry updated when skills land (house protocol).

## Tasks

- [ ] T1 — Inventory live query endpoints + auth + CNP-safe paths
  (vmsingle/VL/VT/Alertmanager/Grafana). No fiction: every endpoint proven
  by effect before the skill names it. (S2)
- [ ] T2 — Author `observability-audit/SKILL.md` (trigger, per-pillar
  checklist, N/A reasoning, output contract, triage boundary). (S1, S4)
- [ ] T3 — Author `observability-query/SKILL.md` + references (adapted VM
  query pattern, house endpoints). (S5)
- [ ] T4 — Self-test both skills against headscale (the workload that
  birthed the checklist: scrape ✓, no rules, no dashboard, traces N/A).
- [ ] T5 — skill-registry update + review pass. (S6)

## Log

- L1 — User verbatim (2026-11-06): "esto me suena MUY AGNOSTICO Y GENERAL.
  es decir, no deberiamos encapsular este 'observability-audit' dentro de
  una SKILL.md para cargar frente a cualquier workload? ya que haré las
  mismas preguntas en muchisimos mas workloasd ademas de headscale. hace un
  explore thorough del repo, y tambien fetchea internet sobre agentic skills
  de OTel collector, victorialogs-traces-metrics, inclusive grafana, y demas.
  creo que acabamos encontrar un 'agentic observability functional gap' que
  merece su propio y thorough worktree!" + "crea el worktree y commiteá, yo
  ejecuto en sesion fresca".
- L2 — Prior evidence: repo inventory (apps/observability: grafana, ntfy,
  otel-collector, victorialogs, victoriatraces; triage skill read-only hops);
  web (VM skills suite + MCPs, Grafana MCP, OTel skills dash0/ollygarden/
  henrikrexed/Honeycomb); MCP env 0-active → curl-based. Engram #1478.
