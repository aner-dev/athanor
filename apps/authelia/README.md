# Authelia — single identity plane for the homelab

Forward-auth + OIDC provider for every internal UI (`*.athanor.local`).
Decision record: `docs/adr/119-identity-plane-authelia-hybrid-sso.md`
(hybrid model: OIDC native where the app speaks it, edge `ExternalAuth` for
the rest, **one** `access_control` policy behind both).
ODD plan: `odd/tasks/sso-authelia.md` (T2 = this deployment, T3 = gateway
wiring, T4 = first protected routes).

## What it is

- Official vendor chart `authelia` **0.11.22** (appVersion `4.39.24`) from
  `https://charts.authelia.com` — ADR-113 picks the vendor chart over
  app-template because the vendor ships one.
- Namespace `authelia`, single `Deployment`, one replica, `Recreate` strategy
  (the session DB is on a `ReadWriteOnce` volume).
- Listens on **`tcp://0.0.0.0:9091`** (chart value `configMap.server.port`,
  Authelia's documented default), and the `Service` exposes **9091** — the
  gateway's `ExternalAuth` backend dials that port (ADR-119 §9).
- Two jobs in one process: `/api/authz/ext-authz/` as an `ExtAuthz`
  implementation (`configMap.server.endpoints.authz.ext-authz`) **and** an
  OpenID Connect 1.0 provider (`configMap.identity_providers.oidc`).
- State is small and git-defined: the `local` (SQLite) store at
  `/config/db.sqlite3`, on a **1Gi `longhorn-strict-local`** PVC. No Redis, no
  PostgreSQL, no admin UI to reconstruct after a rebuild.

## Where its secrets come from

Nothing in this directory carries material. Both target Secrets are projected
from **one** OpenBao record by ESO (ADR-088), refreshed hourly, owned by the
ExternalSecret (`creationPolicy: Owner`):

| Secret | OpenBao path | Keys | Consumed as |
|---|---|---|---|
| `authelia-secrets` | `k8s/authelia/authelia` | `session_secret`, `storage_encryption_key`, `jwt_secret`, `oidc_hmac_secret`, `oidc_issuer_private_key` | mounted at `/secrets/authelia-secrets/` and passed to the process as `AUTHELIA_*_FILE` variables by the chart; the OIDC signing key is read through Authelia's config template (`jwks[].key.path`) |
| `authelia-cookie` | `k8s/authelia/authelia` | `oidc_client_grafana_secret`, `oidc_client_forgejo_secret` | mounted at `/secrets/authelia-cookie/`; read by the config template through `identity_providers.oidc.clients[].client_secret.path` |
| `authelia-config` | `k8s/authelia/authelia` | `users_database_yml` → Secret key `users_database.yml` | mounted read-only at `/config/users_database.yml` (`authentication_backend.file.path`) |

One client credential, three records. The contract applier refuses a payload path
outside the entry's namespace (`key-form`), so the provider's copy cannot be the
one the apps project: `k8s/authelia/authelia` holds the value Authelia verifies
and each app's record holds the value the app sends. Both are declared with the
same `generator: external:AUTHELIA_OIDC_<APP>_CLIENT_SECRET`, so a single
environment variable writes both halves and they cannot drift. Rotating one half
alone locks that app out; rotate both in one converge:

```
mise run bao:converge -- --rotate-external \
  --rotate k8s/authelia/authelia.oidc_client_grafana_secret \
  --rotate k8s/grafana/grafana.oidc_client_secret
```

Consequences worth knowing before an incident:

- **The users file is never in git.** It holds argon2id hashes; add or change a
  user by editing the OpenBao property, not this repo.
- **Rotating a secret rolls the pod.** Namespace carries
  `reloader.stakater.com/auto: "true"`, so an ESO re-projection triggers a
  restart; the chart's own checksum annotations only cover chart-rendered input.
- **The OIDC signing key must be RSA ≥ 2048 bit PEM** (chart requires at least
  one `RS256` JWK). `oidc_issuer_private_key` is `human-ceremony` in the
  contract: converge cannot invent a key pair that clients will trust.

## Where its policy lives

`base/helm-release.yaml` → `configMap.access_control`, one ordered list,
`default_policy: deny`:

1. `bypass` — ADR-119 §7 exclusions: `bao.athanor.local` (break-glass root of
   trust, and the store that feeds Authelia's own secrets — gating it would make
   recovery circular), `ntfy.athanor.local` and `registry.athanor.local`
   (machine clients with bearer tokens, never a cookie).
2. `bypass` — the external plane (`athanor.fyi`, `*.athanor.fyi`): public sites
   and the headscale API, out of scope by ADR-119 §3.
3. `one_factor` — `athanor.local` and `*.athanor.local`: the single verification
   step the ODD asks for (S1).

Rules are first-match-wins. What actually protects a route is the `ExternalAuth`
filter attached to it (T3/T4); this list is what the proxy answers once a filter
exists. **OIDC is on since Fase 2**: `identity_providers.oidc` carries exactly two
clients, `grafana` and `forgejo`, `authorization_policy: one_factor` and
`consent_mode: implicit` (a second consent prompt per app would break S1). An
`oidc` block with zero clients is fatal at boot (T9d proof 2026-11-12), so the
stanza and its first clients must always land together. `forgejo-http` carries no
forward-auth filter on purpose: ADR-119 §7 excludes the host (git-over-HTTPS with
tokens, L4 SSH), and git's paths (`/owner/repo.git/info/refs`) cannot be carved
out by prefix — Forgejo's own `REQUIRE_SIGNIN_VIEW` is the protection there.

There is deliberately no `failOpen` anywhere: Cilium's `ExternalAuth` CRD has no
such field (ADR-119 Context §1). Authelia unreachable ⇒ every attached route
returns 403. Break-glass is the GitOps revert of one filter on one route
(T5), never a gateway-scoped switch.

## Gateway wiring (T3)

`auth.athanor.local` is the portal: every protected route redirects the browser
here (`?rd=`), and the post-login redirect lands back on the requested route. DNS
and TLS are inherited, not added — Blocky resolves `*.athanor.local` to the
internal gateway VIP (`infrastructure/controllers/extended/networking/blocky/base/config.yaml:89`)
and `athanor-internal-wildcard-tls` already carries the `*.athanor.local` SAN.

Three files make that work, and each answers a different question:

| File | Question it answers |
|------|--------------------|
| `base/networking/route-http.yaml` | How the browser reaches the login page (internal gateway, `websecure`, no `ExternalAuth` filter — the login page cannot be behind the login) |
| `base/networking/cnp.yaml` | Who may talk to this pod: Gateway Envoy only, on `9091`, as `[ingress, world, host]` (cilium#49297 upstream hop, forgejo precedent) |
| `base/networking/reference-grant.yaml` | Which namespaces may reference this Service from outside: the Gateway itself, plus each namespace whose route carries an `externalAuth` filter |

One cluster-wide policy line accompanies them:
`ccnp-entity-ingress-gateway-envoy.yaml` gains **`9091`** in its `world` egress
lane, because the ext-authz hop is a route port and that list is meant to be
legible per purpose (ADR-119 §9).

### Protecting a route

Add the filter to the rule that serves the UI, and add the route's namespace to
`reference-grant.yaml`. Nothing else — no per-app auth integration, and the
application's own login stays configured as the fallback (S2):

```yaml
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /
      # ADR-119 §4: GEP-1494 ExternalAuth. `protocol: HTTP` + the `http:`
      # stanza are both mandatory (CEL-validated), and there is no `failOpen`
      # field anywhere in the CRD: an unreachable Authelia is a 403.
      filters:
        - type: ExternalAuth
          externalAuth:
            protocol: HTTP
            backendRef:
              # Chart fullname: release + chart = `authelia-authelia`.
              # Bare `authelia` matches no Service → BackendNotFound (post-#421).
              name: authelia-authelia
              namespace: authelia
              port: 9091
            http:
              # Prefix; the original request path is appended, which is what
              # Authelia's ExtAuthz implementation expects.
              path: /api/authz/ext-authz/
              # `Cookie` is NOT in the always-sent set (Host, Method, Path,
              # Content-Length, Authorization), so the session cookie must be
              # named explicitly or every request looks anonymous.
              allowedHeaders:
                - "Cookie"
                - "X-Forwarded-Proto"
                - "X-Forwarded-Host"
                - "X-Forwarded-For"
              allowedResponseHeaders:
                - "Remote-User"
                - "Remote-Groups"
                - "Remote-Name"
                - "Remote-Email"
      backendRefs:
        - name: <app-service>
          port: <app-port>
```

Do **not** attach the filter to: `bao.athanor.local` (the break-glass root of
trust that also feeds this deployment), `ntfy.athanor.local` and
`registry.athanor.local` (machine clients carrying bearer tokens, never a
cookie), the L4 lanes (`forgejo` SSH `:2222`, `ntfy-tls` `:9444` — `ExternalAuth`
is HTTP-only), or the external plane (`*.athanor.fyi`: public sites and the
headscale API). ADR-119 §7 records why; `access_control` already carries the
matching `bypass` rules so a mis-attached filter cannot lock out a path.

## Backup lane

- `base/storage/recurring-jobs.yaml` — Longhorn `RecurringJob`s
  `authelia-daily-snapshot` (`0 3 * * *`, retain 7) and
  `authelia-weekly-backup` (`0 4 * * 0`, retain 4), group `authelia`, in
  `longhorn-system` (wired from the pin-free `production/` overlay).
- Group membership is declarative: the PVC carries
  `recurring-job-group.longhorn.io/authelia: "enabled"`, and
  `helm.sh/resource-policy: keep` so an upgrade prune cannot delete a live claim
  (`docs/conventions/storage-pvc-lifecycle.md`).
- A hot-file copy of the WAL-mode SQLite DB is **not** a volume snapshot
  (`longhorn-recurring-jobs.md`, decision tree): the snapshot is the recovery
  unit here, and a tested restore is still owed (ADR-079 §4).

## Observability

Probes only (the chart's `/api/health` on `http`), plus stdout logs. Prometheus
telemetry is **disabled** (`configMap.telemetry.metrics.enabled: false`) and the
namespace carries no `athanor.io/metrics-scrape` label, because a scrape
contract (`docs/conventions/scrape-contract.md`) is a separate decision — the
absence is declared here instead of being advertised by a label with no target
(mold: `apps/media`).

## Operations

- **Log in / verify it is up:** `kubectl -n authelia port-forward svc/authelia 9091:9091`
  then open `http://localhost:9091`. A `302` to the portal means the process is
  healthy.
- **Add a user:** regenerate the hash (`authelia crypto hash generate argon2`),
  update the `users_database_yml` property in OpenBao, wait one ESO refresh plus
  the Reloader restart.
- **Rotate any secret:**
  `mise run bao:converge -- --rotate k8s/authelia/authelia.<property>`
  (rotation classes are declared in the contract proposal). Never write a value
  into this repo.
- **Disaster recovery:** the PVC is the state. Restore from the Longhorn backup
  (`s3://athanor-backups/longhorn`), keep the chart version pinned to the
  revision that wrote the DB.
- **Break-glass:** if Authelia is down, remove the `externalAuth` filter from the
  affected route and let Flux reconcile (T5 runbook, route-scoped only).

## Follow-ups (NOT this deployment)

First protected routes and OIDC clients (T4), break-glass drill (T5), remaining
UIs (T6, each one a filter plus a ReferenceGrant line), Prometheus scrape
contract, and a tested restore of the session volume.

`NetworkPolicy` is left disabled in the chart (`networkPolicy.enabled: false`):
policy is the CNP's job here (`design-cilium-policy`), never a chart value.
