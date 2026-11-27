# EXTRA fallout: hubble-relay, eso-webhook, manager app

Three live-cluster findings surfaced by the synthetic-probe-blindness program
(#1014). Diagnose each from evidence, then fix. personal-site is EXPLICITLY
OUT OF SCOPE (deferred by operator — touch nothing there).

## Specs

- S1 (hubble-relay): `hubble-relay-…: 65 restarts lastState=Completed/exit 0`.
  Its VMProbe read 0 while the relay was Ready. Find why it restarts and stop it.
- S2 (eso-webhook): `external-secrets-webhook ~64x restarts` and still climbing.
  Find the restart cause and stop it.
- S3 (manager app): unknown manager `app` reverted the cnpg VMProbe live at
  19:16Z (seen in managedFields; Flux layers were suspended at the time).
  Identify what `app` is, why it writes VMProbes, and stop the fight.
- NON-GOAL (operator verbatim): `personal-site dejalo para despues, no hagas nada`.

## Tasks

- T1 → S1: diagnose hubble-relay restarts (scout A, read-only). Route: explore.
  VERDICT 2026-11-26 (proven live): kubelet probe-kill on boot-correlated
  NOT_SERVING (relay health gates on peer connectivity; agent/CoreDNS absent
  on cordoned boots → 70s startup / 120s liveness budgets → SIGTERM → clean
  exit 0, ~2.5min/cycle, 8-12/boot, 0/h otherwise). Post-merge rollout reset
  the counter (current pod 0 restarts, Ready). NO MANIFEST CHANGE: widening
  probe budgets only delays an unwinnable wait (no peers = nothing to serve)
  and touches core-CNI liveness semantics with no regression test — closed
  with written reason; datapath-container-health-rule already watches it.
- T2 → S2: diagnose eso-webhook restarts (scout B, read-only). Route: explore.
  VERDICT 2026-11-26 (proven live): chart-default lookahead 2160h vs ≤30d
  leaves → `certs are not valid at now + lookahead` at EVERY 5m check →
  Completed/0 → 673 restarts Nov 24-26 (pod age Nov 20, 5m/cycle math exact).
  No renewal can satisfy a 90d lookahead with 30d leaves — permanent until the
  knob moves. FIX: webhook.lookaheadInterval=168h (inside the 10d renew
  window) + ExternalSecretsWebhookRestartLoop alert (the generic >3/15m rule
  sits exactly at a 5m loop's rate and never paged).
- T3 → S3: identify manager `app` + VMProbe fight (scout C, read-only). Route: explore.
  VERDICT 2026-11-26 (proven live, --show-managed-fields): `app` owns ONLY
  f:status (vm-operator status writer, distroless /app UA); kustomize-controller
  owns all of f:spec; live spec == repo spec. NO FIGHT. The 19:16Z flip is
  unattributed (no audit log — declared unknown); fix = §6 ownership row in
  vm-crd-standard.md so the next forensics read is instant.
- T4 → S1-S3: fix per diagnosis (workers, disjoint surfaces, one commit per area).
- T5 → S1-S3: verify by effect live + gates + PR.

## Log

- L1 (operator, verbatim): `limpiá. 2: personal-site dejalo para despues, no hagas nada. pero, Podés encargarte del resto de los tres extra que quedan con multi-agentic execution y fixing en paralelo haciendo el deep analysis necesario previamente? Quiero fixear todo. ejecutá`
- Lane: `fix/extra-fallout` off `forgejo/main` (f365e4959 at cut). Scouts run
  read-only: kubectl get/describe/logs/events only, never apply/edit/patch live;
  never print Secret .data, SOPS blobs, or tokens (name refs only).
