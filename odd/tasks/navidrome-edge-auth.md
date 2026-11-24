# Feature: Navidrome edge auth reconciliation + client-password GitOps

Status: Active. Date: 2026-11-24. Lane: `fix/navidrome-edge-auth` from `forgejo/main@68867d1c7`.
Delivery: `ask-on-risk`. Tests: `bash tests/scripts/test-navidrome-client-password-static.sh` + `scripts/validate-kustomize.sh` + `scripts/validate-kubeconform.sh`.

## Specs

- **S1** (user verbatim): "dale, ejecutá el siguiente slice y todo lo que sigue".
- **S2** (user verbatim): "deberíamos desuspender el crunch of y aplicar el contrato?".
- **S3** (user verbatim): "ya puedo abrir supersonics y... Super Sonic Desktop y loguearme?".
- **S4** (user verbatim): "el payload de la password me dice incorrecto así que podemos rotar el payload o me puedes dar el command para fechar el payload en open bow ya que el key pass exe entry de supersonic ui credentials está desactualizado".
- **S5** (user verbatim): "listo! estoy en supersonic-desktop logueado!".

## Tasks

- [ ] T1 — S1-S2: open this tracker as commit #1 before any source write; route `inline`; commit pending.
- [ ] T2 — S1: reconcile `apps/media/navidrome/base/networking/route-http.yaml` with the live HTTPRoute: two parentRefs (`http` + `websecure`), `/rest` and `/share` with `RequestHeaderModifier` stripping `Remote-*`, `/` with `ExternalAuth` to Authelia; add gateway L7 expected-route evidence; route `inline`; commit pending.
- [ ] T3 — S1, S3-S5: port the already-live client-password path into the lane: provisioning CronJob + ExternalSecret + CNP, kustomization wiring, guide, static probe, contract payload, and ODD evidence. **Risk: item 2 (security/secrets)** — owns its own reviewable commit; route `inline + worker`; commit pending.
- [ ] T4 — S1: run focused probe + local gates + base-integrity/ADR checks; route `inline`; commit evidence appended to Log.
- [ ] T5 — S1: push `forgejo fix/navidrome-edge-auth` and open PR with template body, `type:bug`, assignee `forgejo_admin`, and title suffix `[fix/navidrome-edge-auth]`; route `inline`; commit/PR evidence appended to Log.

## Log

- L1 (original request, verbatim): "dale, ejecutá el siguiente slice y todo lo que sigue".
- L2 (live route evidence, 2026-11-24): `kubectl -n media get httproute navidrome -o yaml` has parentRefs `internal-gateway/http` and `internal-gateway/websecure`; rules `/rest` + `/share` remove `Remote-User`, `Remote-Groups`, `Remote-Email`, `Remote-Name`; rule `/` uses `ExternalAuth` → `authelia-authelia:9091/api/authz/ext-authz/`. The file on `main` has only `websecure` and one catch-all rule: GitOps drift.
- L3 (live auth evidence, 2026-11-24): contract `k8s/media/navidrome/client` applied and converged; Secret `media/navidrome-admin` has 3 keys; CronJob `navidrome-set-client-password` is `suspend: true`; final Job `navidrome-set-client-password-r1795523595` succeeded with `status=already_set`; Subsonic ping with the OpenBao payload returned `status=ok`; operator confirmed Supersonic Desktop login with username `authelia`.
- L4 (secrets boundary): no credential value enters the repo, chat, argv or probe output. OpenBao path names and Secret key names only. Temporary staged files were shredded after rotation.
