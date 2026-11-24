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

- [x] T1 — S1-S2: tracker abierto como commit #1 `db4977fe`; route `inline`.
- [x] T2 — S1: el manifest ya coincidía con el live route en `forgejo/main`; se fijaron 3 filas Navidrome en `tests/gateway-l7/expected-routes.yaml`; commit `4ca767d7`.
- [x] T3 — S1, S3-S5: client-password path portado (CronJob + ExternalSecret + CNP + kustomization + contract + probe + ODD L9-L15). **Risk: item 2 (security/secrets)** — commit propio `3d1c70cd`.
- [x] T4 — S1: probe 54/0, kustomize 4/0, kubeconform 23 válidos/0 inválidos, check-namespaces PASS, validate-secrets-contract PASS; evidencia en L6.
- [ ] T5 — S1: push `forgejo fix/navidrome-edge-auth` y PR con template, `type:bug`, assignee `forgejo_admin`, título con sufijo `[fix/navidrome-edge-auth]`; evidencia a appenderse en L7.

## Log

- L1 (original request, verbatim): "dale, ejecutá el siguiente slice y todo lo que sigue".
- L2 (live route evidence, 2026-11-24): `kubectl -n media get httproute navidrome -o yaml` has parentRefs `internal-gateway/http` and `internal-gateway/websecure`; rules `/rest` + `/share` remove `Remote-User`, `Remote-Groups`, `Remote-Email`, `Remote-Name`; rule `/` uses `ExternalAuth` → `authelia-authelia:9091/api/authz/ext-authz/`. The file on `main` has only `websecure` and one catch-all rule: GitOps drift.
- L3 (live auth evidence, 2026-11-24): contract `k8s/media/navidrome/client` applied and converged; Secret `media/navidrome-admin` has 3 keys; CronJob `navidrome-set-client-password` is `suspend: true`; final Job `navidrome-set-client-password-r1795523595` succeeded with `status=already_set`; Subsonic ping with the OpenBao payload returned `status=ok`; operator confirmed Supersonic Desktop login with username `authelia`.
- L4 (secrets boundary): no credential value enters the repo, chat, argv or probe output. OpenBao path names and Secret key names only. Temporary staged files were shredded after rotation.
- L5 (delivery shape): cuatro commits GPG-signed en un único PR: `db4977fe` tracker, `4ca767d7` L7 map, `3d1c70cd` behavior/Risk item 2 (529 líneas), `8ca94d5f` docs/config (413 líneas). Los dos work units pasan el umbral de ~400 por 129 y 13 líneas respectivamente; después de un pase honesto de slicing no hay división cohesiva adicional sin separar docs del comportamiento o el probe del Job, así que se registra `size:exception` y se acepta bajo la autorización del operador para "ejecutar el siguiente slice y todo lo que sigue". Rollback por commit: revertir `8ca94d5f` quita docs/config, revertir `3d1c70cd` quita el Job y el payload contract, revertir `4ca767d7` quita los pins del L7 map; `db4977fe` es solo el tracker.
