# fix/geo-helm-stalled — recover stalled geo HelmReleases

Status: Active
Lane: ~/workspaces/homelab.fix-geo-helm-stalled — branch fix/geo-helm-stalled off forgejo/main
Parent track: odd/tasks/decloud-geo-cal.md (architecture SSOT: docs/adr/132-decloud-geo-stack.md)

## Specs

S1 — "podes proseguir Con la ejecución de OpenStreetMaps Infrastructure Setup y todo ese setup de local self hosting deployment de Foss Maps?"

S2 — "Helm upgrade failed for release geocode/geocode-nominatim with chart app-template@5.3.0+0e13b1456564: timeout waiting for: [Deployment/geocode/nominatim status: 'InProgress']"

S3 — "Helm install failed for release routing/routing-valhalla with chart app-template@5.3.0+0e13b1456564: timeout waiting for: [Deployment/routing/valhalla status: 'InProgress']"

S4 — "Stalled=True:Failed to upgrade after 2 attempt(s)" and "Stalled=True:Failed to install after 1 attempt(s)".

S5 — Observed 2026-11-19: Deployments `geocode/nominatim` and `routing/valhalla` are both `1/1 Running`; the HelmRelease failures are historical readiness timeouts, not a current pod failure.

S6 — "Finished import of 0 photon documents. (Total processing time: 0s)"

S7 — "Caused by: java.net.NoRouteToHostException: No route to host (connect failed)"

S8 — Live CNP evidence: `nominatim-cnp` rule for port `5432` matches only `k8s:io.kubernetes.pod.namespace: suggest`, while the Photon pod carries `app.kubernetes.io/name=photon`; the existing `fix/photon-cnp-label` commit adds that label to the ingress selector.

## Tasks

- T1 [x] Lane abierta + ODD base como commit #1
- T2 [x] Live mutation: `flux reconcile helmrelease nominatim -n geocode --force`, then prove `Ready=True` / `Stalled=False` from the HelmRelease status
- T3 [x] Live mutation: `flux reconcile helmrelease valhalla -n routing --force`, then prove `Ready=True` / `Stalled=False` from the HelmRelease status
- T4 [x] Endpoint-by-effect probe: tiles, geocode, routing, suggest and viewer through their internal routes
- T5 [x] Local L1-L4 gates + `scripts/check-base-integrity.sh --base forgejo/main --all` (contract/workload INCOMPLETE recorded, not hidden)
- T6 [ ] Docs/ODD closeout after merge
- T7 [x] Cherry-pick the existing `fix/photon-cnp-label` commit into this lane (S6-S8)
- T8 [ ] Post-merge: Flux applies the corrected `nominatim-cnp`, then restart Photon import and prove non-empty `/api` results
- T9 [ ] Re-run endpoint probes after T8
- T10 [ ] Push, PR, CI, fresh review, merge, post-merge testing and worktree status report

Route: T2-T3 are live mutations authorized by S1 and recorded here before execution; read-only kubectl/curl needs no ceremony. No push, PR or merge in this lane without the operator's explicit `mergeá`/`apruebo` token. `forgejo` is the only remote for this branch. No secrets are read, printed or derived.

## Log

L1 — user 2026-11-19 verbatim: "podes proseguir Con la ejecución de OpenStreetMaps Infrastructure Setup y todo ese setup de local self hosting deployment de Foss Maps?"

L2 — 2026-11-19 reconciliation: the geo feature branches are already present in the local `forgejo/main` ref except `feat/photon-suggest`; this lane does not reimplement them. Live read-only census found four Running pods and HelmRelease failures quoted in S2-S4. `tiles`, `geocode`, `suggest` and `routing` HTTPRoutes exist; `suggest.athanor.local/api?q=Ciudad%20Ev` already returned HTTP 200.

L3 — 2026-11-19 live-operation ceremony: the operator authorized end-to-end execution in L1. The two `--force` reconciles are recorded in T2/T3 before execution; they target only the two named HelmReleases. No deletes, no prune, no unrelated workload mutation, no remote publishing.

L4 — 2026-11-19 Photon gap: endpoint-by-effect returned HTTP 200 with zero features for four queries. Previous pod logs show S6 and S7. Live `nominatim-cnp` lacks the app label documented in S8. The existing `08a5291d6` fix is adopted into this lane; the corrective `kubectl apply` of `apps/geocode/base/networking/cnp.yaml` is recorded in T8 before execution. Scope: one CNP change and one Photon import restart, no other workload mutation.

L5 — 2026-11-19: the manual `kubectl apply` was reverted by Flux reconciliation from `main`; the live selector still lacks the app label and the restarted Photon still reports `Import Date: null` with zero features after 60 probes. Decision: do not fight the reconciler. The CNP fix lands through this PR; T8 becomes an explicitly post-merge step, followed by T9 and post-merge testing. Operator authorized push/PR/merge/post-merge in this turn.
