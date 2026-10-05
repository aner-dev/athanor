# ADR-065: Retire Vendored Upstream Values (Runtime Lookup Instead)

## Status

**Proposed**

- **Date:** 2026-10-05
- **Deciders:** Aner
- **Technical Domain:** Conventions (IaC)

## Context

Several workloads carry `reference/` directories with vendored upstream files (`apps/forgejo/base/reference/values.yaml`, `app.example.ini`, `future-improvements.md`; `infrastructure/crds/headscale/reference/headscale-api-reference.yaml`), while `apps/atuin/reference/upstream-values.yaml` and `apps/coder/base/reference/upstream-values.yaml` exist as 0-byte placeholders that were never filled. No `kustomization.yaml` includes these directories and no `HelmRelease` consumes them via `valuesFile` — they are human reading material referenced from two comments only. The original motive (air-gapped independence) never held: Flux pulls OCI charts over the network at every reconcile regardless, so a vendored values snapshot buys zero independence while decaying against pinned chart versions (Forgejo snapshot: 2026-09-07, chart already moved on).

## Decision

1. **Retire values-vendoring as a pattern.** No new `reference/` directories with upstream values snapshots. Chart version pins (already the repo norm) remain the reproducibility mechanism.
2. **Runtime lookup instead.** When an author or agent needs upstream defaults, run `helm show values oci://<chart> --version <pinned>` live. The workload-onboarding skill carries this as one line — always fresh, zero maintenance.
3. **Delete the dead weight:** the two 0-byte placeholders plus the decayed Forgejo snapshots (`values.yaml`, `app.example.ini`) and the headscale API snapshot, replacing them with upstream links where context is genuinely needed (kept OUT of manifests, in comments or guides only).
4. **`reference/` survives solely as a name for genuinely-authored companion docs** (e.g. Forgejo `future-improvements.md`, runner config examples) — never for upstream copies.

## Consequences

### Positive

- **No more rot:** nothing to re-vendor on chart bumps; pins + live lookup are always consistent.
- **Smaller repo:** ~300KB of snapshots plus placeholder confusion gone.
- **Honest air-gap story:** if offline deploys ever matter, the answer is a full OCI mirror (see `mirrors/`), not values snapshots.

### Negative / Trade-offs

- **Needs network at authoring time:** `helm show values` requires registry access when writing manifests — same requirement Flux already has at deploy, so nothing new.
- **Upstream links can rot:** mitigated by pinning the version in the link or command, not by vendoring content.

## Related ADRs

- **Related:** [ADR-005](005-version-pining-with-mise.md) (pins as reproducibility), [ADR-009](009-prefer-oci-registries.md) (OCI-first), [ADR-014](014-separation-of-infrastructure-provisioning-and-kubernetes-workloads.md) (provisioning vs workloads split)
