# fix/geo-helm-stalled — recover stalled geo HelmReleases

Status: Closed
Lane: ~/workspaces/homelab.fix-photon-wait-loop — continuation branch off forgejo/main after PR #749 merged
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

S9 — "nc: nominatim.geocode.svc.cluster.local (10.43.128.168:5432): No route to host" (kubectl debug with Photon identity, after the CNP fix was live).

S10 — "127.0.0.1:5432 - accepting connections" inside the Nominatim pod; PostgreSQL is running there.

S11 — Live Service `geocode/nominatim` exposes only `[{"name":"http","port":8080,"protocol":"TCP","targetPort":8080}]` — the real blocker for Photon.

S12 — "Exception in thread \"main\" org.codelibs.opensearch.runner.OpenSearchRunnerException: ensureYellow timed out, cluster state:"

S13 — "SIZE 3.7G /data/photon_data" measured on the rebuilt index; Photon 1.3 has a hardcoded 30 s `ensureYellow()` wait and no CLI parameter for it (upstream PR komoot/photon#866 left it unmerged).

S14 — The in-process retry loop is self-defeating: each 30 s `serve` attempt kills and restarts shard recovery, so shards stay `INITIALIZING` forever. The bundled `org.codelibs.opensearch.runner.OpenSearchRunner` main can keep the cluster alive independently and Photon can use `-transport-addresses`.

## Tasks

- T1 [x] Lane abierta + ODD base como commit #1
- T2 [x] Live mutation: `flux reconcile helmrelease nominatim -n geocode --force`, then prove `Ready=True` / `Stalled=False` from the HelmRelease status
- T3 [x] Live mutation: `flux reconcile helmrelease valhalla -n routing --force`, then prove `Ready=True` / `Stalled=False` from the HelmRelease status
- T4 [x] Endpoint-by-effect probe: tiles, geocode, routing, suggest and viewer through their internal routes
- T5 [x] Local L1-L4 gates + `scripts/check-base-integrity.sh --base forgejo/main --all` (contract/workload INCOMPLETE recorded, not hidden)
- T6 [x] Docs/ODD closeout in `docs/geo-closeout`
- T7 [x] Cherry-pick the existing `fix/photon-cnp-label` commit into this lane (S6-S8)
- T8 [x] Post-merge Flux applied the corrected `nominatim-cnp`; verified selector includes `app.kubernetes.io/name=photon`
- T9 [x] Re-ran endpoint probes; suggest stayed empty until the startup fix landed
- T10 [x] PR #712: CI 16/16 green, merged at `forgejo/main` `43bc05ae`; post-merge testing recorded INCOMPLETE where fail-closed
- T11 [x] Diagnose remaining Photon failure: Service lacks 5432 (S9-S11), not a CNP problem anymore
- T12 [x] Added `pgsql:5432` to the Nominatim container and Service in PR #728
- T13 [x] PR #728 merged with the Service port; Photon reached `Connection refused` → then a populated index, proving the Service fix
- T14 [x] PR #745 committed the retry loop; discarded after live evidence
- T15 [x] PR #745 published and merged; final API proof landed with PR #750
- T16 [x] PR #745 merged the retry loop; live evidence proved it resets recovery every 30 s and cannot reach yellow
- T17 [x] PR #749/#750 run sibling OpenSearchRunner with `until curl … wait_for_status=yellow&timeout=10m`, then serve via `-transport-addresses`
- T18 [x] PR #750 merged at `forgejo/main` `b52c9e386`; API returned HTTP 200 with 15 features for `Santa Fe`
- T19 [x] Live cleanup: removed the temporary `replica-tuner` sidecar and force-reconciled Photon to `Ready=True / Stalled=<none>`
- T20 [x] Final sweep: four HelmReleases Ready, four HTTPRoutes Accepted/Resolved, all four endpoints returned real data

Route: T2-T3 are live mutations authorized by S1 and recorded here before execution; read-only kubectl/curl needs no ceremony. No push, PR or merge in this lane without the operator's explicit `mergeá`/`apruebo` token. `forgejo` is the only remote for this branch. No secrets are read, printed or derived.

## Log

L1 — user 2026-11-19 verbatim: "podes proseguir Con la ejecución de OpenStreetMaps Infrastructure Setup y todo ese setup de local self hosting deployment de Foss Maps?"

L2 — 2026-11-19 reconciliation: the geo feature branches are already present in the local `forgejo/main` ref except `feat/photon-suggest`; this lane does not reimplement them. Live read-only census found four Running pods and HelmRelease failures quoted in S2-S4. `tiles`, `geocode`, `suggest` and `routing` HTTPRoutes exist; `suggest.athanor.local/api?q=Ciudad%20Ev` already returned HTTP 200.

L3 — 2026-11-19 live-operation ceremony: the operator authorized end-to-end execution in L1. The two `--force` reconciles are recorded in T2/T3 before execution; they target only the two named HelmReleases. No deletes, no prune, no unrelated workload mutation, no remote publishing.

L4 — 2026-11-19 Photon gap: endpoint-by-effect returned HTTP 200 with zero features for four queries. Previous pod logs show S6 and S7. Live `nominatim-cnp` lacks the app label documented in S8. The existing `08a5291d6` fix is adopted into this lane; the corrective `kubectl apply` of `apps/geocode/base/networking/cnp.yaml` is recorded in T8 before execution. Scope: one CNP change and one Photon import restart, no other workload mutation.

L5 — 2026-11-19: the manual `kubectl apply` was reverted by Flux reconciliation from `main`; the live selector still lacks the app label and the restarted Photon still reports `Import Date: null` with zero features after 60 probes. Decision: do not fight the reconciler. The CNP fix lands through this PR; T8 becomes an explicitly post-merge step, followed by T9 and post-merge testing. Operator authorized push/PR/merge/post-merge in this turn.

L6 — user 2026-11-19 verbatim: "dale, seguí, ejecutá de punta a punta todo, crea PR, merge, post-merge + testing, etc" and later "fijate, creo que ya esta verde". These authorize the full delivery chain, not a stop.

L7 — 2026-11-19: PR #712 merged with 16/16 checks green. Flux applied the CNP label, but the reimport still failed with S9. `kubectl debug` with Photon identity proved S9; Nominatim itself answers S10; the live Service is S11. The CNP fix was necessary but not sufficient.

L8 — 2026-11-19: operator approved deleting the derived `/data/photon_data` directory. First delete failed because the running OpenSearch process recreated it before restart; the corrected scale-down/helper-pod/scale-up sequence still hit S9. No further destructive action is needed to diagnose the Service gap. This continuation adds the Service port; the index rebuild happens after that fix is live.

L9 — 2026-11-20: PR #728 merged; the Service exposes `pgsql:5432` and Photon identity reaches it. The import then completed and produced a 3.7 GB index, but `serve` now dies in `ensureYellow timed out` (S12-S13) before the HTTP listener opens. Runtime patches (sidecar, command loop) were reverted by Flux, proving the fix must be committed.

L10 — 2026-11-20 user verbatim: "ejecuta todo lo que sigue, ya se fixeo CI". The retry fix is committed to this lane; no further index wipe is authorized or needed — the existing index is preserved and only the serve path changes.

L11 — 2026-11-20: PR #745 merged and Flux applied the retry command, but ~60 attempts over one hour never reached yellow; OpenSearch logs show all five primaries stuck at `INITIALIZING / fetching_shard_data` because every attempt aborts recovery at 30 s. PR #749 added the packaged OpenSearchRunner as a sibling process, but its single `curl` health check exits under `set -e` on the first `connection refused` and kills the runner before startup.

L12 — 2026-11-20: this continuation wraps the health check in `until … sleep 2`, so connection refused is a retry, not a fatal shell exit. The derived index is still not wiped.

L13 — 2026-11-20 independent verification (gentle-ai-verify): scope/secrets/CNP/Service/startup/API checks PASS; `HTTP_CODE=200`, `features=15`, OpenSearch `green` with 5 active shards and 0 unassigned. Caveats: Forgejo merge commits are unsigned (pre-existing server behavior), the temporary `replica-tuner` sidecar survives in the live Deployment as GitOps drift, and `photon` HelmRelease still shows stale `Ready=False` although its pod and API are healthy. The exception to full PASS is the unsigned server-side merge provenance, not the authored commits. This branch records the final state and authorizes T19 as cleanup of the session-created sidecar plus one `--force` reconcile of the named HelmRelease; no index wipe, no unrelated workload mutation.

L14 — 2026-11-20 final state: sidecar removed, `photon` HelmRelease `Ready=True / Stalled=<none>` after `flux reconcile --force`, and all four geo endpoints verified: tiles 200 through Authelia, geocode `Santa Fe, Argentina`, Valhalla `status=0 / 4.786 km / 581.442 s`, and suggest `Ciudad Evita`. Four HelmReleases Ready and four HTTPRoutes Accepted/Resolved. Tracker closed here; the broader Google Maps FOSS replacement setup remains in execution by the operator and is out of this tracker's scope.
