# vmui vs vmanomaly — expose embedded vmui, defer vmanomaly (ADR-105)

Decision slice (docs-only): record NO-vmanomaly / SÍ-vmui as ADR-105 and plan the vmui exposure follow-up. No cluster manifests change in this slice; vmui route + CNP lane execute as the next slice under this ADR.

Branch `docs/vmui-vmanomaly-decision` from `forgejo/main` `1f016f3c`. Delivery: `single-pr`. Test runner: `scripts/check-adr.sh` (mechanical ADR gates) + `scripts/check-base-integrity.sh` (base ancestry/drift). No cluster test runner (no manifests touched).

## Specs (decisions pre-made — execute, don't re-litigate)

- **S1** NO vmanomaly now — deferred, not rejected. Evidence: zero `vmanomaly`/`8490` hits in `infrastructure/` + `apps/observability/`; production mode adds a Python ML Deployment (reader queries + writer `anomaly_score{...}` cardinality back into VMSingle) on a node where VMSingle already OOM'd at 128Mi (now 1-2Gi); current alerts are static-threshold business rules (`llm-usage-rules.yaml`: spend >$2/$5, quota==0, stale>2h) where anomaly scores add noise. Consistent with ADR-096 one-UI rule. Revisit triggers (falsifiable): a metric with demonstrated threshold fatigue over 2+ weeks of history; then pilot `preset: ui` with NO production writer, backtest before any writer/alerts.
- **S2** SÍ vmui — expose the VMSingle-embedded UI internal-only. vmui ships inside the `vmsingle` binary (`metrics-db-vmsingle.yaml`, `:8428/vmui`); Grafana already queries that endpoint (`apps/observability/grafana/base/helm-release.yaml:80`). Follow-up slice adds: `HTTPRoute` on the internal gateway (hostname under `.athanor.local`, backend vmsingle `:8428`; precedent `hubble.athanor.local`) + one CNP ingress lane (envoy → `:8428`; grafana lane already exists). No new pod/image/storage/secret. Out of scope for THIS slice (planned here, executed next).
- **S3** ADR-105 records S1+S2 (`docs/adr/105-vmui-exposure-and-vmanomaly-deferral.md`, Status Accepted, Deciders Aner, Date 2026-10-30). Required sections per ADR-053 §6; no supersession (related-only links to 096/062/026/050/061/081/093/091).
- **S4** INDEX updated atomically (file row + status, no chain change — no supersession) per ADR-055 §5; `scripts/check-adr.sh --base forgejo/main` green (all 7 checks); `scripts/check-base-integrity.sh --base forgejo/main --all` green.
- **S5** Delivery: single PR via `tea` (user-gated push/PR/merge; execution session never merges). Commits as `docs:` on this branch (branch type `docs/` → commit type `docs`, label `type:docs`). `Risk: none` — docs-only; no manifests, no secrets, no cluster writes.

## Tasks

- T1 [x] S5 — Task doc (this file) + Engram mirror `odd/vmui-vmanomaly-decision/tasks` before first source write. Route: inline (docs-only, 2 paths).
- T2 [x] S3 — Write ADR-105. Route: inline. (L6)
- T3 [x] S4 — INDEX Observability row for 105. Route: inline. (L6)
- T4 [x] S4 — Gates: `check-adr.sh --base forgejo/main` + `check-base-integrity.sh --base forgejo/main --all`; work-unit commit `docs(adr): ...` with commit identity recorded here. Route: inline. (L7)
- T5 [ ] S5 — PR via `tea` (user-gated push/PR/merge; fresh-session review before merge). Route: inline. Never `wt merge` (not a trivial single-commit exception — ADR + INDEX + task doc span 3 paths).

## Log

- L1 (user, verbatim, 2026-10-30): "https://docs.victoriametrics.com/anomaly-detection/ui/ Estamos lacking la VM UI? o nada de UI para el vm setup? explore!"
- L2 (user, verbatim, 2026-10-30): "pero cual es mas ROI? empezar un deploy de vmanomaly o aprovechar vmui? No quiero hacer algo innecesario. Pero quiza el ROI de vmanonamly es muy worth-it y grande."
- L3 (user, verbatim, 2026-10-30): "dale, planeá el ODD y crea la ADR y/o docuemtna la decision de NO vmanonmaly y SI vmui."
- L4 (decision, 2026-10-30): exploration verdict — vmui exists embedded (`:8428/vmui`, unexposed: only HTTPRoute is `grafana.homelab.local`); vmanomaly entirely absent (no manifests, no `:8490`, no schemas). ROI: vmui ~zero cost (route + CNP lane, no new workload) vs vmanomaly real cost (ML Deployment + writer cardinality + tuning) against static-threshold alerts with no demonstrated fatigue. Route: direct inline (docs-only, ≤2 areas; no scout trigger).
- L5 (evidence, 2026-10-30): worktree `wt switch --create docs/vmui-vmanomaly-decision --base forgejo/main --no-cd`, base `1f016f3c`; branch private (new, unpushed) per update-strategy rule 4. Next free NNN verified against base: max is `104-cnpg-class-governance-backup-ownership.md` → new ADR takes 105.
- L6 (evidence, 2026-10-30): ADR-105 + INDEX row written; `check-adr.sh --base forgejo/main` PASS 7/7 (103 files, 102 rows); `check-base-integrity.sh --base forgejo/main --all` PASS (ancestry + tree-drift, 0 behind).
- L7 (evidence, 2026-10-30): work-unit commit `docs(adr): expose embedded vmui, defer vmanomaly (ADR-105)` (3 files, +88; identity in Engram mirror + session report). Post-commit gates re-run: check-adr PASS 7/7, base-integrity PASS (1 ahead, 0 behind, no overlap). Slice total 88 insertions — under the ~400 budget, single-pr stands. No push (user-gated T5).
- L8 (evidence, 2026-10-30): user authorized push+PR; pushed `docs/vmui-vmanomaly-decision` to `forgejo`; PR #232 `https://forgejo.athanor.local/forgejo_admin/athanor/pulls/232` (label `type:docs`). Merge pending fresh-session review — never from the execution session.
