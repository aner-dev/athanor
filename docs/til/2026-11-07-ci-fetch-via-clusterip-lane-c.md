# TIL 2026-11-07 — CI fetch via ClusterIP IP literal (LANE-C)

## Symptom

- All 13 gate jobs fail at the same point without ever starting steps: the
  runner daemon's `git ls-remote https://forgejo.athanor.local/...` times out
  after ~133s (`unable to probe object format for ...`).
- Meanwhile the daemon polls fine (`UpdateTask` 200 in ~9ms over
  ClusterIP:3000) and the gateway answers 200 from outside the cluster.
  Same-host-OK / pod-dead asymmetry, same signature as the Envoy-leg outage.

## Root cause (proven, three links)

1. The daemon fetches short-form `uses:` (our vendored
   `forgejo_admin/athanor/.forgejo/actions/checkout@main`) from an address
   the SERVER dictates: task `default_actions_url` ← `[actions]
   DEFAULT_ACTIONS_URL` (runner source `internal/app/run/runner.go:257`).
2. The runner attaches its job token ONLY when its own address equals the
   server's address, compared as plain strings
   (`actionHostedOnSameInstanceAsWorkflow`), and scopes the auth header to
   that exact URL (runner `act/common/git/git.go:527`).
3. No override exists on either side: Forgejo v17.0.1 builds `clone_url`
   from `[server] ROOT_URL` with no per-runner knob (`[actions]` has no URL
   key, `LOCAL_ROOT_URL` is internal-only), and client-side `git
   url.insteadOf` cannot substitute — it does not match URLs carrying
   credentials (measured locally C1/C2) and would drop the scoped auth
   header anyway (anonymous git/API measured 401).

## Fix (LANE-C, branch `fix/gateway-envoy-repair`, commits `7b413b6e`+`c3b1203c`)

- Server `DEFAULT_ACTIONS_URL` + runner `--url` :=
  `http://10.43.122.247:3000` (the ClusterIP IP literal — the only form that
  is reachable from the pod netns AND from host podman without cluster DNS
  (Blocky answers NXDOMAIN for `*.svc.cluster.local`, re-measured) AND
  string-identical for the token gate).
- Verified with one real re-run against an ephemeral live patch (run 594:
  13/13 success, 0 daemon errors), live reverted the same session;
  production changes only via merge.

## Design: what this obliges

1. **Coupling**: re-pin both knobs if `forgejo-forgejo-http` is ever
   recreated with a new ClusterIP (same class as the Blocky DNS pin).
   Follow-up: freeze it via `spec.clusterIP`.
2. **Revert condition**: both knobs back to `https://forgejo.athanor.local/`
   when the Envoy gateway leg is fixed (upstream `cilium/cilium#49784`).
3. **Alert gap** (covered 2026-11-07): `scripts/check-ci-fetch-route.sh`
   (`mise run ci:fetch-route`, daily cron while the event unfolds) watches
   pin-drift, daemon `ls-remote` failures and stalled scans; external ntfy
   sink, report-only.

## Repro / verify

- `fj-ex actions jobs --run-index <N>` → all `waiting`, daemon log repeats
  `ls-remote failed ... after 133s`.
- `kubectl -n forgejo-runner logs deploy/forgejo-runner | rg 'repo is'` →
  the two URLs in the task line must be identical.
- Post-fix: same log line shows both URLs = the ClusterIP literal; a
  `failed-only` rerun goes 13/13.
