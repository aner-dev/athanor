# Handoff T4d — debug run: CAUSA RAÍZ (no es el token)

Fecha: 2026-11-01. Pod ad-hoc `renovate-debug-20261101` (misma imagen/pinning/env que el CronJob + `LOG_LEVEL=debug`, label `app.kubernetes.io/name=renovate` para egress CNP). Autorizado por el humano (pod + secret por nombre). Primer apply falló `InvalidImageName` (digest mal copiado a mano) → pod borrado; digest exacto tomado del CronJob vivo (`...:44.199.0@sha256:76e0...550e6d9`), re-apply OK, pod `Error` en ~90s, log completo (499 líneas) capturado, pod borrado + YAML de `/tmp` eliminado.

Hallazgo (líneas 439-442, 458-461 del log):
- `DEBUG: GET https://forgejo.athanor.local/api/v1/user = (code=UNABLE_TO_GET_ISSUER_CERT_LOCALLY, statusCode=-1 retryCount=0, duration=174)`
- `DEBUG: Error authenticating with Forgejo. Check your token`
- El init mapea CUALQUIER fallo a `FATAL: Initialization error / Authentication failure`. El token nunca fue el problema: el cliente SÍ arma `/api/v1` solo (responde la pregunta abierta de T2) y llega al handshake TLS, pero no confía en la CA interna del Gateway.
- `Last used` en UI: compatible — algún intento previo completó TLS (o la marca es gruesa por día); irrelevante frente al log.

Fix (vehículo existente del repo, precedente `forgejo-runner` + `Bundle athanor-homelab-root-ca-bundle`, label-gated ADR-070):
1. `apps/renovate/base/namespace.yaml`: label `trust.athanor.io/root-ca: "true"` → trust-manager escribe el secret `athanor-homelab-root-ca-bundle` (key `ca.crt`) en ns `renovate`.
2. `apps/renovate/base/cronjob.yaml`: volume del secret + mount `/etc/trust-manager/bundles/athanor-homelab-root-ca` (readOnly) + env `NODE_EXTRA_CA_CERTS` (Node/API) y `GIT_SSL_CAINFO` (git clones) apuntando a `.../ca.crt`.
3. Gates L2/L3 scoped + base-integrity + `bao:audit`, commit, push, PR (behavior change → PR con gates verdes, sin auto-merge). El merge lo autoriza el humano tras fresh review (doctrina vigente).
4. Post-merge: trust-manager escribe el bundle (~segundos), force-sync ESO (no necesario — el Secret ya está), manual job → verde esperado → T5 dashboard → T6 R-H6.

Lo que NO se hizo: `NODE_TLS_REJECT_UNAUTHORIZED=0` (inseguro, prohibido por boundary de seguridad); tocar el CronJob vivo por `kubectl set env` (la mutación va por git); leer valores (ningún `.data`, ningún `gt auth token`).
