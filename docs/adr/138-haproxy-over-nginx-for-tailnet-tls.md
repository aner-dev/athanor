# ADR-138: HAProxy over nginx for the tailnet TLS proxy

- **Status:** Proposed
- **Date:** 2026-11-22
- **Deciders:** Aner
- **Technical Domain:** Networking / Gateway / VPN / TLS
- **Related ADRs:** [ADR-137](137-haproxy-tls-for-tailnet-control-plane.md), [ADR-026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md)

## Context

ADR-137 places a TLS-terminating proxy in front of headscale so one public URL
works on LAN and road. Two candidates were considered for the proxy: HAProxy
and nginx. Both can terminate TLS in TCP/stream mode and forward opaque bytes
to `headscale:8080`, preserving the TS2021 control-protocol `Upgrade`. The
choice must be made on operational grounds, not on raw throughput: this is a
single-vhost, low-traffic control-plane path, not a general web frontend.

Relevant hard constraint: the proxy must not inspect HTTP (TS2021 is not
regular HTTP/1.1), so the decisive axis is *how cleanly each tool does
TLS-in-TCP-mode* plus its fit with the existing stack.

## Decision

**Use HAProxy** for the in-cluster tailnet TLS proxy.

1. **Mode fit.** HAProxy `mode tcp` with `bind … ssl crt <pem>` terminates TLS
   and forwards bytes without any HTTP parser. nginx needs `stream {}` with
   `ssl_certificate` in the stream block, which is a separate configuration
   universe from its HTTP blocks; mixing the two in one config is a common
   source of silent misconfiguration. For a pure TLS-front-of-TCP job,
   HAProxy's model is one stanza, not two nested contexts.
2. **Cert material shape.** cert-manager writes `tls.crt` + `tls.key` into a
   Secret. HAProxy needs a single PEM (cert + key concatenated). A tiny
   `initContainer` does `cat tls.crt tls.key > /etc/haproxy/certs/vpn.pem` from
   the mounted Secret, with no nginx-specific `ssl_certificate_key` split.
   Both need a reload on renewal; HAProxy's `reloader.stakater.com/auto`
   annotation already exists on the wildcard `Certificate` (ADR-136 T2).
3. **Stack consistency.** HAProxy is already the planned L4 edge at the
   parked VPS cutover (`docs/guides/post-vps-headscale-operations.md`). Using
   the same daemon in-cluster means one operational vocabulary (stats socket,
   `check` syntax, TLS bind lines) across both edges. nginx would add a second
   proxy dialect to the same runbooks.
4. **Observability.** HAProxy stats socket / `:8404` admin page gives
   per-frontend TLS handshake counts and backend session state with one
   config line. nginx stream metrics need a separate module or a stub_status
   that does not cover stream listeners by default.
5. **Resource envelope (measured target, not a guarantee).** 2 replicas ×
   (request 50m CPU / 64Mi, limit 100m / 128Mi), one frontend, one backend,
   no L7 rules. This is a rounding error on a single node. nginx would be
   similar (~32Mi); memory is not the deciding factor.

nginx is **not rejected as incapable** — it can do the job — but it loses on
config surface for this specific TLS-in-TCP shape and adds a dialect not
otherwise present in the tailnet/VPS lane. Revisit only if HAProxy becomes a
maintenance burden or the proxy grows HTTP-routing duties (at which point the
ADR would be superseded, not amended).

## Consequences

### Positive

- One-config-stanza TLS front for an opaque TCP protocol; minimal chance of
  an HTTP parser touching TS2021.
- Same proxy family as the VPS edge: shared runbook vocabulary.
- Explicit, cheap resource envelope and a single stats endpoint.

### Negative / Trade-offs

- Adds an initContainer to concatenate the cert PEM (a small, auditable step).
- HAProxy reload on cert renewal depends on the existing reloader annotation;
  if that annotation is dropped, the proxy keeps the old cert until restart.
- Two replicas are for availability, not throughput; a single replica would
  be sufficient for traffic but would make the control plane single-point.
