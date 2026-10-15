# ADR-081: Cilium Selector Implementation Standard (Executable Gates)

## Status

**Proposed**

- **Date:** 2026-10-15
- **Deciders:** Aner
- **Technical Domain:** Networking (Cilium)
- **Supersedes:** [ADR-040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md)

## Context

ADR-040 (Accepted) governed two things: namespace-prefixed `matchLabels` keys and a `matchExpressions` restriction (multi-value `In` / `NotIn` only). A fresh analysis — deliberately not assuming ADR-040 — converged on a wider, executable standard with three findings ADR-040 does not cover:

1. The `matchExpressions` restriction is stated but not executable: no procedure tells an author (human or agent) which form a given peer set requires. The 7 live `matchExpressions` sites were never audited against it.
2. The identity-whitelist constraint is unknown to policy authors. Cilium builds eBPF security identities only from labels matching the `labels:` patterns in `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml` (plus Cilium's auto-added defaults). A selector on a non-participating key is valid YAML that matches NOTHING, silently, under default-deny. This is the same failure class as the namespace-label contract's fail-closed-silent, with no pre-check anywhere.
3. Format-vs-lane is misremembered in practice: commit `7e6d2ac` (ADR-061 short-form normalization) was messaged as "ADR-040 long form". ADR-061 owns the WHEN (short identity vs long category); this record owns the HOW (exact vs set matching) and the CAN (whitelist participation).

Live proofs produced during this analysis: `c754ec4` (local-path API `:443` gap — ClusterIP serves 443, CNP allowed only 6443) and `e7c2d73` (cert-manager world `:53` for `--dns01-recursive-nameservers-only` public-view self-checks).

## Decision

1. **Supersede ADR-040.** ADR-040 is superseded by ADR-081 (this record). Its Context, Decision, and Consequences remain unchanged as history.
2. **Gate A — exact vs set matching (count/operator test).** One exact value → `matchLabels` (O(1) lookup, readable). `In` with 2+ values, any `NotIn`, or `Exists`/`DoesNotExist` → `matchExpressions`. A single-value `In` is a review failure: rewrite as `matchLabels`. In `fromEndpoints`/`toEndpoints` lists (OR semantics), distinct peers are separate entries with per-peer comments; `In[]` is reserved for true categories that move together (versions, tiers).
3. **Gate B — whitelist pre-check (fail-loud).** Before authoring any selector, every `matchLabels` key must trace to either the helm-release `labels:` list or Cilium's auto-added defaults (`reserved:.*`, `io.kubernetes.pod.namespace`, `io.cilium.k8s.namespace.labels`, `app.kubernetes.io`, policy cluster/serviceaccount). No trace → STOP, do not author. Adding a new label prefix to any selector REQUIRES editing `labels:` first; the change needs agent+operator restart and applies to NEW identities only (old identities are garbage-collected).
4. **Gate C — lanes stay with ADR-061.** Short (`k8s:io.kubernetes.pod.namespace`) for singleton peers, long (`io.cilium.k8s.namespace.labels.*`) for open categories, ANDed for workload+placement. This record does not restate ADR-061.
5. **Corollaries (live-proven, not new mandates).** API egress covers ClusterIP `:443` AND node `:6443` (in-cluster clients dial `KUBERNETES_SERVICE_HOST:443`); world `:53` is legitimate when the workload declares public-view DNS (cert-manager `dns01-recursive-nameservers-only`).

## Consequences

### Positive

- **Selectors become checkable:** three gates any reviewer (or script) can apply without Cilium internals knowledge; silent-match-nothing becomes a loud stop.
- **Whitelist is load-bearing documentation:** the helm-release list is the SSOT, the README mirrors it, the skill points at both — one direction of reference, no copies of rules.
- **Honest scope:** ADR-061 keeps the lanes; this record keeps the mechanics; neither restates the other.

### Negative / Trade-offs

- **Two entries suspected redundant, kept deliberately:** `k8s:app.kubernetes.io` and `k8s:io.kubernetes.pod.namespace` may duplicate Cilium auto-defaults — unproven in BOTH directions from docs alone (source-sensitive matching semantics). Removal needs an agent restart to take effect and risks silent cluster-wide breakage for zero functional gain. Verdict: DOCUMENTED NO-CHANGE until proven via staged test. See convention doc audit queue.
- **Audit debt outstanding:** 7 `matchExpressions` sites unaudited, 2 bare-namespace sites (`forgejo-runner:15`, `cert-manager:18`) unnormalized.

## Related ADRs

- **Supersedes:** [ADR-040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md) (Superseded by ADR-081)
- **Lanes (untouched):** [ADR-061](061-cilium-peer-selector-standard.md) (Proposed — WHEN short/long; this record HOW/CAN)
- **Router:** [ADR-057](057-cilium-identity-matching-consolidation.md) (Proposed — routes here for mechanics)
- **DNS baseline:** [ADR-037](037-cluster-wide-coredns-egress-ingress-baseline.md) (Accepted — data-plane DNS)
- **Governed by:** [ADR-053](053-adr-lifecycle-standard.md), [ADR-055](055-adr-governance-standard.md)
