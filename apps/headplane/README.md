# Headplane — web console for Headscale

Server-side admin UI for the tailnet control plane
(`tale/headplane`, MIT). Manages nodes, routes/exit nodes, users, pre-auth keys,
ACLs, and DNS from the browser instead of the Headscale CLI.
Decision record: `docs/adr/077-headplane-ui-deployment.md` (Accepted).

## Architecture

- Runs in namespace `headplane` (dedicated namespace per the payload contract:
  ESO projects Vault `k8s/headplane/headplane` into `headplane/headplane-cookie`;
  Secrets cannot mount cross-namespace, so the API key is a dedicated
  Vault-backed value, not the operator-minted `headscale-sample-api-key` in
  `headscale-system`).
- Talks to the headscale API over the cluster Service (`headscale.headscale-system:8080`;
  cross-namespace egress pinned in `headplane-cnp`, ingress lane 1c in `headscale-cnp`).
- Stateful: `/var/lib/headplane` persists sessions, OIDC links, and agent state
  (`1Gi` `longhorn-strict-local` PVC).
- Exposed internal-only via HTTPRoute (`:<port 3000>` backend); no external route
  until the OIDC + relay phase (ADR-064 §4 holds).
- Delivery vehicle resolved at implementation (default bjw-s `app-template`
  HelmRelease per repo convention + community precedent; plain manifests only with
  recorded reason) — see the ODD plan Step-0 gate.

## Secrets (names only, never values)

| Secret | Owner / lifecycle | Consumed as |
|---|---|---|
| `headplane-cookie` | ESO from Vault `k8s/headplane/headplane` (dedicated headscale API key + cookie secret, `creationPolicy: Owner` — atuin mold, ADR-078) | `api-key` → Headplane `api_key_path`; `cookie_secret` → `cookie_secret_path` for web session encoding |

## Configuration

Headplane reads `/etc/headplane/config.yaml` (ConfigMap), overridable per-key via
`HEADPLANE_<SECTION>__<KEY>` env with `HEADPLANE_LOAD_ENV_OVERRIDES=true`.
Sensitive fields use the dual-mode pattern: direct value XOR `*_path` (never both).

Key settings for this deployment:

- `headscale.url`: `http://headscale.headscale-system:8080` (cross-namespace FQDN; no TLS — mesh-internal).
- `headscale.api_key_path`: path of the mounted API-key Secret file.
- `server.port`: `3000`.
- OIDC block: **absent until an issuer exists** (ADR-064 §3). Interim auth = simplest
  upstream-supported mode, pinned at implementation.
- `server.base_url`: public console URL WITHOUT the `/admin` suffix (required);
  `server.cookie_secure: true` (TLS terminates at the gateway).
- Probes: `GET /admin/healthz` (upstream-confirmed since 0.3.7). No Prometheus
  `/metrics` exists upstream — no ServiceScrape for Headplane; observability is
  probes + newline-delimited JSON (pino) logs.

## Networking

- Ingress: Cilium Gateway (internal) → `:3000`.
- CNP (`headplane-cnp`): ingress envoy → `:3000`; egress to `headscale:8080`
  (+ `world:443` to the OIDC issuer only when OIDC lands). No per-workload DNS
  block — DNS is inherited via `ccnp-global-dns-egress` (ADR-037).
- Selectors follow ADR-040/061 (namespace-prefixed `matchLabels`).

## Operations

- Enroll a node: create a pre-auth key (console **Access → Auth keys**, or CLI
  until the `HeadscalePreAuthKey` migration lands), then
  `tailscale up --login-server https://vpn.athanor.fyi --auth-key <key>`.
- Rotate the API key: mint a fresh key (`headscale apikeys create`), export it as
  `HEADPLANE_API_KEY`, then `mise run bao:converge -- --rotate-external
  --rotate k8s/headplane/headplane.api_key` (rotationClass `external` — converge
  refuses without the flag). ESO refreshes `headplane-cookie` in `headplane` and
  the mount follows. If the console returns auth errors, check the ESO sync status
  (names/status only) and restart the Deployment.
- ACL changes: console **Access → ACLs** edits tags/groups/policies; enforcement
  still requires `policy.mode=database` (follow-up, not this deployment).
- OIDC day: add the issuer block + `world:443` egress; IdP login links to the
  Headscale user by email claim — set the real claim-matching address in
  `HeadscaleUser` then (today it is intentionally dummy, see
  `apps/headscale/README.md`).

## Troubleshooting

- Console loads but actions fail → API key mount missing/stale: verify the volume
  path matches `api_key_path` and the Secret has data (key names only).
- Session logouts on every restart → `/var/lib/headplane` not persisted: check PVC
  binding (`longhorn-strict-local` must exist live).
- `cookie_secret` errors at boot → direct value and `*_path` set simultaneously
  (forbidden), or ESO sync failed (check ExternalSecret Ready + ClusterSecretStore,
  names/status only).

## Follow-ups (NOT this deployment)

Relay phase (`:3478`/`:41641` + LB), OIDC + external route, `HeadscalePreAuthKey`
migration, `AutoApprover` + `acl_policy`, MagicDNS-vs-Blocky reconciliation.
