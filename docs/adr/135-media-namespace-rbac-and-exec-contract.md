# ADR-135: Media Namespace RBAC and Exec Contract

- **Status:** Proposed
- **Date:** 2026-11-21
- **Deciders:** Aner
- **Technical Domain:** Security / Cluster Access / Media
- **Related ADRs:** [ADR-112](112-scoped-debug-capability.md), [ADR-114](114-arr-stack-media-storage.md), [ADR-115](115-agent-exec-lanes.md), [ADR-117](117-media-capability-class-pss.md), [ADR-120](120-workload-rbac-resource-floor.md), [ADR-133](133-acquisition-writers-and-read-only-readers.md)

## Context

`media` holds the arr family around one shared `qbittorrent-data` claim (ADR-114/133). CNP, gateway auth and app auth bound network paths, but an API capability such as `pods/exec`, `pods/portforward` or `pods/attach` reaches past all three and can touch the same `/data`. A standing human credential or a wildcard Role has the same effect without leaving a per-operation decision in the plan.

ADR-115 prices verbs (read-only by default, mutation by ceremony) but names the read-only class per lane skill, not per namespace. ADR-117 chose `enforce: privileged` for `media` and described five compensators C1-C5, but none is wired; its promised `scripts/check-media-namespace.sh` gate does not exist. ADR-120's per-workload ServiceAccount floor is likewise a follow-up, not current state.

Kubernetes least-privilege practice, CIS-aligned hardening and OWASP Kubernetes Top Ten 2025 K02/K04/K10 (recorded at `docs/testing/security-cadence.md:45-68`) favour namespace-scoped Role/RoleBinding, minimal verbs, RBAC drift review and audit logging. They do not prescribe one document mapping every verb, subresource, gate and test for every namespace. A cluster-wide markdown baseline would be high-maintenance and evidence-poor; the proportionate slice is one ADR-governed `media` contract.

## Decision

1. **One namespace-scoped baseline.** This ADR plus `docs/conventions/media-rbac-baseline.md` governs `media` only. Owner: Aner (namespace/security owner). Gate: `scripts/check-media-rbac.sh`, a read-only scan of committed Role/ClusterRole fixtures; its test is `tests/scripts/test-media-rbac.sh`. No Kubernetes manifest, RBAC binding, PVC or namespace change is made here. A cluster-wide baseline is a non-goal; the trigger to generalize is "a second namespace needs the same matrix", at which point the matrix is promoted rather than copied ad hoc.
2. **Identities and verb split.** Four identities are in the matrix: human admin, agent lane, workload SA and controller. Read-only means `get`, `list`, `watch` (and `logs`), plus in-pod read-only CLI only when that lane's skill names the exact argv in its ADR-115 read-only class; output stays FORMA, never MATERIAL. No committed Role or ClusterRole grants `pods/exec`, `pods/portforward` or `pods/attach` to `media`. The baseline also forbids standing `secrets` reads and `create` on `serviceaccounts/token`; the fixture checker currently enforces only the three pod subresources, so the matrix remains the review contract for the other two. Mutation is per operation: the exact command and exact object are named, authorized and recorded verbatim in the plan Log (ADR-115 §4). One grant, one operation; no standing mutation authority, batch approval or speculative token.
3. **Occasional `/data` inspection.** Use ADR-112's throwaway privileged debug pod pattern: a reference manifest outside Flux-reconciled trees, created on demand for the inspection, read-only on `/data` where the mount permits, driven by an API-audited exec, and deleted on close. It is never a standing pod, never a workload and never an exemption from the writer/reader split. It is root-equivalent trust relocation, not reduced risk; any write from it still needs its own ceremony.
4. **Data visibility invariant.** Only declared writers mount the whole `qbittorrent-data` claim; readers use read-only `subPath` mounts (ADR-114/133). No pod gets a standing API path around that split. "Only Longhorn can see data" is not an attainable invariant: a mounted workload, a node-level privileged process or the ADR-112 debug pod can read the bytes. The enforceable claim is declared writers, RO readers and no standing exec/portforward/attach — not CSI exclusivity.
5. **Follow-ups, explicitly unwired.** ADR-117 C1-C5 are compensating controls, not active gates; `scripts/check-media-namespace.sh` (distinct from the unrelated `scripts/check-media.sh` asset checker) is absent. ADR-120's per-workload SA in Git with `automountServiceAccountToken: false` and zero bindings is a follow-up, not implemented here. No policy engine exists by repo non-goal (OWASP K04); `scripts/check-media-rbac.sh` checks committed intent only and substitutes for none of those controls.

## Consequences

### Positive

- One owner, one matrix and one local fixture gate replace an unbounded cluster-wide documentation project.
- Verb-level pricing keeps read verification self-service while making mutation name its object and leave a Log entry.
- The data claim contract is stated in terms that Kubernetes can actually enforce: mount shape plus absence of standing exec grants.

### Negative / Trade-offs

- Enforcement is pre-merge and fixture-level: a live RBAC change made outside Git is invisible to this checker until the absent namespace gate lands.
- Until ADR-120 lands, workload SAs are not yet one-per-workload; the matrix states the target, not verified current state.
- The ADR-112 debug pod is root-equivalent and API-audited, not harmless; its use is deliberately occasional.

### Limits

- **"Only Longhorn can see data" is unattainable** (ADR-114): the claim is mounted by declared writers and inspectable by privileged break-glass paths. The limitation is recorded here rather than papered over with a false exclusivity claim.
- Generalization is deferred by the second-namespace trigger above; no `docs/conventions/*rbac*all-namespaces*` standard is created.

## Non-Goals

- No cluster-wide RBAC contract, no new namespace, no PSS level change and no manifest/CNP/PVC edit.
- No live verification, cluster access, push or PR.
- No adoption of ADR-117 C1-C5, the absent namespace gate or ADR-120's per-workload SA floor.
