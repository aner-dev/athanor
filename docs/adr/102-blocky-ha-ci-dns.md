# ADR-102: Blocky HA (2 Replicas + PDB) for CI-Critical DNS

## Status

**Proposed**

- **Date:** 2026-10-28
- **Deciders:** Aner
- **Technical Domain:** Networking / DNS (also CI reliability)

## Context

The CI flake (`Could not resolve host: forgejo.athanor.local`, death ~1 s)
was traced to the DNS chain, not the workflows (`odd/tasks/ci-flake-hardening.md`
L9, `odd/tasks/ci-dns-blocky-ha.md` E1–E6):

- Job containers resolve through pasta's forwarder (10.89.16.1) → host
  resolv.conf → Blocky LB (.242) first, Quad9 second.
- Quad9 answers NXDOMAIN for `*.athanor.local` (measured). Any Blocky blip
  fails over to Quad9 → definitive NXDOMAIN → job death.
- Blocky ran **1 replica**: every restart, rollout, or eviction was a total
  internal-DNS outage (1 restart observed same-day; CoreDNS 17 restarts,
  runner pod 6 restarts show the churn this single point absorbs).
- Cilium investigated and discarded: the :443 Gateway lane is 10/10 stable;
  the failure is DNS-stage, pre-TCP.

## Decision

- Blocky Deployment `replicas: 1 → 2` with PodDisruptionBudget
  (`maxUnavailable: 1`): one pod always serves through voluntary
  disruptions; a crash takes down half the capacity, not the zone.
- Host `/etc/resolv.conf` keeps Quad9 **only** as an operator decision with
  the poison documented (runbook §10): with Blocky HA, the fallback should
  never fire for internal names; if it fires, the NXDOMAIN is the signal,
  not the disease. Removing Quad9 is NOT decided here (host file, outside
  the repo; external-DNS needs of host processes belong to the operator).

## Alternatives Considered (and Discarded)

1. **`--add-host` in runner container options.** Hardcodes the Gateway VIP
   in the repo; excluded since ci-checkout-declarative S1 (same class as the
   rejected `--add-host` there). VIP rotations would silently break CI.
2. **Host-network job containers.** Shares the host netns to inherit its
   resolver: trades a DNS flake for a security posture change. Disproportionate
   while Blocky HA removes the blip source.
3. **Removing Quad9 from host resolv.conf now.** Effective against the
   poison, but the file is host-owned (not in tofu, not in GitOps) and host
   processes may want external fallback. Operator call, documented in the
   runbook — not smuggled into a repo commit.
4. **Cilium changes.** No evidence implicates Cilium (see Context). Changing
   CNI/Gateway config against a DNS-stage failure would be surgery on the
   wrong organ.

## Consequences

- Rollout restarts one pod at a time (PDB); brief single-pod service during
  the rollout itself — accepted, one-time.
- 2 × 10m CPU / 64Mi requests: negligible on this node.
- Does NOT fix a simultaneous 2-pod loss (node down takes both): that is a
  total outage by definition (runbook §7), correctly out of scope.
- Related: ADR-101 (checkout retry, layer B), runbook §10, TIL (Quad9-poison).
