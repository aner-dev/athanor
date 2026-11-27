# Miniflux resources — post-merge OOM fix

After PR #810 merged, Flux reconciled and `RUN_MIGRATIONS=1` reached the pod, but Miniflux still never listened on :8080. Running `miniflux -migrate` inside the pod exited 137 (OOMKilled) against a 256Mi limit. This fix sizes the workload per `docs/conventions/hardware-limits.md` "Pequeño": 200m/256Mi requests, 500m/512Mi limits.

Status: Active. Date: 2026-11-22 (last Status change).
Branch `fix/miniflux-resources` from `forgejo/main` `33ac1542699e896b2063a2bb374f7fb25ac0d4a9`. Delivery: `single-pr`. Test runner: local render/schema gates + live post-merge probe.
Lane: L2-L3 local for the manifest change; live verification read-only after merge.

## Problem

Pod `miniflux-...` remains `0/1 Running`, readiness/liveness fail on :8080, `pg_stat_activity` shows no Miniflux connection and `public` has 0 tables. `kubectl exec ... miniflux -migrate` exits 137; the container limit is 256Mi. Official startup needs enough memory for migrations before the HTTP listener starts.

## Specs

- **S1** User request, verbatim: "mergeá, tira post-merge y testing." Check: PR merged, post-merge probe run, UI either proven or next blocker named.
- **S2** Evidence: `miniflux -migrate` exit 137 with `limits.memory: 256Mi`; zero tables in Postgres. Check: new limit 512Mi and request 256Mi per hardware-limits "Pequeño".
- **S3** Scope: only the Miniflux container resources. No live manual resource patch, no schema command in this PR, no secret values. Check: values diff limited to resources block.

## Tasks

- T1 [x] S1-S3 — Open lane and tracker. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-resources/handoff/t1-lane.md`.
- T2 [x] S2-S3 — Resize resources in HelmRelease values. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-resources/handoff/t2-resources.md`.
- T3 [x] S1-S2 — Local gates. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-resources/handoff/t3-gates.md`.
- T4 [ ] S1-S3 — Commit, push, PR; no merge. Route: inline. Commit identity: pending.

## Log

- L1 (user, verbatim, 2026-11-22): "mergeá, tira post-merge y testing."
- L2 (evidence, 2026-11-22): PR #810 merged (`forgejo/main` 33ac15426). Flux reconciled to `sha1:33ac1542`, pod still 0/1 with 4 restarts, HelmRelease status `Deployment/miniflux/miniflux status: Failed`. `miniflux -version` = 2.3.5; `miniflux -migrate` exit 137; DB `public` tables = 0; container limit 256Mi.
- L3 (decision, 2026-11-22): Apply hardware-limits "Pequeño" preset to Miniflux container; gost stays Nano.
- L4 (state, 2026-11-22): T1-T3 done. Explicit citations: T1 `odd/miniflux-resources/handoff/t1-lane.md`; T2 `odd/miniflux-resources/handoff/t2-resources.md`; T3 `odd/miniflux-resources/handoff/t3-gates.md`. Local gates all green; live probe waits for merge.
