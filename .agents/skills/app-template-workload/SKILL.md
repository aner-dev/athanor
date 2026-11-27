---
name: app-template-workload
description: "Trigger: new plain workload, app-template, non-helm app, controllers, defaultPodOptions, deploy app without chart. Author bjw-s app-template HelmRelease values for chartless apps."
license: Apache-2.0
metadata:
  author: "aner"
  version: "1.2"
---

# App-Template Workload

## Activation Contract

HARD DEFAULT (ADR-113): apply when the app ships NO native Helm chart — bjw-s `app-template` (shared OCI, single digest pin) is the vehicle. Chart sources: `ghcr.io/bjw-s-labs/helm/app-template` >=5.3.0 (`extraSelectorLabels`, ADR-085 mechanism A); 3.7.3 branch (`global.nameOverride`) is legacy. Output is the `values:` block of the HelmRelease; envelope (chartRef, version, CRD policy) belongs to `helmrelease-baseline` + ADR-066.

## Hard Rules

- **Subset only.** Set `controllers`, `defaultPodOptions`, `persistence` always; `global`, `service`, `configMaps` as needed. Every other top-level key is covered below — do not invent uses.
- **Verify against the schema**, never the 507KB file by memory: the chart's `values.schema.json` is the authority (`helm pull oci://ghcr.io/bjw-s/helm/app-template --version <pin>` when unsure).
- **Storage/security from SSOT:** `storageClassName` from `storage-classes.yaml` (never bare names); `runAsUser` + `readOnlyRootFilesystem` per repo convention; scrape labels via the observability contract.
- **Probes mandatory** (liveness + readiness, real endpoints — `custom: true` passes the raw `spec:` through, never bare `enabled: true` theater). Headless daemons with no listener (e.g. CI runners) are exempt ONLY with a documented `PROBE EXEMPTION` comment — never a fake httpGet.
- **Check the image runs as non-root before adopting it.** Namespaces here enforce `pod-security.kubernetes.io/enforce: restricted`, and an image whose entrypoint writes to its own root-owned tree (a static SPA rewriting its bundle at start, for instance) needs root: the pod then fails with `container has runAsNonRoot and image will run as root` in a restart loop that no value can fix. Inspect the entrypoint against a resolved digest before writing the envelope; when the image requires root, the decision is "do not adopt under `restricted`", not "relax the namespace".

## Decision Gates

| Need | Key | Verdict |
|---|---|---|
| Workload container(s) | `controllers.<name>` | Always. One controller per component; image tag pinned exact. |
| Pod-level security/defaults | `defaultPodOptions` | Always. securityContext + dnsPolicy/hostNetwork only if the app needs them. |
| Data that survives restarts | `persistence` | Always when stateful (config + data split, sized deliberately, class from SSOT). Omit ONLY for provably stateless apps. |
| Name dedup | `global.fullnameOverride` | As needed (avoids `ntfy-ntfy` doubling). |
| Stable in-cluster endpoint | `service` | As needed (ClusterIP; port + appProtocol where scraped). |
| Static files (configs) | `configMaps` | Rare (1/5 users). Prefer ESO `ExternalSecret` for anything sensitive. |
| Ingress / OpenShift route | `ingress`, `route` | NEVER (Gateway API owns exposure; see gateway standard). |
| Pod network rules | `networkpolicies` | NEVER (Cilium CNP skill owns policy). |
| Prometheus scraping | `serviceMonitor` | NEVER (VM-native scraping; repo convention is all-disabled). |
| Raw manifests passthrough | `rawResources` | NEVER (real manifests live in `base/`, not smuggled through values). |
| SA/secrets in values | `serviceAccount`, `secrets`, `enforceServiceAccountCreation` | NEVER (RBAC + ESO skills own identity and secrets). |

## Execution Steps

1. Load `assets/app-template-baseline.json` (the subset skeleton with tabstops).
2. Fill controllers (image pinned), persistence (class + size from SSOT), probes (real endpoints), podLabels for scrape targeting.
3. Cross-check every key against the pinned chart's `values.schema.json`; drop anything the schema rejects.
4. Hand namespace labels to `namespace-contract`, policy to `design-cilium-policy`, CRD policy per ADR-066.

## Output Contract

Return the `values:` block plus a values review rendered via the `values-review` skill (load it for this step), plus the verification notes (schema-checked keys, SSOT classes used, deliberately omitted keys). State the app-template chart version pinned.

## Upgrade Protocol (mandatory on every pinned-version bump)

The subset is version-bound. Bumping the pin without re-analysis silently rots the standard.

1. **Diff the schema:** old vs new `values.schema.json` — list added/removed/changed keys affecting the homelab subset.
2. **Re-validate consumers:** every `app-template` HelmRelease builds green against the new version (kustomize + kubeconform on touched overlays).
3. **Update this skill + snippet** in the SAME change if any subset shape moved (no separate "later" — standard and code advance together).
4. **Single source, single version:** all users on the shared OCI repo at the new tag when the lane closes (no stragglers like the 3.2.1/HelmRepo split).

## References

- `assets/app-template-baseline.json` — subset skeleton with homelab defaults.
- Chart `values.schema.json` at the pinned version — full 14-key authority.
- ADR-066 (CRD lifecycle), label taxonomy v4 (scrape labels), storage-classes + priority-classes SSOT files.

## Changelog

- v1.1 — probe-exemption path (runner) + `custom: true` raw-spec semantics (blocky) + canonical OCI schema-pull URL. Upgrade Protocol exercised in-lane: 3.2.1→3.7.3, commits 379b2d2 + 3b4e466.
