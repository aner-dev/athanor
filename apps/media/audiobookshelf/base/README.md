# Audiobookshelf (spoken library)

`audiobookshelf.athanor.local` → ABS 2.38.0, internal gateway only. Two login
methods are live at once: the app's own accounts and Authelia OIDC (SSO), with
the native login kept as break-glass — see §Login.

## Layout

- `/config` — own PVC `longhorn-strict-local` 2Gi (sqlite: users, libraries,
  listening progress). Daily snapshot + weekly S3 backup (`storage/`).
- `/audiobooks`, `/podcasts` — subPaths RW of the family claim
  `qbittorrent-data` (fed by the youtube-vendor audio-only preset).
- Manual host imports use `mise run audiobook:ingest`; the host is an ingress,
  never a second library root or a `hostPath` mount. Contract and UX:
  `docs/guides/audiobook-manual-ingest.md`.
- Probes on `GET /ping`. No `/metrics` in v1 (declared absence).

## v1 boundaries (deliberate, all reversible with new authorization)

- NO external metadata providers and NO podcast RSS auto-download → no world
  egress (CNP has no egress lanes). The library is fed locally with NFO.
- Login is native + Authelia OIDC (§Login); single catch-all route rule, no
  header strips (nothing trusted), no `ExternalAuth` filter on this route.
- Scans: ABS scans on start; batch off-peak. No scheduled scan wired.

## Preconditions (human/ops, before first start)

1. `media/audiobooks` and `media/podcasts` exist in `qbittorrent-data`,
   owned 568:568.
2. Imperative Longhorn Volume label enrolling the /config volume in the
   `audiobookshelf` group (labels on the PVC do NOT propagate — measured).
3. Create the admin user in the UI. That account is also the break-glass login
   (§Login); the progress poller (T9) additionally needs its API token via the
   host-plane (OpenBao), never in the repo.

## Login: native accounts + Authelia OIDC (SSO)

Two methods are advertised at the login screen, and both must keep working:

| Method | Serves | Contract |
|--------|--------|----------|
| Native ABS account | break-glass; the `admin` user created in the UI | never removed (S4) |
| `Login with Authelia` (OIDC) | browser SSO, plus the mobile app through its registered redirect hop | `openid` in `authActiveAuthMethods`, always alongside `local` |

**There is no `ExternalAuth` filter on this host, and none may be added** (S1).
ABS authenticates machine clients with its own `Bearer` tokens — the mobile app,
API tokens and the progress poller — and an Authelia hop in front of the route
would answer them with a web-login redirect instead of the API. Native OIDC
keeps those clients on the app's token path while giving the browser single
sign-on. Precedents: grafana and forgejo (OIDC). The navidrome edge-split shape
exists because navidrome has **no** OIDC; it is the rejected alternative here,
not a template.

### Where the settings live, and how they are applied

The OIDC settings are not in this directory's Flux manifests: they are a row in
ABS's own SQLite settings table on the `/config` claim, applied by an idempotent
task instead of by clicks (`docs/conventions/runtime-settings-as-code.md`).

| Piece | Home |
|-------|------|
| Desired state (the spec) | `apps/media/audiobookshelf/settings/oidc.settings.json` — one field per ABS key; `_why_json` / `_endpoints_source` say why it is data and where the endpoint paths were read from |
| Apply / verify | `mise run audiobookshelf:oidc-settings` |
| Stored state | ABS SQLite settings row, `/config` PVC (`longhorn-strict-local`) |
| Credentials | host plane only, exported into that one process: `ABS_API_KEY` (ABS API Key, preferred; OpenBao `secret/host/agent/abs`, key `abs_api_key`) and `ABS_OIDC_CLIENT_SECRET` (OpenBao `k8s/authelia/authelia`, key `oidc_client_audiobookshelf_secret`) — never in the repo, never in argv. Legacy `ABS_TOKEN` / `abs_user_token` is a deprecated fallback; ABS marks Legacy API Tokens for removal. Auth proof is `GET /api/me` 200, not `/api/authorize` (404 with API Keys). |

The task is idempotent and has three modes:

- `--dry-run` — prints the plan and the two exact payloads with the client
  secret redacted, then exits. Opens no socket, needs no credential.
- `--check` — read-only `GET /api/auth-settings` compared field by field.
  `0 field(s) to write, N field(s) match` and exit `0` when in sync, **exit `3`
  on drift**.
- (default) — applies the spec in the only safe order: the fields plus the
  client secret with `authActiveAuthMethods: ["local"]`, then a second PATCH to
  `["local","openid"]` (ABS caches the OIDC client while `openid` is active, so
  editing endpoints with it already on takes no effect). Nothing is written at
  all when nothing drifts.

Exit codes: `0` applied / in sync, `1` credential or transport failure, `2`
usage error, `3` drift (`--check` only). The task reads the settings body into a
variable, projects only the non-secret keys, and never prints, logs or persists
the client secret — a `GET /api/auth-settings` body is material.

### How the pod reaches the issuer

The pod's OIDC legs (JWKS fetch, token exchange) are server-side, and
pod-originated traffic to the internal Gateway VIP does not complete — so
`auth.athanor.local` resolves, inside this pod only, to the in-cluster issuer
endpoint:

- `hostAliases` → `auth.athanor.local` = the `authelia-in-cluster-issuer`
  ClusterIP `10.43.250.10`, port 8443 (`helm-release.yaml`). The browser leg is
  untouched: it still goes through the Gateway to the same hostname.
- `NODE_EXTRA_CA_CERTS=/etc/trust-manager/bundles/athanor-homelab-root-ca/ca.crt`
  — ABS is a Node process, and Node builds its extra root store from that
  variable alone. The Go (`SSL_CERT_FILE`) and Python (`REQUESTS_CA_BUNDLE`)
  variables forgejo sets are inert here; without this one the endpoint's
  certificate is untrusted and the login fails on the TLS leg.
- The CNP carries exactly **one** egress lane (that endpoint, port 8443) plus
  cluster-wide DNS. There is still no world egress, and no metadata provider or
  RSS auto-download is enabled.

The `hostAliases` entry and the Service it points at are pinned to each other
and must change together; the bridge itself retires when the VIP hand-off works
(`docs/conventions/identity-plane-coverage.md`, in-cluster bridge section).

### Reversing the rollout

Nothing here can lock the operator out. Revert the OIDC slice — the settings
spec, the `hostAliases`/CA/CNP lane, the Authelia client — and the host is
exactly what it was: one catch-all rule to an app whose native login never
stopped working. Accounts, libraries and listening progress live in SQLite on
`/config` and are not part of any OIDC setting.

Per-piece recovery (native login with the settings disabled, with the client
secret revoked, or with the whole slice reverted) is in the break-glass guide:
`docs/guides/sso-break-glass.md` §5 (Audiobookshelf).

## Follow-ups (recorded, never silent)

- Egress lanes if a metadata provider or RSS download is ever enabled.
- `values-review` render at PR time (owner skill).
