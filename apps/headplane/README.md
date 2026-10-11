# Headplane — web console for Headscale

Server-side admin UI for the tailnet control plane
(`tale/headplane`, MIT). Manages nodes, routes/exit nodes, users, pre-auth keys,
ACLs, and DNS from the browser instead of the Headscale CLI.
Decision record: `docs/adr/072-headplane-ui-deployment.md` (Accepted).

## Architecture

- Runs in namespace `headscale-system` (colocated with the control plane — Secrets
  cannot mount cross-namespace, and Headplane's only secret dependency is the
  auto-managed API-key Secret).
- Talks to the headscale API over the in-cluster Service (`headscale:8080`).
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
| `headscale-sample-api-key` | apikey-manager sidecar (creates, rotates; operator deletes on teardown) | Read-only volume mount → Headplane `api_key_path`. No ESO, no copy — a mount follows rotation without contesting ownership |
| `headplane-cookie-secret` | ESO from Vault `secret/data/k8s/headplane/headplane` (user ceremony, `creationPolicy: Owner` — atuin mold, ADR-073) | `cookie_secret` / `cookie_secret_path` for web session encoding |

## Configuration

Headplane reads `/etc/headplane/config.yaml` (ConfigMap), overridable per-key via
`HEADPLANE_<SECTION>__<KEY>` env with `HEADPLANE_LOAD_ENV_OVERRIDES=true`.
Sensitive fields use the dual-mode pattern: direct value XOR `*_path` (never both).

Key settings for this deployment:

- `headscale.url`: `http://headscale:8080` (in-cluster; no TLS — mesh-internal).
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
  `tailscale up --login-server https://vpn.athanor.dedyn.io --auth-key <key>`.
- Rotate the API key: nothing to do — the sidecar rotates, the mount follows.
  If the console returns auth errors, check the Secret exists
  (`kubectl -n headscale-system get secret headscale-sample-api-key`, names only)
  and restart the Deployment.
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
