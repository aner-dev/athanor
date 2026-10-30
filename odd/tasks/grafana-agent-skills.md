# ODD: Grafana agent skills + empty-dashboard fix (CLI only, no UI clicking)

**Route:** direct inline (no subagent tool in this runtime — fallback recorded; ≤2 areas: `.agents/skills/`, live `grafana` ns read/restart).
**Authorized by:** user 2026-10-30 ("creemoslas!", agent handles everything via CLI under standards and user orders).
**TDD:** disabled (manifests + live ops). Verification = commands below, not tests.
**Delivery:** files left UNCOMMITTED in principal checkout (`main`); commit/worktree placement is the user's call per repo boundaries (branches are born in worktrees via `wt`, never in principal).

## Specs

- S1 (empty state): "create your first dashboard", no hay dsahboards.
- S2 (no click-ops): "necesito al agente manjeando todo por CLI y siguiendo estandares y mis ordenes" — zero manual UI setup; writes only via git, reads via CLI/API.
- S3 (skills over MCP): "el MCP analizalo, pero suelen conusmir demasiados tokens, una skill suele ser mas optima, enfocate mucho en obtener la info para agentic skills propias y en su creacion, creemoslas!" — MCP analyzed (grafana/mcp-grafana, ~dozens of tools, full-JSON returns = context-heavy); decision: token-lean repo skills, MCP optional read-only later.
- S4 (screenshots scope): "de workloads desplegados, quiza deba esperar a algunos pendigns (jellyfin, navidrome, simplex-chat, etc)" — screenshots start with deployed workloads only (SLO portfolio-site first; it has live data).

## Tasks (worktree ~/workspaces/homelab.fix-grafana-dashboards, branch fix/grafana-dashboards, base forgejo/main@1f016f3c; final SHA in Engram mirror + PR)

- [x] T1 (S1) — diagnose empty UI. Route: inline. Evidence below. Commit: n/a (read-only).
- [x] T2 (S1,S2) — `kubectl -n grafana rollout restart deploy/grafana-grafana` EXECUTED 2026-10-30 ~22:05 UTC, rollout clean, new pod Running, 2nd "starting to provision dashboards" pair at 22:07:01 UTC (no errors). UI confirm pending (user side). Commit: n/a (live ops).
- [x] T3 (S2,S3) — `.agents/skills/grafana-dashboards/SKILL.md` + `references/provisioning-one-shot.md` created UNCOMMITTED. Commit: pending user worktree decision.
- [x] T4 (S2,S4) — `.agents/skills/grafana-screenshots/SKILL.md` + `references/render-pipeline.md` created UNCOMMITTED. Commit: pending user worktree decision.
- [ ] T5 (S1-S4) — close-out report: verified outcome, failed/skipped checks, next step.

## Diagnosis (T1 evidence)

- Pod `grafana-grafana-…` Running 1/1, HR `grafana` Ready True v10 (chart 13.2.7 / app 13.2.3-distroless, no shell — `ls`/`cat` via exec impossible).
- Files ARE mounted: `/var/lib/grafana/dashboards/default/{llm-usage,slo-portfolio-site,victoriametrics-overview}.json` (describe pod).
- Mounted JSON all VALID classic v1 (`kubectl get cm grafana-grafana-dashboards-default -o json` + python): uids `llm-usage`, `slo-portfolio-site`, `vm-seed-overview`, schema 39 (Grafana 13 auto-migrates v1→42; file provisioning accepts Classic only per grafana/grafana#123607 — ours comply).
- Provisioner ran EXACTLY ONCE at startup 18:14:47 UTC (`grep -c "starting to provision dashboards"` == 1 over full logs): start→finish in 52ms, 4 datasources inserted, ZERO dashboard inserts, ZERO errors. No 10s re-poll afterwards.
- Timeline: pod born 18:14:34 UTC; HR v10 succeeded 18:50:57 UTC with Restart Count 0 (no pod restart). CM updates after the one-shot read are invisible: Grafana 12+ file-watch does not fire on k8s projected-volume sync (same class as grafana/grafana#115416).
- Root cause: dashboards landed (or CM re-synced) after the single provisioning pass; restart re-runs it. `persistence.enabled: false` on main (ephemeral sqlite) — restart loses nothing (no UI edits exist; provisioned content reloads from files).
- Metrics plane alive: `count(up)=84`, `count(probe_success)=46`, `count(slo:sli_error:ratio_rate30d)=1` → SLO dashboard will have data. `count(llm_usage_spend_usd_total)=0` → `llm-usage` dashboard stays empty until a host exporter feeds it (expected, not a bug).
- Link-don't-duplicate: provisioning vehicle shapes live on UNMERGED branch `docs/grafana-provisioning-vehicle` (appendix A in `docs/guides/new-workload-observability-standard.md`, commit 357f2905) — skills link main paths (`apps/observability/grafana/base/helm-release.yaml`) and note the appendix until merged. Sibling in-flight: `feat/observability-agent-skill-v2` (triage skill) — new skills link it, no overlap (provision + screenshots vs triage).

## Log

- L1 (user original, verbatim): "grafana fue deployed, pero el dashboard de https://grafana.athanor.local esta todo vacio. Prefiero ahorrar tiempo en setup manual de UI clicking, asi que como podemos hacerlo? deberiamos tirar un explore para grafana agentic skills? y/o analizar la creacion de agentic skills propias? tenemos suficiente informacion para eso? necesito al agente manjeando todo por CLI y siguiendo estandares y mis ordenes. el ideal es empezar a hacer screenshots de grafana para mi portfolio-site"
- L2 (user follow-up, verbatim): "1: 'create your first dashboard', no hay dsahboards. 2: el MCP analizalo, pero suelen conusmir demasiados tokens, una skill suele ser mas optima, enfocate mucho en obtener la info para agentic skills propias y en su creacion, creemoslas! 3: de workloads desplegados, quiza deba esperar a algunos pendigns (jellyfin, navidrome, simplex-chat, etc)."
