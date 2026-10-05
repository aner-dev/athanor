# ADR-064: Headscale Deployment Decisions (URL, Prefixes, No-OIDC-First, Internal Route, ESO Secrets)

## Status

**Proposed**

- **Date:** 2026-10-05
- **Deciders:** Aner
- **Technical Domain:** Networking (VPN)

## Context

Headscale (Tailscale control plane) is the planned unified access layer: VPN-first doctrine says one UDP port exposed, DNS inside the tunnel, internal services reachable via ClusterIP without Gateway exposure. Manifests exist (`apps/headscale/base`: server CR, user CR, namespace) but were never deployed, and a read-only scout (2026-10-05) found five undecided points blocking deploy: placeholder `server_url`, absent WireGuard `prefixes`, absent OIDC with no IdP in repo, no exposure route while Gateways serve 80/443 only, and no secret manifests. The operator itself is commented out of the networking kustomization, so even CRD installation is unverified.

## Decision

1. **`server_url: https://vpn.athanor.dedyn.io`.** Public deSEC name, matching the existing public/internal split (ADR-027 governs `.internal`; the control-plane endpoint itself must be publicly resolvable for clients).
2. **Pin `prefixes` explicitly: `100.64.0.0/10` + `fd7a:115c:a1e0::/48`.** Tailscale CGNAT defaults; verified collision-free against K3s `10.42.0.0/16` / `10.43.0.0/16` and aligned with the already-reserved Cilium `tailscale-overlay` group. Never rely on operator defaults drifting from the reserved group.
3. **Ship without OIDC first (pre-auth keys).** No IdP exists in repo (zero Kanidm manifests; only an Authelia comment in Forgejo). Blocking access-plane deploy behind identity-plane deploy inverts the dependency: access first, SSO when an issuer exists.
4. **Expose via internal `HTTPRoute` to `:8080` first; defer DERP/STUN UDP.** Gateways serve 80/443 (+2222 SSH) only; the manifests already assume edge TLS (`grpc_allow_insecure: true`). DERP `:3478` / WireGuard `:41641` get LB allocation + CNP in a later phase once the control plane is reachable and clients flow.
5. **Secrets via ESO + OpenBao like every other app.** `api_key` and future OIDC client secrets get `ExternalSecret` manifests; no inline secrets, values never printed (repo standard per secret-management guide).

## Consequences

### Positive

- **Access plane exists:** port-forward friction ends for DBs, Grafana, and all future operators verification (including the VM self-probe lever, which needs live `kubectl`).
- **No invented dependencies:** each deferred item (OIDC, UDP exposure) has a named trigger instead of blocking the control plane.
- **Collision-proof by construction:** pinned prefixes + reserved CIDR group + namespace contract labels from day one (headscale-system already carries its zone label via the label-taxonomy track).

### Negative / Trade-offs

- **Pre-auth keys are weaker than SSO:** accepted interim risk; key rotation is manual until OIDC lands.
- **No DERP initially:** clients behind strict NAT may fail direct connections until the relay phase; acceptable for LAN-first use.
- **Placeholder DNS debt:** `internal.yourdomain.dedyn.io` MagicDNS zone and missing Blocky `vpn.*` entries must be reconciled with ADR-027 naming in the deploy task, not here.

## Related ADRs

- **Related:** [ADR-021](021-decoupled-global-issuer-and-workload-certificate-strategy.md) (certs for the public endpoint), [ADR-027](027-Adopting-`.internal`-TLD-for-In-Cluster-and-Homelab-Private-Wildcard-DNS.md) (naming split), [ADR-040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md) (CNP format), [ADR-061](061-cilium-peer-selector-standard.md) (peer selection), [ADR-026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md) + [ADR-050](050-standardize-cilium-gateway-api-exposure-through-load-balancer-services.md) (gateway placement/exposure)
