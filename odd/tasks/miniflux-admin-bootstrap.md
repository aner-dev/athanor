# Miniflux admin bootstrap — ESO path

The Miniflux UI is live and healthy, but Postgres has 0 users. The operator chose the OpenBao/ESO contract path and staged the credential files. The ceremony wrote the values and converged, but the contract gate failed with `missing-manifest` because the declared consumer `apps/miniflux/base/security/external-secret.yaml` did not exist yet. This lane adds that projection and the `CREATE_ADMIN=1` env.

Status: Active. Date: 2026-11-22 (last Status change).
Branch `feat/miniflux-admin-bootstrap` from `forgejo/main` `a8dc1a7805abb975d78f3c9344705d0df7a5d2d6`. Delivery: `single-pr`. Test runner: contract validate/audit + local render/schema gates + live post-merge `users > 0` and UI probe.
Lane: L2-L3 local for manifests; live read-only verification after merge.

## Problem

`kubectl -n miniflux exec miniflux-db-1 -- psql ... select count(*) from users` → 0. The UI behind Authelia works but Miniflux has no local account. `contracts/contract.yaml` already has the `k8s/miniflux/miniflux` admin entry in the previous lane, and OpenBao holds the two human-ceremony values; the missing piece is the ESO projection and the bootstrap env.

## Specs

- **S1** Operator choice, verbatim: "Contrato OpenBao/ESO" and confirmation "Done!". Check: ExternalSecret + env are committed and the admin exists post-merge.
- **S2** Prior gate failure, verbatim: "ERROR missing-manifest: miniflux/miniflux-admin: contract payload has no manifest and is not on the allowlist". Check: `apps/miniflux/base/security/external-secret.yaml` exists with name/target `miniflux-admin`.
- **S3** Secret boundary: no value in repo, chat or argv; only `secretKeyRef` names and ESO `remoteRef` properties. Check: validate-secrets-contract and bao:audit PASS.
- **S4** Bootstrap env: `CREATE_ADMIN=1`, `ADMIN_USERNAME` and `ADMIN_PASSWORD` from the projected Secret. Check: pod starts, users count > 0, `/health` 200, external 302 → Authelia.
- **S5** No merge in this lane. Check: PR opened; review + human token pending.

## Tasks

- T1 [x] S1-S5 — Open lane and tracker. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-admin-bootstrap/handoff/t1-lane.md`.
- T2 [x] S1-S3 — Apply the approved proposal through the broker in this lane. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-admin-bootstrap/handoff/t2-contract.md`.
- T3 [x] S1,S4 — Add ExternalSecret, env and kustomization entry. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-admin-bootstrap/handoff/t3-eso-env.md`.
- T4 [x] S1,S3 — Run contract validate/audit and local gates. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-admin-bootstrap/handoff/t4-gates.md`.
- T5 [ ] S1,S5 — Commit, push, PR; no merge. Route: inline. Commit identity: pending.

## Log

- L1 (operator, verbatim, 2026-11-22): "Contrato OpenBao/ESO" / "Done!" — approved the diff shown by `contract:apply --dry-run` and staged `/tmp/miniflux-admin-username` and `/tmp/miniflux-admin-password` out of chat.
- L2 (evidence, 2026-11-22): `contract:ceremony --resume --approved-diff` with root token wrote the OpenBao record, converged, and passed offline/live audit; step [e] then failed only with `missing-manifest` for the declared consumer. No secret value was printed.
- L3 (state, 2026-11-22): Explicit handoffs T1 `odd/miniflux-admin-bootstrap/handoff/t1-lane.md`, T2 `odd/miniflux-admin-bootstrap/handoff/t2-contract.md`, T3 `odd/miniflux-admin-bootstrap/handoff/t3-eso-env.md`, T4 `odd/miniflux-admin-bootstrap/handoff/t4-gates.md`. Contract gate and bao:audit now PASS with the manifest present.
