# TIL 2026-11-07 — Gateway is north-south only; east-west goes ClusterIP

## Rule

The Gateway API / Envoy edge routes **north-south** traffic only: external
clients and browsers reaching exposed services. **East-west** traffic
(pod→service, controller→registry, daemon→Forgejo) must use the Service
ClusterIP directly and never depend on the edge URL. Depending on the edge
from inside the cluster is fate-sharing with the least reliable leg: when
the edge datapath breaks, every internal control loop breaks with it, while
everything it serves stays healthy.

## Why (measured 2026-11-02 → 2026-11-07, not asserted)

- Pod→Gateway-L7 dies with no trace (timeout, `upstream_cx_total 0` on
  Envoy) while host→same-URL answers in ms — reproduced in a clean k3d lab
  with Cilium defaults, so it is implementation behavior, not our config
  (`odd/tasks/gateway-envoy-repair.md` L38–L40).
- That one dead leg stalled three independent consumers that all used the
  public URL from inside: CI daemon fetch (133s `ls-remote` timeouts),
  registry scans (token-realm detour through the gateway), job checkouts.
- Each was restored by pointing the consumer at the ClusterIP
  (LANE-C for CI: `docs/til/2026-11-07-ci-fetch-via-clusterip-lane-c.md`;
  R1/R2 precedents), with zero datapath changes.

## Nuance (what the rule does NOT say)

- L7 at the edge is not "unnecessary": TLS termination and hostname routing
  for browsers/external clients is its job. The error was never "using L7" —
  it was **internal consumers using the edge URL**, a convenience (one URL
  everywhere + real TLS) that silently became a dependency.
- Plain HTTP inside the trust boundary is acceptable (same rationale as
  R1/LANE-C): CNP zero-trust still applies at L3/L4, and the SOPS/Teller
  secret boundary is unchanged (names, never values).
- Single-URL convenience remains fine for humans and external systems; the
  rule binds **cluster-internal clients only**.

## Open application (staged, not implemented)

Registry scans (`ImageRepository/portfolio-site`) still go through the
gateway and stall on the token realm. The reflector already targets the
ClusterIP (R2), but its `dockerconfigjson` is keyed to
`registry.athanor.local`, so requests arrive anonymous and detour to the
gateway realm. Fix direction: a second `auths` entry keyed to the
in-cluster host with the same Vault-sourced credentials (template-only
change in `apps/portfolio-site/base/externalsecret-registry.yaml`, no new
secret values). Verify live: ESO refresh → `ImageRepository Ready=True`.
Needs its own lane + human order (secret-adjacent, wider blast radius than
CI).
