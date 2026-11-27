# A Service port is not the port Cilium matches

**Date**: 2026-11-16
**Context**: gating the Longhorn console and wiring Grafana's OIDC client through the in-cluster
issuer bridge (`apps/authelia/base/networking/in-cluster-issuer/`).

## What happened

Grafana's server-side OIDC legs were pointed at `https://auth.athanor.local`, resolved by
`hostAliases` to the bridge ClusterIP. The login hung for a minute and then failed with
`Failed to get token from provider` — an application-shaped error for a network-shaped cause.

Two lanes were missing:

1. the bridge's own `CiliumNetworkPolicy` listed **Forgejo as its only consumer**, so Grafana's leg
   was dropped on ingress;
2. Grafana's CNP had an egress rule for `authelia:9091` — the IdP — but nothing for the bridge.

## The non-obvious part

The bridge Service exposes port **443**; its container listens on **8443**. Cilium evaluates a
`toPorts` entry **after DNAT, against the pod**, so the number that matters is the container port:

```yaml
# WRONG — matches the pre-DNAT Service port, which policy never sees for a pod backend
toPorts: [{ ports: [{ port: "443" }] }]

# RIGHT — the endpoint's own port
toPorts: [{ ports: [{ port: "8443" }] }]
```

An existing rule for `authelia:9091` looks like it covers "the identity plane" and does not: same
namespace, same peer name family, different port and different pod.

## Why it fooled us

`toServices` / `toEndpoints` peers resolve to pods, and pods are addressed by their own ports. The
Service port is a client-side abstraction that exists only before translation. Readers reasonably
assume the manifest's `port:` is the number to write; for any pod-backed peer it is not.

Corollary already paid for twice: an identity-plane client needs **two** lanes — one on the IdP for
the client's identity, and one for the bridge when the client reaches the issuer through it. The
failure signature of a missing pair is a hang followed by a client-side timeout, never a `403`.

## How to prove it rather than guess

1. `kubectl -n <ns> get cnp <idp-bridge> -o json | jq '.spec.ingress[].fromEndpoints[].matchLabels'`
   — is this client named at all?
2. The same for the client's own egress list, checking the **container** port.
3. After applying, the client's log stops showing `x509` / `context deadline exceeded`, and the
   token endpoint answers `400/401` with an OAuth body instead of timing out.

Design skill owner: `design-cilium-policy` (Hard Rules) — this TIL is the incident record, not the
rule.
