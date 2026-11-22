# ADR-137: Public TLS termination for headscale via a local HAProxy stream proxy

- **Status:** Proposed
- **Date:** 2026-11-22
- **Deciders:** Aner
- **Technical Domain:** Networking / Gateway / VPN / TLS
- **Supersedes:** [ADR-136](136-public-tls-termination-at-headscale.md)
- **Related ADRs:** [ADR-026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md), [ADR-050](050-standardize-cilium-gateway-api-exposure-through-load-balancer-services.md), [ADR-064](064-headscale-deployment-decisions.md), [ADR-083](083-node-local-consumption-via-clusterip.md), [ADR-138](138-haproxy-over-nginx-for-tailnet-tls.md)

## Context

ADR-136 proposed terminating the tailnet control-plane TLS inside headscale
(`tls_cert_path`) so `https://vpn.athanor.fyi` would be one URL on LAN and road.
Implementation discovery invalidated that design:

- headscale v0.29.4 (`hscontrol/app.go:770-860, 1088-1103`) builds **one**
  `tlsConfig`. With `tls_cert_path` set, both the HTTP listener (`listen_addr`)
  and the gRPC listener (`grpc_listen_addr`) are wrapped in TLS.
  `grpc_allow_insecure: true` only decides whether the remote gRPC listener
  starts; it does not keep it plaintext (`app.go:803-805`).
- headscale-operator v0.6.1 uses `grpc.WithTransportCredentials(insecure.NewCredentials())`
  in `NewClientWithAPIKey` (`pkg/headscale/client.go:84`), called by the
  `HeadscaleUser`, `HeadscalePreAuthKey` and `HeadscaleAutoApprover`
  controllers. Its CRD exposes no TLS/CA/transport field. Enabling TLS in
  headscale therefore breaks user and key reconciliation with no config-only
  remedy. Upstream report: `infradohq/headscale-operator#144`.

Cilium Envoy cannot terminate this TLS: it is an L7 HTTP proxy that does not
speak TS2021, and the pod→Gateway L7 hairpin is an independently documented
defect (`docs/research/postmortem-2026-11-10-gateway-pod-to-vip-hairpin.md`).
A plain `protocol: TCP` Gateway route would bypass Envoy but would not
terminate TLS. The Gateway's wildcard certificate lives in `kube-system` and
cannot be reused cross-namespace, so ADR-136's workload-owned `Certificate`
remains necessary.

## Decision

1. **Terminate the public tailnet TLS in a local HAProxy stream proxy** in
   namespace `headscale-system`, in front of headscale's plaintext `:8080`.
   HAProxy uses the workload-owned wildcard `Certificate` created under
   ADR-136 T2 (`headscale-server-tls`). It forwards to `headscale:8080` over
   plain HTTP inside the cluster. Headscale keeps `grpc_listen_addr:50443`
   plaintext and `grpc_allow_insecure: true` — the operator is untouched.
2. **TS2021 passes opaquely.** HAProxy runs in TCP mode with TLS termination
   (`bind :443 ssl crt …`); it never parses the HTTP payload, so the
   control-protocol `Upgrade` survives. No Envoy, no L7 inspection.
3. **One URL on every network.** Blocky stops mapping `vpn.athanor.fyi` to the
   Gateway VIP; both LAN and road resolve to the Cloudflare edge / the
   HAProxy Service. The tunnel origin moves to `https://vpn.athanor.fyi:443`
   (or the HAProxy Service FQDN with SNI). The `.244` plaintext bypass is
   retired after verification.
4. **HAProxy over nginx** — decided in [ADR-138](138-haproxy-over-nginx-for-tailnet-tls.md)
   (same proxy family already used at the VPS cutover; simpler L4+TLS config;
   predictable reload and stats).
5. **ADR-136 is superseded**, not deleted: its `Certificate` work is retained
   and reused; only its "terminate TLS inside headscale" decision is replaced.
   ADR-026, ADR-050, ADR-064 and ADR-083 stay authoritative in their domains.
6. **No VPS/HAProxy-cutover dependency.** This is a separate, in-cluster
   HAProxy instance for the tailnet control plane; the parked VPS slice is
   untouched.

## Consequences

### Positive

- Single `https://vpn.athanor.fyi` on LAN and off-LAN; no network-dependent
  server switching and no spinner on the home LAN.
- Operator gRPC keeps working (plaintext `:50443` unchanged); no dependency
  on an unreleased upstream TLS feature.
- No secret copy between namespaces: cert-manager issues the wildcard into
  `headscale-system`; HAProxy reads it from its own mounted Secret.
- Avoids both the Cilium Envoy L7 hairpin and the TS2021 upgrade problem.

### Negative / Trade-offs

- One more pod (two replicas for HA) and one more config surface in the
  control-plane path. Resource demand is small (~50m CPU / 64Mi per replica).
- HAProxy terminates TLS and re-encrypts nothing: the hop to headscale is
  plaintext inside the cluster, so the in-cluster trust boundary must stay
  enforced by CNP (cloudflared → HAProxy → headscale only).
- Certificate renewal needs a reload signal; use the labeling convention
  already present on the `Certificate` (`reloader.stakater.com/auto`).
- Superseding ADR-136 leaves a short-lived Proposed record in history; that
  is intentional and follows ADR-053 (never rewrite Accepted content; flip
  status only).
