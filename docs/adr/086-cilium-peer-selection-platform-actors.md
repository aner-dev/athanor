# ADR-086: Cilium Peer Selection for Platform Actors Without `enforced-policy` Identity

## Status
Accepted

- **Date:** 2026-10-18
- **Last Reviewed:** 2026-10-18 (accepted in the `feat/ntfy` worktree; the §3 convergence mandate is applied there to forgejo + ntfy, while headscale, longhorn and the ADR-061 example correction remain open)
- **Deciders:** Aner
- **Technical Domain:** Networking (Cilium)
- **Supersedes:** None (new decision; informs ADR-061 revision)

## Context and Problem Statement

The label taxonomy (`docs/guides/labels-taxonomy.md`) declares `app.kubernetes.io/name` as the sole `enforced-policy` primary workload identifier (§53). However, several platform actors in this cluster carry **no `app.kubernetes.io/name`** label:

- **Flux notification-controller** (`flux-system`): carries only `app.kubernetes.io/component=notification-controller`, `serviceaccount=notification-controller`
- **local-path-provisioner** (`kube-system`): k3s-managed Deployment, bare `app=local-path-provisioner` (not in Cilium whitelist)
- **Cilium control-plane pods** (`kube-system`): `k8s-app=cilium-envoy`, `k8s-app=kube-dns`, etc.

Repo policies answer this three inconsistent ways:

| Policy | Peer | Selector Used | Justification |
|--------|------|---------------|---------------|
| `apps/forgejo/base/networking/cnp.yaml:12-19` | notification-controller | `k8s:io.kubernetes.pod.namespace: "flux-system"` | "Namespace IS the trust boundary" |
| `infra/core/storage/local-path/.../cnp.yaml:17` | local-path-provisioner | `io.cilium.k8s.policy.serviceaccount` + ns | "SA name is unique to this pod" |
| `apps/headscale/base/networking/cnp.yaml:91` | headscale-operator | `k8s:io.kubernetes.pod.namespace: "headscale-operator"` | "Ns pin tracks the controller" (peer HAS app name — suboptimal) |

Taxonomy constraints:
- `app.kubernetes.io/component` is `metadata-only WITH VIOLATIONS, do not extend` (§57)
- "New selector? It may read `enforced-policy` keys only" (§137) — `io.cilium.k8s.policy.serviceaccount` is not in the taxonomy table
- ADR-061 worked example cites retired `network-zone: observability` (DEAD per taxonomy §5/§8, 2026-10-06)

Live trigger: ntfy CNP must allow Flux notification-controller → ntfy:8080 for alert delivery. Hubble shows `6 DROPPED flux-system/notification-controller -> ntfy:8080` (only vmagent FORWARDED).

## Decision

### 1. Bless `io.cilium.k8s.policy.serviceaccount` as a Peer Selection Key

`io.cilium.k8s.policy.serviceaccount` is a **blessed** peer key for platform actors. It is:
- Cilium-native, stable, present on every pod
- More precise than namespace-only (distinguishes workloads in shared namespaces)
- Already used correctly in `local-path` CNP

### 2. Selector Hierarchy for Platform Actors (Most Precise → Least)

| Tier | Selector | When to Use | Example |
|------|----------|-------------|---------|
| **0** | `app.kubernetes.io/name` + `k8s:io.kubernetes.pod.namespace` | Peer HAS `app.kubernetes.io/name` (standard workload) | vmagent, vmalertmanager, rustfs, headscale-operator |
| **1** | `io.cilium.k8s.policy.serviceaccount` + `k8s:io.kubernetes.pod.namespace` | **Platform actor WITHOUT `app.kubernetes.io/name`**, stable SA | notification-controller, local-path-provisioner |
| **2** | `k8s:io.kubernetes.pod.namespace` ONLY | Platform actor in **dedicated single-purpose namespace** (no other workloads) | — (use Tier 1 where SA exists) |
| **FORBIDDEN** | `app.kubernetes.io/component` | Never — taxonomy `metadata-only WITH VIOLATIONS` | — |

### 3. Convergence Mandate (All Call Sites)

| Call Site | Current | Required Action |
|-----------|---------|-----------------|
| `apps/forgejo/base/networking/cnp.yaml` (Flux provider lane) | Tier 2 (ns-only) | **Add Tier 1**: `io.cilium.k8s.policy.serviceaccount: "notification-controller"` |
| `infra/core/storage/local-path/.../cnp.yaml` | Tier 1 ✓ | No change (reference implementation) |
| `apps/headscale/base/networking/cnp.yaml` (operator lane) | Tier 2 (suboptimal — peer HAS app name) | **Use Tier 0**: `app.kubernetes.io/name: "headscale-operator"` + ns |
| `infra/core/storage/longhorn/.../cnp.yaml` (rustfs egress) | Tier 2 (suboptimal — peer HAS app name) | **Use Tier 0**: `app.kubernetes.io/name: "rustfs"` + ns |
| `apps/observability/ntfy/base/networking/cnp.yaml` | MISSING (alert path dead) | **Add Tier 1**: `io.cilium.k8s.policy.serviceaccount: "notification-controller"` + ns |

### 4. Namespace-Pinning Blast Radius & Narrowing Condition

- **Tier 2 blast radius**: All pods in the source namespace. Acceptable **only** for dedicated namespaces (`flux-system`, `kube-system`, `cnpg-system`, `victoriametrics`).
- **Narrowing trigger**: If a namespace gains a second workload with different trust requirements, Tier 2 MUST be replaced with Tier 1 (SA) or Tier 0 (app name).

### 5. ADR-061 Worked Example Correction

Replace the stale example in ADR-061 (citing `network-zone: observability`) with:

```markdown
| Specific workload + placement constraint | Both, ANDed | notification-controller: SA=`notification-controller` + ns=`flux-system` | Least privilege across identity × category |
```

And add a row for Tier 1 in the peer-shape table.

---

## Consequences

### Positive
- **Single rule** replaces three ad-hoc patterns
- **Tier 1** uses stable Cilium identity (SA) — survives pod restarts, chart upgrades
- **ntfy alert path fixed**: notification-controller → ntfy:8080 FORWARDED
- **Auditability**: Every cross-namespace peer lane classified by tier

### Negative / Trade-offs
- Requires knowing the peer's ServiceAccount name (one-time lookup via `cilium-dbg endpoint get`)
- Tier 2 remains permitted for dedicated namespaces — but is a latent risk if namespace scope expands

---

## Required Changes (Blast Radius)

### 1. ADR Artifacts
- `docs/adr/086-cilium-peer-selection-platform-actors.md` (this file)
- `docs/adr/INDEX.md` (atomic row + chain update)
- `docs/adr/061-cilium-peer-selector-standard.md` (worked example correction — see ADR-086 §5)

### 2. Policy Edits (5 files)

| File | Change |
|------|--------|
| `apps/forgejo/base/networking/cnp.yaml` | Line 12-19: add `io.cilium.k8s.policy.serviceaccount: "notification-controller"` to Flux provider `fromEndpoints` |
| `apps/headscale/base/networking/cnp.yaml` | Line ~91: replace ns-only with `app.kubernetes.io/name: "headscale-operator"` + ns |
| `infra/core/storage/longhorn/.../cnp.yaml` | Line 47: replace ns-only with `app.kubernetes.io/name: "rustfs"` + ns |
| `apps/observability/ntfy/base/networking/cnp.yaml` | Add new ingress lane: Tier 1 selector for notification-controller |
| `docs/adr/061-cilium-peer-selector-standard.md` | Correct worked example (replace dead `network-zone` with valid Tier 1 + category) |

### 3. Live Verification (Per Policy Change)
- `cilium-dbg endpoint get <id>` — verify realized ingress includes peer identity
- `hubble observe --verdict DROPPED -n ntfy --duration 60s` — zero DROPPED for notification-controller → ntfy:8080
- `hubble observe --verdict FORWARDED -n ntfy --duration 60s` — required flows FORWARDED
- Scrape/probe targets: `health=up` (no regression)

---

## Migration & Rollback

**Migration** (single Flux cycle per workload):
1. Edit policy file
2. Flux reconciles → Cilium updates policy
3. Verify with Hubble (live proof)

**Rollback**: Revert policy file → Flux reconciles → original selector restored. No data loss.

---

## Related ADRs

- **Informs:** [ADR-061](061-cilium-peer-selector-standard.md) (worked example correction)
- **Complements:** [ADR-040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md) (format authority, superseded by ADR-081)
- **Complements:** [ADR-081](081-cilium-selector-implementation-standard.md) (selector mechanics)
- **Complements:** [ADR-085](085-app-template-workload-identity-standard.md) (workload identity standard)
- **Governed by:** [ADR-053](053-adr-lifecycle-standard.md), [ADR-055](055-adr-governance-standard.md)

---

## References

- `docs/guides/labels-taxonomy.md` v4.4 (closed-world label table)
- `docs/adr/061-cilium-peer-selector-standard.md` (Proposed — dual standard)
- Live Hubble evidence: `flux-system/notification-controller` identity 75039 labels
- `cilium-dbg endpoint get` output for all platform actors