# ADR-085: app-template Workload Identity Standard (Label Override via extraSelectorLabels)

## Status
Accepted

- **Date:** 2026-10-18
- **Last Reviewed:** 2026-10-18 (pre-acceptance correction, see "Mechanism Revision": the override key is version-gated, and the migration recreates each workload)
- **Deciders:** Aner
- **Technical Domain:** Networking (Cilium), Observability, GitOps
- **Supersedes:** None (new decision)

## Context and Problem Statement

The `app-template` chart (OCI `ghcr.io/bjw-s/helm/app-template`, shared `OCIRepository app-template` in `flux-system`, currently 3.7.3) labels every pod and Service with standard Kubernetes labels derived from the **Helm release name**:

- `app.kubernetes.io/name: <release-name>`
- `app.kubernetes.io/instance: <release-name>`

Exact source, verified in-worktree against the chart contents: `app.kubernetes.io/name` is rendered by `charts/common/templates/lib/metadata/_selectorLabels.tpl` as `include "bjw-s.common.lib.chart.names.name"`, which resolves to `global.nameOverride | nameOverride | .Chart.Name` (`charts/common/templates/lib/chart/_names.tpl`). app-template then pins that default in `templates/common.yaml`:

```yaml
{{ if not .Values.global.nameOverride }}
global:
  nameOverride: "{{ .Release.Name }}"
{{ end }}
```

That hardcoded default — not `.Chart.Name`, and not the release name by Helm's own doing — is what makes the label `<namespace>-<HelmReleaseName>`.

The Flux `helm-controller` default release name is `<namespace>-<HelmReleaseName>`. Concrete examples:
- HelmRelease `ntfy` in namespace `ntfy` → release `ntfy-ntfy` → labels `app.kubernetes.io/name: ntfy-ntfy`
- HelmRelease `forgejo-runner-hr` in namespace `forgejo-runner` → release `forgejo-runner-forgejo-runner-hr` → labels `app.kubernetes.io/name: forgejo-runner-forgejo-runner-hr`
- HelmRelease `atuin` in namespace `atuin` → release `atuin-atuin` → labels `app.kubernetes.io/name: atuin-atuin`
- HelmRelease `blocky` in namespace `blocky` → release `blocky-blocky` → labels `app.kubernetes.io/name: blocky-blocky`
- HelmRelease `blocky-ui` in namespace `blocky` → release `blocky-blocky-ui` → labels `app.kubernetes.io/name: blocky-blocky-ui`

Repo selectors throughout (Cilium `endpointSelector`/`fromEndpoints`, VictoriaMetrics `VMServiceScrape`/`VMProbe`/`VMPodScrape`) assume `app.kubernetes.io/name: <app>` (the semantic app name). For app-template workloads they match **nothing**, and the failure is **SILENT**: no error, the policy or scrape simply does not apply.

### Live Evidence (2026-10-18, single node `athanor-node-01`)

1. **Cilium plane**: `CiliumNetworkPolicy ntfy-cnp` declared `endpointSelector.matchLabels: app.kubernetes.io/name: ntfy`. `cilium-dbg endpoint get` reported `status.policy.realized.allowed-ingress-identities: [1]` — identity 1 is `reserved:host` only. The policy was inert: gateway reach, metrics scrape, and alert delivery were all denied. Changing the selector to `ntfy-ntfy` produced the realized rule `tier 200 / port 8080 -> [cilium-envoy, vmagent, vmalertmanager]`.

2. **VictoriaMetrics plane**: `VMServiceScrape ntfy-scrape` declares `spec.selector.matchLabels: app.kubernetes.io/name: ntfy`; the chart's Service carries `app.kubernetes.io/name: ntfy-ntfy` → no match.

3. **Related (already fixed, not re-litigated)**: The live `ntfy` Namespace carried zero `athanor.io/*` labels, so every namespace-gated CCNP silently did not apply (see `docs/guides/labels-taxonomy.md:50`, "Missing label fails closed and silent").

### Repo Constraints the Decision Must Respect

- `docs/guides/labels-taxonomy.md:53` — `app.kubernetes.io/name` is `enforced-policy`, "Primary workload identifier; AND freely with category labels".
- `docs/guides/labels-taxonomy.md:57-59` — `app.kubernetes.io/component`, `part-of`, `instance` are `metadata-only` WITH VIOLATIONS, "do not extend". None may become the substitute selector.
- `docs/guides/labels-taxonomy.md:137` — "New selector? It may read `enforced-policy` keys only."
- `docs/adr/061-cilium-peer-selector-standard.md` — Short identity + long category peer-selector shape (Proposed). Its worked example cites the Grafana rule ANDed with `network-zone: observability`, a selector that `labels-taxonomy.md` §5 + §8 declared DEAD and CLOSED on 2026-10-06. If this decision touches peer selectors, that example needs correcting.
- `docs/guides/namespace-label-contract.md` — Namespace label contract.
- `docs/adr/045-SSOT-kustomization-labels.md` — Never declare the same label key both in a HelmRelease `commonLabels` and in the Kustomization `labels` transformer (duplicate-key collision).
- `docs/adr/063-scrape-label-selector-standard.md` — Scrape kind lanes (`scrape-target`) and the probe lane.
- `infrastructure/controllers/core/networking/cilium/production/network-policies/` — CCNP set. `ccnp-global-zero-trust-baseline` is cluster-wide default-deny; `ccnp-infra-observability-baseline` holds `ccnp-vmagent-egress` and `ccnp-metrics-target-ingress`.
- ADR-053 (lifecycle) and ADR-055 (governance) for authoring this ADR.

### Option Space Evaluated

| Option | Description | Verdict |
|--------|-------------|---------|
| **A (spec.releaseName)** | Set `spec.releaseName` on each HelmRelease to the app name (e.g., `ntfy`). | **REJECTED**. Renaming a live Helm release means helm-controller sees a different release; the old release object and its rendered resources persist → name collisions unless the old release is uninstalled first. Causes downtime. `global.fullnameOverride` is already set (resource names pinned) yet the label still follows release name, so it is not the knob. |
| **B (Formalize the hardcode)** | Select the live release-derived label everywhere, as `forgejo-runner/cnp.yaml` and `ntfy/cnp.yaml` already do. Reproduce in every app-template app, in both planes. | **REJECTED**. Couples every selector to `<namespace>-<HelmReleaseName>`. Renaming a HelmRelease or moving an app between namespaces breaks selectors **silently** — the exact failure mode being fixed. |
| **C (Chart values label override)** | Override `app.kubernetes.io/name` to the semantic app name with a chart values knob: `controllers.<name>.extraSelectorLabels` on app-template **≥5.3.0**, or the equivalent `global.nameOverride` on the **pinned 3.7.3** (the controller-level key does not exist there — see "Mechanism Revision"). | **ACCEPTED**. Keeps `app.kubernetes.io/name` as the taxonomy's primary workload identifier. Decouples selectors from release naming convention. Minimal migration: only HelmRelease values. Existing peer selectors (scrapes, probes, other CNPs, CNP `endpointSelector`) already use the app name and start working. Rollback is straightforward, but the workload object must be recreated because its selector is immutable (see "Migration and Rollback Path"). |

## Decision

**Adopt Option C: override `app.kubernetes.io/name` to the semantic app name (`<app-name>`) with a chart values knob on each app-template workload.**

### Exact Mechanism

The override key is version-gated. Use whichever branch exists on the chart the workload is pinned to; both produce the same closed set of changes.

**A. app-template ≥5.3.0 (the target mechanism).** For the primary controller:

```yaml
controllers:
  <controller-name>:
    extraSelectorLabels:
      app.kubernetes.io/name: "<app-name>"   # e.g., "ntfy", "atuin", "blocky", "blocky-ui", "forgejo-runner"
```

Per the common library (which app-template wraps), `extraSelectorLabels`:
- Is included in **pod labels**
- Is used in **generated selectors** for workloads, Services, policies, PodMonitors, disruption budgets, and default topology spread constraints
- **Overrides the standard selector labels** and takes precedence over regular pod labels
- Resource-specific `extraSelectorLabels` apply only to that resource's selector

It is rendered by `charts/common/templates/lib/controller/metadata/_selectorLabels.tpl`, which merge-overwrites the controller's selector labels with it before they reach pods, workload selectors and generated selectors.

**B. app-template 3.7.3 (the OCI source currently pinned by this repo).** The controller-level key does not exist on this version, so the equivalent — and schema-valid — knob is the one app-template itself defaults to:

```yaml
global:
  fullnameOverride: <app-name>   # already set in every workload here (pins resource names)
  nameOverride: "<app-name>"     # NEW: pins app.kubernetes.io/name
```

`names.name` feeds `selectorLabels` (`charts/common/templates/lib/metadata/_selectorLabels.tpl`), so this single value propagates consistently to pod labels, the Deployment `spec.selector` and pod template, the Service labels, and the Service `spec.selector` — the same closed set branch A produces. On 3.7.3 it is the only working path.

### Mechanism Revision (2026-10-18, pre-acceptance)

This ADR was drafted citing `controllers.<name>.extraSelectorLabels` as the mechanism, read from the app-template documentation — which documents the current v5 line. Verified in-worktree against the chart actually pinned (`~/.cache/helm/repository/app-template-3.7.3.tgz`):

1. **The key does not exist on 3.7.3.** Rendering the ntfy values with it fails schema validation: `app-template: - controllers.ntfy: Additional property extraSelectorLabels is not allowed` (`controllers.*` carries `additionalProperties: false`). On a live cluster that is an `InstallFailed` — the same failure class already hit on this workload with `image.digest`.
2. **Even if it passed, it would be a silent no-op there.** On 3.7.3 only two templates read `extraSelectorLabels` — `charts/common/templates/classes/_service.tpl` and `classes/_networkpolicy.tpl` — both object-level (per Service, per `networkPolicies` entry). There is no controller-level consumer. A silent no-op is precisely the failure mode this ADR exists to eliminate, so the key must never be used on a version that ignores it.
3. **Version gate, verified tag by tag against the registry:** absent on 3.7.3, 4.0.0, 4.6.2, 5.0.0, 5.0.1, 5.1.0, 5.2.0, 5.2.1; present from **5.3.0** (the latest release at the time of writing).
4. **Branch B does not decay.** 5.3.0 keeps the identical `global.nameOverride` default branch, so a workload migrated with B stays correct — and needs no rework — when the chart is upgraded. Moving from B to A afterwards is optional and cosmetic.

This single change causes:
1. Pods to carry `app.kubernetes.io/name: <app-name>` (instead of `<namespace>-<HelmReleaseName>`)
2. The primary Service's selector to match `app.kubernetes.io/name: <app-name>` (so Service ↔ Pod binding works)
3. Any generated `ServiceMonitor`/`PodMonitor`/PDB selectors to use the app name
4. The chart's standard `app.kubernetes.io/instance` label remains the release name (taxonomy: `metadata-only`, not used for selection)

### Required File Changes (Blast Radius)

#### 1. HelmRelease values (5 files) — add the identity override

On the pinned 3.7.3 add `global.nameOverride: "<app-name>"`; on ≥5.3.0 use `controllers.<name>.extraSelectorLabels.app.kubernetes.io/name: "<app-name>"` instead.

- `apps/observability/ntfy/base/helm-release.yaml` → `"ntfy"` — **DONE** in `feat/ntfy` T1b (3.7.3 path)
- `apps/forgejo-runner/base/helm-release.yaml` → `"forgejo-runner"`
- `apps/atuin/base/helm-release.yaml` → `"atuin"`
- `infrastructure/controllers/extended/networking/blocky/base/helm-release.yaml` → `"blocky"`
- `infrastructure/controllers/extended/networking/blocky-ui/base/helm-release.yaml` → `"blocky-ui"`

#### 2. Workload CNP `endpointSelector` (5 files) — use app name

- `apps/forgejo-runner/base/networking/cnp.yaml` — change from `forgejo-runner-forgejo-runner-hr` to `forgejo-runner`
- `apps/observability/ntfy/base/networking/cnp.yaml` — already `ntfy` (no change; **confirmed** in `feat/ntfy` T1b)
- `apps/atuin/base/networking/cnp.yaml` — already uses `atuin` (no change)
- `infrastructure/controllers/extended/networking/blocky/base/networking/cnp.yaml` — change from empty `{}` to `app.kubernetes.io/name: "blocky"`
- `infrastructure/controllers/extended/networking/blocky-ui/base/networking/cnp.yaml` — change from empty `{}` to `app.kubernetes.io/name: "blocky-ui"`

#### 3. Observability selectors (fix incorrect references)
- `infrastructure/controllers/extended/networking/blocky-ui/base/observability/service-scrape.yaml` — change selector from `blocky` to `blocky-ui`
- `infrastructure/controllers/extended/networking/blocky-ui/base/observability/probe.yaml` — change target selector from `blocky` to `blocky-ui`, and metadata `app.kubernetes.io/name` from `blocky` to `blocky-ui`

#### 4. Peer selectors that will start working (no changes needed)
- `apps/observability/ntfy/base/observability/scrape-service.yaml` — already selects `ntfy` ✓
- `apps/observability/ntfy/base/observability/probe.yaml` — already selects `ntfy` ✓
- `apps/atuin/base/observability/service-scrape.yaml` — already selects `atuin` ✓
- `apps/atuin/base/observability/probe.yaml` — already selects `atuin` ✓
- `infrastructure/controllers/extended/networking/blocky/base/observability/service-scrape.yaml` — already selects `blocky` ✓
- `infrastructure/controllers/extended/networking/blocky/base/observability/probe.yaml` — already selects `blocky` ✓
- `infrastructure/controllers/core/system/flux-operator/base/networking/cnp.yaml` — references `ntfy`; will start working ✓
- `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml` — uses `k8s:app.kubernetes.io/name: blocky-blocky` (short-form peer selector for DNS egress). **This must be updated** to use the app name `blocky` (or the short-form namespace pin, per ADR-061). Since it's a singleton platform peer (CoreDNS → blocky), ADR-061 rule: "Unique peer → name it; labels buy nothing". Update to short-form `k8s:io.kubernetes.pod.namespace: blocky` (namespace pin) or long-form if category-gated. Decision: use short-form namespace pin per ADR-061 table row 1.

### Taxonomy / Contract / ADR Updates

1. **No new label keys introduced**. `app.kubernetes.io/name` remains the `enforced-policy` primary workload identifier (taxonomy §3, row for `app.kubernetes.io/name`).
2. **ADR-061 worked example correction**: The example citing `app: grafana` + `network-zone: observability` must be corrected. The `network-zone: observability` selector is DEAD/CLOSED per `labels-taxonomy.md` §5 + §8 (2026-10-06). Replace with a valid category label or remove. This is a separate documentation fix tracked in this ADR's consequences.
3. **No Kustomization `labels` transformer conflict** (ADR-045). The `extraSelectorLabels` is a chart values knob, not a HelmRelease `commonLabels`. Kustomization transformers continue to apply only to the HelmRelease CR and local manifests, not to chart-rendered resources.

### Migration and Rollback Path

**Migration (no data loss; the workload object IS recreated):**

The workload's `spec.selector` includes `app.kubernetes.io/name`, and a Deployment/StatefulSet selector is **immutable**. The label change therefore cannot roll out as an in-place update: the Helm upgrade fails with `spec.selector: Invalid value: ...: field is immutable` (proven live with `kubectl patch deploy ... --dry-run=server` on `ntfy`). Each migrated workload needs its controller object recreated — a short availability window per workload, and for a peer such as `blocky` (cluster DNS) that window is a service-affecting event that needs its own sequencing.

1. **Prepare**: For each workload, add the identity override to HelmRelease values (step 1 above). Do not apply yet.
2. **Update CNPs**: Change each workload's CNP `endpointSelector` to the app name (step 2 above). Do not apply yet.
3. **Fix blocky-ui observability**: Correct scrape/probe selectors (step 3 above).
4. **Apply together per workload**, and recreate its controller object in the same window (delete the Deployment/StatefulSet, then reconcile) so the new selector is created rather than patched:
   - New pods come up with `app.kubernetes.io/name: <app-name>`
   - Service selector matches them again
   - CNP `endpointSelector` matches the new pods
   - Peer selectors (scrapes, probes, other CNPs) start matching
5. **Verify**: For each workload, confirm:
   - `cilium-dbg endpoint get <id>` shows realized ingress/egress rules
   - `VMServiceScrape` status shows `Ready: True` and targets populated
   - `VMProbe` status shows `Ready: True`
   - No Policy-denied drops in Hubble for expected flows
6. **PVCs**: Unaffected. PVCs are kustomize-managed and hand-provisioned (`storage/pvc.yaml`), not rendered by the chart. They survive the Helm release update and the controller recreation.

**Rollback (if issues detected):**

1. Revert HelmRelease values (remove the override).
2. Revert CNP `endpointSelector` to release-name values.
3. Revert blocky-ui observability selectors.
4. Recreate the controller object again as in step 4 — the selector revert is equally immutable.
5. Zero data loss — PVCs unchanged, because they are not owned by the controller.

**Note on release rename vs label override**: This decision explicitly avoids `spec.releaseName` changes. The Helm release name stays `<namespace>-<HelmReleaseName>` (e.g., `ntfy-ntfy`). Only the **label** is overridden. This eliminates the collision/uninstall risk of Option A.

## Consequences

### Positive

- **Silent failure eliminated**: Every selector using `app.kubernetes.io/name: <app>` now matches the workload pods and Services.
- **Decoupled identity**: Selectors depend on semantic app name, not on `<namespace>-<HelmReleaseName>`. Renaming a HelmRelease or moving an app between namespaces no longer breaks selectors.
- **Taxonomy compliant**: Uses the `enforced-policy` primary workload identifier (`app.kubernetes.io/name`). No metadata-only keys pressed into selector duty.
- **Minimal blast radius**: 5 HelmRelease value edits + 5 CNP edits + 2 blocky-ui observability fixes. No changes to peer selectors (they already use app name).
- **Single reconciliation**: All changes per workload apply in one Flux cycle; no multi-step orchestration needed.
- **Rollback is safe**: PVCs untouched; label revert is a standard pod rollout.

### Negative / Trade-offs

- **`extraSelectorLabels` overrides standard selector labels**: The chart's auto-generated `app.kubernetes.io/name` (release-name) is replaced. This is intentional and documented. The release-name label is still available via `app.kubernetes.io/instance` (metadata-only).
- **ADR-061 example correction required**: The worked example in ADR-061 uses the dead `network-zone: observability` selector. Must be corrected in a follow-up ADR-061 supersession or amendment.
- **`ccnp-coredns.yaml` short-form update**: The CoreDNS egress policy uses a pod-label short-form (`k8s:app.kubernetes.io/name: blocky-blocky`) which is not the canonical short form (ADR-061 requires `k8s:io.kubernetes.pod.namespace`). Must be updated to namespace pin or long-form category.

### Chart version and upgrade separation (measured 2026-10-18)

This decision is expressible on the pinned chart today (branch B). It does not require the chart upgrade, and the chart upgrade must not be smuggled into it: 3.7.3 → 5.3.0 is a two-major-version migration with its own blast radius, measured against the five workloads that reference `chartRef: app-template` (corrected 2026-10-20: an earlier draft of this section counted six and blamed `keda`; `keda` uses its own `keda-oci-chart`, not app-template — see the migration record's verification).

- **The OCI source itself moves.** The pinned URL `ghcr.io/bjw-s/helm/app-template` publishes no 4.x/5.x tag (verified against the GHCR tags API); 4.x/5.x live at `ghcr.io/bjw-s-labs/helm/app-template`. The `OCIRepository` needs URL + tag + digest.
- **All five workloads render clean** against 5.3.0 (render-verified per workload, 2026-10-20, during the migration: atuin, forgejo-runner, ntfy, blocky, blocky-ui). The earlier "five of six / keda fails schema" claim mis-included `keda`, which does not reference app-template.
- **The selector key renames**: `app.kubernetes.io/component` → `app.kubernetes.io/controller`, in pod labels and Service selectors.
- **A per-workload ServiceAccount is now generated**, and `serviceAccountName` moves from `default` to `<app>`.
- **Every workload Deployment selector changes for that reason alone**, so the upgrade recreates all five controller objects regardless of this ADR — one more reason to schedule the identity migration and the upgrade deliberately rather than incidentally (atuin and blocky-ui are currently not deployed, so three live recreations total: ntfy, forgejo-runner, blocky; blocky last for the cluster-DNS cut window).
- 5.3.0 also begins rendering `CiliumNetworkPolicy` objects from values, which overlaps with the Cilium policy track and needs its own decision.

The upgrade is therefore tracked as its own feature (own task document and worktree), not as a step of any workload's identity migration.

## Related ADRs

- **Related:** [ADR-040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md) (Superseded by ADR-081 — format authority)
- **Related:** [ADR-045](045-SSOT-kustomization-labels.md) (SSOT for Kustomize labels)
- **Related:** [ADR-053](053-adr-lifecycle-standard.md) (Lifecycle governance)
- **Related:** [ADR-055](055-adr-governance-standard.md) (Governance lock)
- **Related:** [ADR-061](061-cilium-peer-selector-standard.md) (Peer-selector standard; example correction needed)
- **Related:** [ADR-063](063-scrape-label-selector-standard.md) (Scrape label standard)
- **Related:** [ADR-081](081-cilium-selector-implementation-standard.md) (Supersedes ADR-040; selector implementation mechanics)

## References

- bjw-s app-template / common library `extraSelectorLabels` documentation: https://bjw-s-labs.github.io/helm-charts/docs/app-template/reference/controllers/
- `docs/guides/labels-taxonomy.md` v4.4 (closed-world label table)
- `docs/guides/namespace-label-contract.md` (namespace capability labels)
- Live evidence: `cilium-dbg endpoint list` on `athanor-node-01` (2026-10-18)