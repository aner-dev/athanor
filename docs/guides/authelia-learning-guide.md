# Authelia learning guide — OIDC con ejemplo hands-on del issuer in-cluster

Un pod de Forgejo hace login OIDC contra Authelia sin pasar por el VIP del Gateway roto. Lo logra con un terminador TLS in-cluster (`authelia-in-cluster-issuer:443`) + `hostAliases`, preservando el `iss` público. Esta guía te enseña OIDC con ese workaround como caso real.

## Quick path

1. Pedí Discovery desde el pod: `curl -sk https://auth.athanor.local/.well-known/openid-configuration` → 200 con `"issuer":"https://auth.athanor.local"`.
2. Verificá que el TCP fue al ClusterIP, no al VIP: `hostAliases` pone `auth.athanor.local → 10.43.250.10`, el SYN va por BPF LB a pod-IP y completa.
3. Completá el flujo: browser → `authorization_endpoint` → callback a Forgejo → `POST token_endpoint` server-side → `userinfo` → sesión. Discovery 200 solo no aprueba nada.

## Details

### 1. El modelo exige un issuer (no es opcional)

| Fuente SSOT | Qué dice |
|---|---|
| OpenID Connect Core 1.0 (errata 2), §2 + §3.1.3.7 — `https://openid.net/specs/openid-connect-core-1_0.html` | `iss` REQUIRED, URL `https` sin query/fragment. Tiene que ser idéntico en: config del OP, documento Discovery, y claim `iss` de cada ID Token. |
| Discovery 1.0 — `https://openid.net/specs/openid-connect-discovery-1_0.html` | Publica `issuer`, `authorization_endpoint`, `token_endpoint`, `userinfo_endpoint`, `jwks_uri`. |
| Authelia Provider — `https://www.authelia.com/configuration/identity-providers/openid-connect/provider/` | Authelia solo sabe ser **Provider** (beta, OpenID Certified), nunca Relying Party. Forgejo es el RP, Authelia el OP. |

Hay dos "issuer" y no se mezclan: **PKI issuer** (`ClusterIssuer/openbao-pki-issuer` → firma certs) vs **OIDC issuer** (Authelia → firma ID tokens). El Secret lo produce cert-manager, no Authelia.

### 2. Los 4 secrets (no es "el secret de Authelia")

| # | Material (OpenBao → ESO → mount) | Dónde vive en git | Qué cifra/firma | Qué rompe si lo rotás mal |
|---|---|---|---|---|
| 1 | TLS transporte in-cluster: `Secret authelia-in-cluster-tls` (vía `Certificate/authelia/authelia-in-cluster-issuer-tls`, `dnsNames: ["auth.athanor.local"]`, `issuerRef: openbao-pki-issuer`) | lane `feat/authelia` (vivo 2026-11-16, `deploy/authelia-in-cluster-issuer` nginx `1.31.7` :8443, `svc 10.43.250.10:443`) | Solo el pipe pod→nginx. No firma tokens. | El fetch Discovery vuelve a timeout/TLS error. Nada más. |
| 2 | Firma ID Tokens (JWS, **no** JWE): `oidc_issuer_private_key` (RSA ≥2048, `jwks key_id: authelia-oidc-rs256`, `RS256`, `use: sig`) | `apps/authelia/base/helm-release.yaml:279-284`, `external-secret.yaml:45-48` | ID Token = JWT **firmado y legible**, verificable con `jwks_uri`. Acá no hay tokens encriptados por diseño. | Todos los logins fallan validación de firma; hay que republicar JWKS. |
| 3 | HMAC sesiones/codes: `oidc_hmac_secret` | `helm-release.yaml:273-275`, `external-secret.yaml:40-43` | JWTs efímeros (authorize codes, access tokens). | Invalida sesiones y codes en vuelo. |
| 4 | Reposo: `storage_encryption_key` | `helm-release.yaml:180-205`, `external-secret.yaml:32-35` | SQLite/sesiones en `/config/db.sqlite3`. | Pérdida = DB ilegible. |

Borde: `client_secret` por app (`oidc_client_forgejo_secret`, `oidc_client_grafana_secret`) autentica al RP en el `token_endpoint`, no cifra nada. `enforce_pkce: public_clients_only` no te cubre porque `grafana`/`forgejo` son `public: false` (confidenciales): te cubren secret + `redirect_uris` exacto (`.../user/oauth2/Authelia/callback`).

### 3. El workaround mecánico (por qué existe)

| Capa | Normal (roto) | Workaround S2 (vivo) |
|---|---|---|
| Terminador TLS | `cilium-envoy` Gateway (`192.168.100.241:443 → 127.0.0.1:12759`), backend loopback que traga el SYN sin SYN-ACK | nginx `authelia-in-cluster-issuer` (`10.43.250.10:443 → :8443` → plano a `authelia-authelia:9091`), backend pod-IP que completa |
| Resolución pod Forgejo | DNS → VIP (muere) | `hostAliases: auth.athanor.local → 10.43.250.10` en el pod (URL pública intacta, transporte privado) |
| Política | egress a `10.43.249.204/32:443` (Gateway ClusterIP, L7 LB sin backend → solo `toCIDRSet` matchea) | egress `forgejo → 10.43.250.10/32:443` + ingress `← forgejo` del lado Authelia/proxy |
| Cert | `Secret athanor-internal-wildcard-tls` (`kube-system`, `*.athanor.local`, 83d) | `Secret authelia-in-cluster-tls` (`authelia`, solo `auth.athanor.local`, 33m). Mismo issuer, distinto Certificate/Secret/scope. decisión: no reusar el wildcard para no acoplar la rotación del SSO a la del Gateway. |

Por qué no bastó `http://...:9091` (opción A muerta): Authelia deriva el issuer del request y exige `https`; en plano devuelve 400 aunque mandes `Host: auth.athanor.local`, y el 9091 no tiene TLS.

### 4. Lo refutado que no se re-mide (handoff 2026-11-15)

Fuente: `odd/tasks/pod-gateway-vip.md` rama `docs/l7-gateway-handoff` (`9f70a8c2`, PR #528) + `docs/research/postmortem-2026-11-15-datapath-handoff.md`.

| Hipótesis | Comando que la refutó |
|---|---|
| El listener no tiene `IP_TRANSPARENT` | `cilium-dbg service list` → `...:443 => 127.0.0.1:12759` + `ss -lntOe --inet-sockopt` → `transparent` presente |
| `enable-bpf-tproxy` arregla | `cilium-dbg config --all` → `EnableBPFTProxy: true`, flujo igual muerto |
| `src_valid_mark` mata el reply | deltas `nstat` 0/0 en `TcpInErrs`/`IpInAddrErrors` (nota: el martian real va en `/proc/net/stat/rt_cache`, así que la fila es incompleta, no cierre) |
| mark clobber como causa única | guard primero en el chain (`iptables -C` = 0), flujo sigue muriendo |
| "el guard no lo ejecuta nadie" | cron + binario sha idéntico al repo, `repaired-total: 226→233` |

Hipótesis vivas y discriminador (requiere vivo, no re-medir la tabla): `ss -tn` Recv-Q sobre `127.0.0.1:12759` + `downstream_cx_total` del listener `127.0.0.1_12759` en `:9901` durante probe en loop. Recv-Q quieto = redirect; se mueve = respuesta.

## Checklist

- [ ] Nombrás los 4 secrets sin decir "el secret de Authelia".
- [ ] Explicás por qué el `iss` no se puede cambiar por un ClusterIP pelado (Core §3.1.3.7).
- [ ] Distinguís PKI issuer vs OIDC issuer sin dudar.
- [ ] El probe Discovery sale del pod con identidad `forgejo`, no de otro namespace (el ingress exige `app.kubernetes.io/name: forgejo|grafana`, otro origen da falso negativo silencioso).
- [ ] Probás las 4 patas antes de cantar victoria: discovery 200 + `iss` correcto, `token_endpoint` responde, init llega a `1/1` con `oauth` presente, login real de browser con sesión.

## Next step

Re-land OIDC: `odd/tasks/forgejo-oidc-discovery.md` (S2) y `odd/tasks/forgejo-oidc-gateway.md`. Upstream del hand-off: `cilium/cilium#49962` CLOSED `not_planned`, `#49784` open, índice en `docs/research/cilium-issues-index.md`.
