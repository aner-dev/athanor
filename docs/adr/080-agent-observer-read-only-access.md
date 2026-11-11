# ADR-080: Read-Only Observer Identity for AI Agents

- **Status:** Superseded by ADR-115 (Agent Exec Lanes — Read-Only by Default, Mutation by Ceremony)
- **Date:** 2026-10-14
- **Deciders:** Aner
- **Technical Domain:** Security / Cluster Access
- **Related ADRs:** ADR-038 (least-privilege ServiceAccounts), ADR-048 (SA-token policies), ADR-016 (vmagent observer precedent)

## Context

AI agent sessions run in a sandbox with no kubeconfig: every live verdict
(targets UP, hubble drops, label census) is collected by the human and pasted
back. This is slow but safe — the human's kubeconfig is cluster-admin, and
handing it to a sandbox that executes generated commands and reads
third-party repo content would make every session a cluster-admin insider
(prompt-injection via repo content becomes privilege escalation).

The request (2026-10-14, CCNP observability-egress session): give agents
eyes without hands — a scoped read-only credential for verification loops.

## Decision Drivers

- Least privilege (ADR-038): no broad scopes for narrow needs.
- GitOps purity: no agent-side `apply`/`exec` bypassing Flux review.
- Blast radius of a leaked sandbox token must be bounded and expiring.
- Precedent exists: vmagent's ClusterRole is already a cluster-wide
  read-only observer for discovery (ADR-016).

## Decision

1. **Agents never receive the admin kubeconfig.** That prohibition stands.
2. A dedicated `agent-observer` ServiceAccount (`kube-system`) with a
   ClusterRole granting ONLY `get,list` on observability-relevant resources:
   `pods`, `services`, `endpoints`, `namespaces`, `nodes` (no `proxy`),
   `vmservicescrape`, `vmpodscrape`, `vmprobe`, `vmnodescrape`,
   `ciliumclusterwidenetworkpolicies`, `ciliumnetworkpolicies`,
   `helmreleases`, `kustomizations`, `persistentvolumeclaims`,
   `persistentvolumes`.
3. **Structural denials** (as important as the grants): no `secrets`, no
   `configmaps`, no subresources (`pods/exec`, `pods/portforward`,
   `pods/attach`, `*/proxy`), no wildcards, no `watch`, no impersonation.
   Hands are removed at the API layer, not by promise.
4. **Credential lifecycle:** per-session bound tokens minted by the human
   (`kubectl create token agent-observer --duration=8h`); kubeconfig
   assembled OUTSIDE the repo (`~/.kube/`, never committed). Expiry is
   automatic; revocation is binding deletion.
5. Manifest lives in `infrastructure/controllers/core/security/agent-observer/`
   and reconciles via Flux like any workload (wiring follow-up, not in draft).

## Consequences

- Agents can self-serve read verification (label censuses, scrape states,
  policy reads) instead of paste-roundtrips; mutations stay human-gated.
- Residual risk, stated honestly: a token stolen from the sandbox reads
  cluster topology for up to 8h (names, labels, states — never secrets).
  Accepted against the alternative (standing admin in the sandbox).
- k3s audit policy for the observer identity is a hardening follow-up,
  not part of this decision.
