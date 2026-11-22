# Media Namespace RBAC Baseline

Scope: `media` only, per [ADR-135](../adr/135-media-namespace-rbac-and-exec-contract.md). This is an enforceable matrix over committed intent, not a cluster-wide standard; the generalization trigger is "a second namespace needs the same matrix". Kubernetes RBAC answers "may this identity call this API verb on this object"; it is **not ABAC** — device, time and data classification are not inputs here. There is **no policy engine** in this repo by explicit non-goal (OWASP K04 in `docs/testing/security-cadence.md`), so PSS + pre-merge checks are the substitutes, not runtime authorization.

## Matrix

| Identity | Namespace / resource | Allowed verbs | Forbidden subresources / objects | Enforcement point | Owner |
|---|---|---|---|---|---|
| Human admin | `media` core objects (`pods`, `pods/log`, workload objects); no standing binding | `get`, `list`, `watch`; read-only in-pod CLI only when a skill names the exact argv in its ADR-115 read-only class | `pods/exec`, `pods/portforward`, `pods/attach` as standing grants; `secrets` read; `create` on `serviceaccounts/token` (`create/token`) | session-scoped credential per operation; ADR-115 ceremony + plan Log | Aner |
| Agent lane | same as human, `live` lane read-only always | `get`, `list`, `watch`, `logs`; named read-only CLI class only | same three pod subresources, `secrets`, `create/token`; no batch or speculative grant | lane skill read-only class (ADR-115 §2) + per-operation Log entry (§4) | lane skill maintainer |
| Workload SA | own `media` objects; zero bindings by default | only explicitly declared object + verb, never wildcard | `pods/exec`, `pods/portforward`, `pods/attach`, `secrets`, `create/token`; no reuse across workloads | Git review + ADR-120 floor (follow-up, not wired here) | workload owner |
| Controller (Flux, Longhorn, ESO) | controller-owned objects outside the `media` workload lane | controller-scoped verbs under its own RBAC | no standing exec/portforward/attach into `media`; no media workload SA reuse; `secrets` only in ESO's declared projection lane | GitOps ownership boundary + controller RBAC | platform owner |

## Read-only vs mutation

- **Read-only:** `get/list/watch` and `logs` are the default. An in-pod admin CLI read is read-only only because a lane skill lists that exact command in its ADR-115 class; output is FORMA (names, labels, states, counts), never MATERIAL (token, password, key, `Secret` payload).
- **Mutation:** no standing grant. Every operation names its exact command and exact object, is authorized once, and is recorded verbatim in the plan Log (ADR-115 §4). `create/token` and any `pods/exec` mutation are ceremonies, never permanent Role rules.
- **`secrets`:** no human, agent or workload read in `media`. ESO projects only declared keys from OpenBao; values are never printed.
- **Pod subresources:** `pods/exec`, `pods/portforward` and `pods/attach` are forbidden in committed Role/ClusterRole rules reaching `media`, including via wildcard shapes. A read-only exec is an authorized session action under ADR-115, not a committed RBAC object.
- **Data:** only declared writers mount the whole `qbittorrent-data` claim; readers mount RO `subPath` (ADR-114/133). Occasional `/data` inspection uses ADR-112's throwaway privileged debug pod, deleted on close; "only Longhorn can see data" is unattainable (ADR-135 Consequences).

## Gate and debt

- **Now:** `bash scripts/check-media-rbac.sh apps/media` scans committed YAML only (no cluster access) and is proved by `tests/scripts/test-media-rbac.sh` with clean and dirty fixtures.
- **Absent:** `scripts/check-media-namespace.sh`, the ADR-117 namespace gate. ADR-117 C1-C5 are compensating-but-unwired; ADR-120's per-workload SA floor is a follow-up. This checker does not substitute for either.

## Records

- [ADR-135](../adr/135-media-namespace-rbac-and-exec-contract.md) — owner, decision and unattainable-invariant limit.
- [ADR-115](../adr/115-agent-exec-lanes.md) — read-only class per skill, mutation by ceremony.
- [ADR-117](../adr/117-media-capability-class-pss.md) — `media` PSS exception, C1-C5 and the missing gate.
- [ADR-120](../adr/120-workload-rbac-resource-floor.md) — per-workload SA floor (follow-up).
- [ADR-112](../adr/112-scoped-debug-capability.md) — throwaway privileged debug pod.
- [ADR-114](../adr/114-arr-stack-media-storage.md), [ADR-133](../adr/133-acquisition-writers-and-read-only-readers.md) — single claim, writers and RO readers.
