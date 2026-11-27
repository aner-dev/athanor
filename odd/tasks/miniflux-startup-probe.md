# Miniflux startup probe — post-merge fix

After #814 merged, Flux reconciled and the pod has 512Mi, but Miniflux still never reaches Ready. Evidence shows the kubelet kills the container ~90s after start (`exit 143`, liveness 20+30x3) while first-boot migration has not finished; `miniflux -migrate` via exec is killed with 137 when that restart happens. Fix: add a startupProbe with a 300s window so liveness/readiness wait for the app to listen.

Status: Active. Date: 2026-11-22 (last Status change).
Branch `fix/miniflux-startup-probe` from `forgejo/main` `153c06d78` (base moved after #814). Delivery: `single-pr`. Test runner: local render/schema gates + live post-merge probe.
Lane: L2-L3 local for the manifest change; live verification read-only after merge.

## Problem

Pod `miniflux-...` is `0/1 Running` with restarts every ~90s. `lastState.terminated.reason=Error exit=143`, matching liveness SIGTERM, not OOM. `kubectl top` shows 8Mi used against 512Mi. Postgres `public` still has 0 tables because migration is interrupted by the restart. The current probes have no startupProbe; liveness starts at 20s and kills after three 30s failures.

## Specs

- **S1** User request, verbatim: "mergeá, tira post-mrege y testing". Check: post-merge probe completes and UI is reachable or the next blocker is explicit.
- **S2** Evidence: liveness `20+30x3` kills at ~90s; `lastState exit=143`; no startupProbe. Check: startupProbe exists with `periodSeconds: 10`, `failureThreshold: 30` (300s window) on `/health:8080`.
- **S3** Scope: only Miniflux probe shape; no live manual patch, no migration command in this PR, no secret values. Check: values diff limited to probes block.

## Tasks

- T1 [x] S1-S3 — Open lane and tracker. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-startup-probe/handoff/t1-lane.md`.
- T2 [x] S2-S3 — Add startupProbe to Miniflux container. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-startup-probe/handoff/t2-startup-probe.md`.
- T3 [x] S1-S2 — Local gates. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-startup-probe/handoff/t3-gates.md`.
- T4 [ ] S1-S3 — Commit, push, PR; no merge. Route: inline. Commit identity: pending.

## Log

- L1 (user, verbatim, 2026-11-22): "mergeá, tira post-mrege y testing".
- L2 (evidence, 2026-11-22): PR #814 merged, `forgejo/main` d6adee3a3 then moved to 153c06d78. Flux reconciled d6adee3a; pod still 0/1, 4 restarts, `lastState Error exit=143` at 90s, memory 8Mi/512Mi, DB tables 0, no startupProbe. Root cause: liveness kills before first-boot migration finishes.
- L3 (state, 2026-11-22): T1 `odd/miniflux-startup-probe/handoff/t1-lane.md`, T2 `odd/miniflux-startup-probe/handoff/t2-startup-probe.md`, T3 `odd/miniflux-startup-probe/handoff/t3-gates.md`. Local gates green; live probe waits for merge.
