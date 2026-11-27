# Validation (pre-reconcile, L1–L4)

No changes proposed. This file restates the gates as-is; the normative
specification lives in
[testing-and-validation.md](../guides/testing-and-validation.md).

| Layer | Question | Tool | Status |
|---|---|---|---|
| L1 syntax | Is the YAML well-formed? | `yamllint` via `scripts/validate-yaml.sh` (Phase 1) | Signal |
| L1 extended | Do Flux/Kustomize fields resolve against schemas? | `yayamlls` via `scripts/validate-yaml.sh` (Phase 2) | Signal |
| L2 render | Does every Kustomization build? | `kustomize build` via `scripts/validate-kustomize.sh` | Gate |
| L3 schema | Are rendered objects schema-valid? | `kubeconform` via `scripts/validate-kubeconform.sh` (gate); `flux-schema` via `scripts/validate-fluxschema.sh` (signal) | Gate + signal |
| Policy | Are valid objects sane (non-root, read-only FS, no `latest`)? | `kube-linter`, report-only pilot | Signal |
| L6 server-side | What WOULD change if Flux reconciled now? | `flux diff` / server dry-run (needs kubeconfig; never blind in CI) | Planned |

Notes:

- L2 has three outcomes: PASS (builds), FAIL (real render error or a
  `kustomization.yaml` shadowed by a Flux Kustomization custom resource),
  SKIP (empty placeholder — parking, reported and counted, never silently passed).
- Both `validate-kustomize.sh` and `validate-kubeconform.sh` carry their own
  gate step: each has a fixture harness in `tests/scripts/` that runs before
  the validator it guards.
- L3 validates post-SOPS, as Flux applies it: the `sops:` envelope is
  stripped from the rendered bundle before schema validation. Known limit:
  the strip is document-scoped, not layer-aware — a SOPS file misplaced into
  a non-decrypting layer passes here and fails only at reconcile.
- Policy lints source manifests and vendored charts, NOT the rendered bundle:
  `HelmRelease` objects are opaque until Flux renders them server-side.
