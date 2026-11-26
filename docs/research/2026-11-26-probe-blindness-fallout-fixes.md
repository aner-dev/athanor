# Fixes catalogue: synthetic probe blindness (#1014) + EXTRA fallout (#1018)

Chain: the blindness program (`odd/tasks/synthetic-probe-blindness.md`) closed
45→3 blind probes; its three leftover findings got their own lane
(`odd/tasks/extra-fallout.md`) with 3 parallel diagnosis scouts. Personal-site
stayed out of both by operator order. Sibling catalogue (same day, log pillar):
`2026-11-26-observability-logs-pipeline-fixes.md`.

| # | Finding | Fix | PR / merge | Proof |
|---|---------|-----|------------|-------|
| 1 | 45/54 `probe_success==0` (up-but-lying; every down rule keyed on `up{}`) | staticConfig shapes, pod/ns egress lanes, honest paths, retirements with reason, `SyntheticProbeBlindDebt` | #1014 (27+1 commits, one per ns) | VMSingle: 54→43 series, blind 45→3 (auth-vip watcher + personal ×2 target-down); flux 4×1 stable |
| 2 | hubble-relay 65 restarts Completed/0 | NONE (written reason): boot-correlated probe-kill (NOT_SERVING w/o peers → 70s/120s budgets → SIGTERM → clean 0); post-merge rollout reset counter (0, Ready); widening budgets only delays an unwinnable wait on core-CNI liveness | #1018 (docs only) | live pod 0 restarts; datapath-container-health-rule already watches it |
| 3 | eso-webhook 673 Completed/0 restarts, climbing | `webhook.lookaheadInterval: 168h` (chart default 2160h vs ≤30d leaves = exit at every 5m check; no renewal can satisfy now+90d) + `ExternalSecretsWebhookRestartLoop` (>10/h; the generic >3/15m sits exactly at a 5m loop's rate) | #1018 | post-merge: pod rolls, counter freezes, alert loads silent (T5 evidence in lane) |
| 4 | unknown manager `app` reverting cnpg VMProbe | NONE on the object (written reason + `vm-crd-standard.md` §6): `app` owns only `f:status` (vm-operator distroless `/app` UA); `kustomize-controller` owns all `f:spec`; live==repo. The 19:16Z flip unattributed (no audit log) | #1018 (docs only) | `--show-managed-fields` on all 26 VMProbes |

## Protected objects (never written by these lanes)

`apps/personal-site/` (operator-deferred, both lanes); live cluster state beyond
read-only `kubectl get/describe/logs/events` (all writes via Flux); Secret
`.data`, SOPS envelopes, tokens (named, never printed); the SOPS L2/L3 gate
(red on main, other lane's debt — reported, not fixed here).

## Explicit non-changes (decided, not forgotten)

- hubble-relay probe budgets: rejected (Risk 3+6, unwinnable wait).
- Generic restart threshold `>3/15m`: untouched (shared, would reprice noise for
  every workload); dedicated slow-loop arm instead.
- ESO leaf `duration`: untouched (30d leaves are the role cap working as
  designed; the defect was purely the consumer-side lookahead).
- Postmortem: none (no outage — `failurePolicy: Ignore` contained the webhook
  loop to degraded validation; ESO controller kept syncing).
- `AGENTS.md`: no change — every rule used (lane naming after gate rejection,
  merge-token discipline, suspend/resume order, read-only recon, per-target
  grants) already exists; the scout-no-shell gap is harness-side, blessing
  red-gate merges in standing policy would be wrong.
- New skills: none — `fix-docs` routing worked; cert-lookahead arithmetic and
  the forensics pattern are TIL-sized, not skill-sized; the §6 table is their
  normative home.

## Observability gaps closed by this chain

`SyntheticProbeBlindDebt` (blind>3/30m), `ExternalSecretsWebhookRestartLoop`
(slow loops), TIL-index orphan repaired, §7 closure record, three TILs +
Engram topics (`synthetic-probe-blindness-2026-11-26`,
`fluxinstance-namespace-ownership`, `eso-webhook-lookahead-2026-11-26`,
`managedfields-app-vm-operator`).
