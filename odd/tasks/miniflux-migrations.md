# Miniflux first-boot migrations — post-merge fix

After PR #792 merged, the workload reconciled but the Miniflux container never listens on :8080; readiness/liveness fail and the HelmRelease is NotReady. Official docs require `RUN_MIGRATIONS=1` on first boot (or `miniflux -migrate`). This fix adds that env to the app-template values.

Status: Active. Date: 2026-11-22 (last Status change).
Branch `fix/miniflux-migrations` from `forgejo/main` `76f7eb23c51e9b145f7d4cccf58f04e71b1d15d4`. Delivery: `single-pr`. Test runner: local render/schema gates + live post-merge probe of `/health` and the UI path.
Lane: L2-L3 local for the manifest change; live verification is read-only against the existing cluster after the fix lands.

## Problem

`kubectl -n miniflux get pods` shows `miniflux-... 0/1 Running, 54 restarts`; `kubectl logs` is empty, `/proc/net/tcp` has no listener, and the only socket is an established connection to `miniflux-db-rw:5432`. The Gateway correctly returns 302 to Authelia, but after auth there is no backend. `flux get helmreleases -A` reports `miniflux ... False: timeout waiting for Deployment/miniflux status InProgress`.

## Specs

- **S1** User request, verbatim: "el reviewer ya mergeó todo, asi que hagamos testing, abro https:/miniflux.athanor.local? o NO vamos a tener UI de miniflux? no es asi como funciona?" Check: UI path is proven or its blocker is explicit.
- **S2** Root cause, verbatim from Miniflux docs: "Run database migrations: `miniflux -migrate` or set the environment variable `RUN_MIGRATIONS=1`". Check: HelmRelease env contains `RUN_MIGRATIONS: "1"`.
- **S3** Scope: no schema hand-run in the live pod, no secret values, no admin creation in this slice. Check: only the env key is added; admin bootstrap remains an explicit human step if Miniflux still has no users.
- **S4** Evidence: post-fix, pod Ready, `/health` 200 from inside the pod, HTTPS path returns 302 → Authelia and authenticated UI works or the remaining blocker is named. Check: recorded in Log.

## Tasks

- T1 [x] S1-S4 — Open lane and tracker. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-migrations/handoff/t1-lane.md`.
- T2 [x] S2-S3 — Add `RUN_MIGRATIONS: "1"` to the Miniflux container env. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-migrations/handoff/t2-migration-env.md`.
- T3 [x] S1,S4 — Local gates + post-merge live probe. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-migrations/handoff/t3-local-gates.md`. Live probe still pending merge.
- T4 [ ] S1-S4 — Commit, push, PR; no merge. Route: inline. Commit identity: pending.

## Log

- L1 (user, verbatim, 2026-11-22): "el reviewer ya mergeó todo, asi que hagamos testing, abro https:/miniflux.athanor.local? o NO vamos a tener UI de miniflux? no es asi como funciona?"
- L2 (evidence, 2026-11-22): PR #792 `state: merged`, head `e2e8f0d55` contained in `forgejo/main` `76f7eb23`. PR #795 is still `state: open` despite the operator's "mergeó todo" — reported, not argued.
- L3 (evidence, 2026-11-22): live read-only: DNS `miniflux.athanor.local -> 192.168.100.241`; `curl https://miniflux.athanor.local` → HTTP/2 302 to `auth.athanor.local` with valid wildcard cert; pod `0/1 Running`, 54 restarts, liveness/readiness refused on 8080, no listener in `/proc/net/tcp`, only DB connection; HelmRelease NotReady.
- L4 (state, 2026-11-22): T1-T3 done. Explicit handoffs: T1 `odd/miniflux-migrations/handoff/t1-lane.md`, T2 `odd/miniflux-migrations/handoff/t2-migration-env.md`, T3 `odd/miniflux-migrations/handoff/t3-local-gates.md`. Local gates green; live probe waits for merge.
