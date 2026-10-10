# Forgejo Runner Declare 403 Saga — Triple Root Cause

**Date:** 2026-10-10
**Branch:** `feature/forgejo-runner-enhancements-2`
**Status:** Resolved (runner Online, jobs flowing)

---

## Symptom

`forgejo-runner` CrashLoop: `fail to invoke Declare error="permission_denied: 403 Forbidden"`, never Online. Four stale registrations in Forgejo UI.

## Cause 1: Credential-row churn (12 rows)

Repeated re-registers (UI, offline CLI, Admin API) created a dozen rows;
the pod chased stale pairs. Fixed with a strict ceremony: one live row
(`athanor-runner-01`), full-set Bao put, ESO force-sync, pod restart.
Verified delivery three times via sha256 comparison of issued pair vs
in-cluster files (hashes only, never values). Naming locked in
`docs/conventions/forgejo-runner-naming.md`.

## Cause 2: CNP ingress selector matched nothing

`forgejo-server-app-cnp` allowed `:3000` from pods labeled
`app.kubernetes.io/name: forgejo-runner`, but real pods carry the
chart-generated `forgejo-runner-forgejo-runner-hr`. Direct Service traffic
died silently while gateway traffic (separate rule) worked. Fixed to
namespace-only match per ADR-040. Lesson: an allow rule that matches zero
pods is a deny rule with good PR.

## Cause 3: Gateway breaks gRPC Declare

Through the Cilium Gateway (Envoy), every valid pair got HTTP 403 on
`Declare` while browser/REST worked. Direct `http://forgejo-forgejo-http:3000`
declared successfully with the same pair. Decision recorded in ADR-069:
CI traffic goes direct Service, never Gateway.

## Incidental finds

- Stub upstream `192.168.100.242` (Blocky LB) times out from pods; working
  lookups came from cache. `hostAliases` was a correct emergency bypass,
  removed once the direct URL landed.
- Flux HelmRelease went Stalled (retries exhausted) while the daemon
  crashlooped: no Flux upgrade can ever roll out until pods go Ready.
  Break-glass `kubectl patch` on the Deployment, then commit before
  reconciling — Flux once deployed stale `main` over the fix.
- v13 daemon has no `--token` flag; `--token-url=file://` is the only shape.
- Server logs zero Declare lines even at Debug; `action_runner` uses
  `token_hash`+`token_salt`, soft-delete via `deleted` timestamp.
- `forgejo-cli actions` and `tea actions` cannot delete runners; Admin API
  `DELETE /admin/actions/runners/{id}` (numeric id) is the only path.
- Runner 13.2.0 is the newest that exists; there is no 15.x to upgrade to.

## Follow-ups (NOT this fix)

- Rotate the admin password (leaked into chat) + `forgejo-db-creds`
  seen during DB forensics.
- Capacity bump to 2 rides the merged HelmRelease.
- Gateway gRPC behavior still unexplained (networking track).
- Stub upstream `.242` health (networking track).
