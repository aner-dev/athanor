# Renovate `Authentication failure` was a TLS trust failure, not the token

Date: 2026-11-02. ODD `renovate-adoption` T4 (post-#275 follow-up).

## Context

Four consecutive Renovate runs failed identically (3 manual jobs + the hourly
`:23` CronJob): `renovateVersion 44.199.0` → `FATAL: Initialization error /
"errorMessage": "Authentication failure"`. The PAT was proven valid three
ways (Forgejo UI `Last used` updated, ESO `SecretSynced`/`Ready True`, all 26
sibling ExternalSecrets green), yet every run 401'd at init. Two credential
re-puts changed nothing.

## Surprise

Renovate maps ANY init failure to `Authentication failure`. A debug pod
(same image/pin/env + `LOG_LEVEL=debug`, CNP egress label kept) showed the
real line:

```
DEBUG: GET https://forgejo.athanor.local/api/v1/user = (code=UNABLE_TO_GET_ISSUER_CERT_LOCALLY, statusCode=-1)
DEBUG: Error authenticating with Forgejo. Check your token
```

The container did not trust the internal PKI behind the Gateway, so the TLS
handshake died before any credential was evaluated. Bonus: the log also
settled the open endpoint-shape question — the client appends `/api/v1`
itself, so `RENOVATE_ENDPOINT=https://forgejo.athanor.local` was correct.

## Next time

- Ante un 401 de Renovate en init: NO tocar la credencial primero. Un run con
  `LOG_LEVEL=debug` y buscar `UNABLE_TO_GET_ISSUER` / `statusCode=-1` distingue
  TLS de auth en un intento.
- Todo workload que hable HTTPS contra el Gateway necesita el label
  `trust.athanor.io/root-ca: "true"` en su namespace (trust-manager escribe el
  bundle) + mount + env según runtime (`NODE_EXTRA_CA_CERTS` Node,
  `SSL_CERT_FILE`/`REQUESTS_CA_BUNDLE` Python/Go, `GIT_SSL_CAINFO` git).
  Precedente: `forgejo-runner`; el que faltaba era `renovate` (PR #281).
- `NODE_TLS_REJECT_UNAUTHORIZED=0` nunca es el fix.
