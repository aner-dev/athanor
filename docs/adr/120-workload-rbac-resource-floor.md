# ADR-120: Cluster Workload RBAC and Resource Floor

- **Status:** Proposed
- **Date:** 2026-11-13
- **Deciders:** Aner
- **Technical Domain:** Security / Workload Isolation
- **Related:** ADR-117 (the capability-class admission gap this compensates), ADR-114 (single shared `/data`), ADR-094 (one PSS level per namespace), ADR-085 (workload identity labels)

## Context

### Four planes, four different questions

A workload in this cluster is bounded by four orthogonal mechanisms. They are
not interchangeable, and each one is blind to what the others see:

| Plane | Enforced by | Sees | `media/` today |
|---|---|---|---|
| Admission (PSS) | PSA labels on the namespace | pod **shape**: caps, uid, hostPath, seccomp | `privileged` + `warn: restricted` (ADR-117) |
| API authorization (RBAC) | apiserver, on token use | which API calls the pod's **identity** may make | chart-default SA, zero bindings, pod automount off |
| Network (CNP) | Cilium datapath | **packets** | `ccnp-global-zero-trust-baseline` + one CNP per workload |
| Consumption (Quota/LimitRange) | quota admission + limitrange admission | **aggregate consumption** | absent |

`media` being `privileged` means admission no longer bounds what a pod *may
be* (ADR-117). What still bounds it is identity, network, and consumption.
The first and last of those were never written down as a rule, so they
existed only by accident — and accidents are invisible in review.

### Measured audit (2026-11-13, read-only, in-tree)

- **RBAC inventory:** 8 non-vendored manifests carry 20 `ServiceAccount` /
  `Role` / `RoleBinding` / `ClusterRole` / `ClusterRoleBinding` objects —
  `apps/forgejo-runner/base/security/rbac.yaml`,
  `apps/portfolio-site/base/serviceaccount.yaml`,
  `infrastructure/controllers/core/networking/cilium/base/arp-watchdog-cronjob.yaml`,
  `infrastructure/controllers/core/security/{agent-observer,cert-manager,
  external-secrets}/…/rbac.yaml`,
  `infrastructure/controllers/core/security/openbao/base/storage/openbao-cronjob-scheduled-backup.yaml`,
  `infrastructure/controllers/core/storage/longhorn/base/snapshot-controller/snapshot-controller.yaml`.
  Every one of them is platform or runner: a component that genuinely talks
  to the API. The vendored Cilium chart's RBAC is out of scope by the
  `charts/` rule.
- **Resource floor inventory:** **zero** non-vendored `ResourceQuota` and
  **zero** `LimitRange` in the entire repo (the only hits are the vendored
  Cilium chart). 34 `Namespace` objects exist in-tree, 17 of them declared
  as `apps/*/base/namespace.yaml`. Quota policy exists as prose only.
- **Automount hygiene:** `automountServiceAccountToken: false` appears in
  9 manifests (all three `media` releases, forgejo, grafana, ntfy, renovate,
  ddns-updater, cloudflared). The setting exists — it is simply not a rule,
  and a workload that omits it keeps the token mounted with the namespace
  `default` identity behind it.
- **`media/` is correct by accident.** On the app-template 5.3.0 pin a
  per-release ServiceAccount named after the app is created by the chart, and
  `automountServiceAccountToken` already defaults to false, so pods run as
  `system:serviceaccount:media:prowlarr|qbittorrent|qui` with zero bindings —
  genuinely permissionless
  (`infrastructure/controllers/core/system/app-template/base/values.yaml:20-34`).
  But no SA object is in Git: the identity exists only because of a chart
  default, and turning that default off
  (`global.createDefaultServiceAccount: false`) silently drops the pod back to
  the namespace `default` SA — invisible in review, and the explicit `false`
  lines in the three media releases are documentation no-ops on this chart
  version, not a guarantee.
- **No policy engine, by explicit non-goal.** Nothing admits-and-rejects at
  runtime. Enforcement therefore has to be a repository check, pre-merge.

### The residual risk this ADR exists to close

PSS `privileged` does not widen RBAC (a root container cannot list pods
without a binding), and locked-down RBAC does not stop `NET_ADMIN`. The two
planes are independent, which is exactly why both need a floor: with
admission spent (ADR-117), identity and consumption are the only remaining
blast-radius controls that Git can own.

## Decision

**1. Every workload declares its own ServiceAccount in Git.** Path
`apps/<zone>/<app>/base/security/serviceaccount.yaml`, named identically to
the name the chart resolves for that release (so the reference is explicit,
not generated), wired from the app's `security/kustomization.yaml`. Flux
owns the object; keep/prune is stated in the app README.

**2. `automountServiceAccountToken: false` is set on the SA and on the pod.**
Both, deliberately: 5.x already defaults it to false, and a workload on a
3.7.3-pinned chart does not — an explicit SA-level default plus the pod-level
value covers both pins, and the pod-level value also documents that the
workload knows it needs no token. A workload that needs the token must
justify it in Git (see 3).

**3. Zero bindings is the default and the target state.** A workload that
never speaks to the apiserver gets no `Role` and no `RoleBinding`. An empty
`Role` (rule list `[]`) is **rejected**: it is review noise plus a foothold
that a later edit fills in without the reviewer re-deciding anything.

**4. Token opt-in is allowed only with a recorded reason.** A workload gets
API access when, and only when, its own process acts on API objects in its
own namespace (creating Job pods, leader-election Leases, reading a
ConfigMap/Secret at runtime, running an operator). The shape is fixed:

- namespaced `Role` + `RoleBinding` (never `ClusterRoleBinding` where a
  namespaced binding does the job);
- verbs enumerated — no `*`, no `deletecollection`/`create` unless the
  workload really performs them;
- `resourceNames` narrowed wherever the object set is closed;
- `automountServiceAccountToken: true` **justified in a comment next to the
  SA**, naming the call that needs it. Precedent: the Cilium arp-watchdog
  CronJob.

**5. Every namespace carries a `ResourceQuota` and a `LimitRange`.**
Namespace-level, committed next to the namespace object
(`apps/<zone>/base/quota.yaml` or per-app base when the namespace is
per-app), values derived from measured usage plus planned occupants and
recorded in the manifest comment. Because quota that covers cpu/memory makes
requests/limits mandatory at admission (a pod without them gets a `403`),
the `LimitRange` supplies `default`/`defaultRequest` so "declared" is never
ambiguous. `default` limit must exceed `defaultRequest` or the pod is
unschedulable.

**6. `media/` is the pilot, not the exception.** Conversion table for the
three workloads that exist today:

| Workload | SA in Git (`media/<name>`) | automount | bindings | Quota/LimitRange |
|---|---|---|---|---|
| prowlarr | yes — `global.createDefaultServiceAccount: false` + explicit name | false (SA + pod) | none (0 API calls) | ns-level (below) |
| qbittorrent (gluetun + qbit) | yes — same mechanism | false (SA + pod) | none (0 API calls) | ns-level |
| qui | yes — same mechanism | false (SA + pod) | none (0 API calls) | ns-level |
| future family charts (Radarr/Sonarr/Lidarr/Bazarr/Jellyfin/Navidrome, plus audiobookshelf per ADR-121) | yes, in the same base shape | false unless justified | none unless justified | inherit ns-level |

ns-level floor for `media` at authoring time (edit when the family grows):
`requests.cpu 4`, `requests.memory 8Gi`, `limits.cpu 8`, `limits.memory 16Gi`,
`pods 12`, `deployments 10`, `persistentvolumeclaims 10`,
`requests.storage 100Gi` (67Gi live + 7 planned + growth);
LimitRange `min 10m/16Mi`, `default 250m/256Mi`, `defaultRequest 100m/128Mi`,
`max 2000m/4Gi`. Quota never inspects `accessMode`; RWO is enforced by the
binder, not by quota.

**7. Enforcement is a repository check, pre-merge — never a policy engine.**
The check (per-namespace gate, first instance `media`) fails on: workload
without a committed SA; `automountServiceAccountToken` not false on SA and
pod; any `Role`/`RoleBinding`/`ClusterRole`/`ClusterRoleBinding` in the app
tree without a justification line; missing `ResourceQuota` or `LimitRange`
for the namespace; a quota sum above the recorded ceiling. It ships with an
**empty baseline** (empty = zero findings, and a stale baseline entry is
itself a failure), is wired as a SIGNAL first, and is promoted to GATE only
after a recorded green streak on `main` with a measured 8–20s runtime — the
new-gate doctrine in `AGENTS.md`. This ADR fixes the *floor*, not the check
script; the concrete gate for `media/` (path-scoped job, ruleset, baseline
path) is specified in ADR-117's amendment.

## Consequences

- Identity becomes reviewable: the SA is a diff, and a chart knob flip that
  would silently fall back to `default` is now a visible regression.
- A pod that never needed a token stops carrying one, so a compromised
  container has nothing to authenticate with — the permission set is empty,
  not "small".
- Quota turns invisible consumption into a bounded number, and makes
  "requests/limits declared" mandatory rather than stylistic. The cost is
  real: a rollout with no requests now fails at admission (`403`) instead of
  scheduling, and that failure surfaces in Flux as a new error class.
- LimitRange defaults are admission-time only; a running pod is never
  retro-mutated by a later LimitRange edit. Values must be right before the
  first reconcile of a new namespace.
- Two new recurring chores: a new namespace must ship quota+LimitRange with
  its namespace object, and a quota raise is its own reviewed change (never
  folded into an app bump).
- No protection is added where CNP already rules (packets) or where PSS is
  spent (shape). This ADR does not make `media` safe; it makes the three
  remaining planes explicit, which is all Git can do without a policy
  engine.
- Cluster-scoped controllers still need ClusterRole/Binding; this ADR adds a
  justification, not a prohibition, and deliberately does not touch the
  existing 20 objects (no retroactive churn).
- `docs/guides/security-baseline.md` and `namespace-label-contract.md` gain
  a companion rule for quota/limits; neither is rewritten here.

## Considered Options

- **Status quo (chart-generated SA, no quota):** rejected — the identity is
  invisible in Git and reversible by one chart knob; consumption is
  unbounded.
- **A `Role` with an empty rule list for every workload:** rejected —
  semantically identical to no Role, adds objects to review, and creates the
  foothold rule 3 forbids.
- **One `ClusterRole` reused cluster-wide, bound per namespace:** rejected —
  RBAC is purely additive with no deny, so a shared ClusterRole means one
  edit widens every namespace at once.
- **Automount off only at pod level:** rejected — every new workload that
  forgets the field mounts a token for the namespace `default` identity.
- **OPA/Kyverno/Gatekeeper admission policy:** rejected — the repo has no
  policy engine by explicit non-goal; a repo check gives the same pre-merge
  signal without adding a runtime dependency that can reject reconciles.
- **Per-workload quota:** rejected — quota is namespace-scoped; per-pod
  bounding is what LimitRange and the pod's own `limits` are for.

## Related ADRs

- ADR-117 (Capability-Class Privileged for the Media Namespace) — the
  admission floor this ADR compensates for; its amendment records the
  compensation stack and the `media/` CI gate spec.
- ADR-114 (arr-stack Media Storage Strategy) — `requests.storage` in the
  quota refers to the single shared `/data` claim.
- ADR-094 (Observability Namespace Topology) — "one PSS level per
  namespace", the same namespace-scoped framing applied to consumption.
- ADR-085 (app-template Workload Identity Standard) — the chart name
  resolution the SA name must match.
- ADR-115 (Agent Exec Lanes) — the human/agent identity plane; distinct
  from, and not a substitute for, workload identity.
- ADR-121 (Audiobook engine choice) — the first planned occupant of the
  `media` RBAC/quota floor after the pilot workloads.

## References

- RBAC reference (additive-only, no deny verb, `resourceNames` narrowing):
  https://kubernetes.io/docs/reference/access-authn-authz/rbac/
- RBAC good practices (namespace-level grants, weak intra-namespace
  boundaries, pair RBAC with PSS, `automountServiceAccountToken: false`):
  https://kubernetes.io/docs/concepts/security/rbac-good-practices/
- Configuring ServiceAccounts (`default` SA per namespace, pod-level field
  wins over the SA, projected `TokenRequest` tokens):
  https://kubernetes.io/docs/tasks/configure-pod-container/configure-service-account/
- Resource quotas (`403` on violation; cpu/memory quotas force
  requests/limits; scopes; `requests.storage`, `persistentvolumeclaims`,
  `<class>.storageclass.storage.k8s.io/requests.storage`; quota never sees
  `accessMode`):
  https://kubernetes.io/docs/concepts/policy/resource-quotas/
- LimitRange (admission-time `default`/`defaultRequest`, min/max, ratio;
  never applied to running pods; `default` below `defaultRequest` =
  unschedulable):
  https://kubernetes.io/docs/concepts/policy/limit-range/
- Pod Security Standards:
  https://kubernetes.io/docs/concepts/security/pod-security-standards/ and
  Pod Security Admission:
  https://kubernetes.io/docs/concepts/security/pod-security-admission/
