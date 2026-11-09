---
name: helmrelease-baseline
description: "Trigger: new HelmRelease, add chart, helm chart workload, flux helm release, chart version bump. Author the Flux HelmRelease envelope with repo-pinned sources and explicit CRD policy."
license: Apache-2.0
metadata:
  author: "aner"
  version: "1.0"
---

# HelmRelease Baseline

## Activation Contract

Apply when creating or upgrading any Flux HelmRelease. Vehicle routing is HARD (ADR-113): NO native chart → app-template path (`values:` delegated to `app-template-workload`); vendor chart → native path. Output is the release envelope (source, chart, interval, install/upgrade policy); chart-specific `values:` come from the chart path below, never invented here.

## Hard Rules

- **Sources are pinned siblings.** OCI path: `chartRef` + `OCIRepository` with `ref.tag` pinned in sibling `repository-oci.yaml`; classic path: `chart.spec.version` exact quoted semver on a `HelmRepository`. No floating tags, no version in a `chartRef` release.
- **Interval is bimodal.** `15m` for fast-moving apps, `1h` for slow infrastructure. Nothing else without reason.
- **CRD policy explicit always (ADR-066).** `install.crds` + `upgrade.crds` on every release that ships CRDs; omit only when verified-absent.
- **NEVER keys:** `createNamespace: true` (namespaces owned by Flux/Kustomize); `skipCRDs` (deprecated upstream); `values.installCRDs` as lifecycle strategy (chart-scoped value, orthogonal to Flux `crds` policy).
- **Defaults satisfy kube-linter by construction:** runAsNonRoot (run-as-non-root) + readOnlyRootFilesystem (no-read-only-root-fs) + drop ALL (no-privilege-escalation / drop-all) live in values or pod defaults; liveness + readiness probes (liveness/readiness checks) use real endpoints.

## Decision Gates

| Situation | Action |
|---|---|
| App with NO native chart (plain deployment) | app-template path: delegate `values:` to `app-template-workload`; this skill owns only the envelope |
| Native chart (vendor ships a chart) | Native path: envelope here + `values:` verified via `helm show values` at the pinned version (ADR-065) |
| Class 1: chart-owned CRDs (Cilium, cert-manager, operators) | `CreateReplace` + `CreateReplace` |
| Class 2: layer-01-owned CRDs (`infrastructure/crds/`) | `Skip` + `Skip` with comment pointing at the owning path; bare `Skip` is a defect |
| Class 3: chart ships no CRDs (verified-absent) | Omit both keys; never omit from uncertainty |

## Execution Steps

1. Pick the source path (OCI `chartRef` vs classic `chart.spec`) and load the matching snippet from `assets/helmrelease-envelope.json`.
2. Fill tabstops: release name/namespace, chart, source name, interval; pin the version in the sibling source file, not the release (OCI path).
3. Classify CRDs 1/2/3 per the table; set or omit the `crds` keys accordingly.
4. For native charts, write `values:` only from `helm show values` at the pinned version — see `assets/values-fragment-notes.md` for the envelope-safe subset.
5. Validate: `flux build` / kustomize renders, kube-linter clean, no NEVER key present.

## Output Contract

Return the HelmRelease manifest (or diff) plus a values review rendered via the `values-review` skill (load it for this step) — one row per key, closed verdict vocabulary owned there. Also report: source path used, pinned version + where pinned, CRD class with evidence, interval chosen, NEVER-key check result.

## Fetch on Demand (lazy chain, never preload)

This skill stays thin by indexing, not embedding. When the user names a workload (or you need engine truth), fetch THEN reason:

1. **Chart truth:** `helm show values <oci-url> --version <pin>` (full output, once) + the chart's `values.schema.json` when the values file exceeds ~150 lines. The headscale-operator pass (124 lines, single read) is the reference behavior.
2. **Engine docs:** the chart/engine upstream docs URL for unknown options (e.g. KEDA docs for scalers, app-template schema for subset rules). Read the minimal section covering the unknown key — never the whole docs.
3. **Indexed skills (load only when their plane is touched):** `app-template-workload` (chartless values), `namespace-contract` (namespace labels), `design-cilium-policy` (CNP), label taxonomy v4 (scrape labels), ADR-066 (CRD class).

Rule: you choose the skill in the prompt, the agent fetches its indexed sources on demand. A skill that preloads everything is a monolith with a new name.

## Values Questions

When asked "what does <key> do?" or "why enable <key>?":
1. `helm show values <chart>` for defaults.
2. `helm show readme <chart>` for prose.
3. The chart's upstream repo for canonical definitions.
4. Cite the source in the answer. No source = say so.

## References

- `assets/helmrelease-envelope.json` — OCI + classic envelopes with CRD tabstops.
- `assets/values-fragment-notes.md` — envelope-safe vs chart-verified values split.
- `app-template-workload` skill — `values:` authority for the app-template path.
- `values-review` skill — per-key verdict table, indexed by this skill and `app-template-workload`.
- `docs/adr/066-crd-single-owner-lifecycle.md` — CRD class authority.
