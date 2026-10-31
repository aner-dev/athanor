# Image CLI Standard (oras vs crane vs skopeo + podman)

**Status:** doctrine. **Decided:** 2026-10-31 (ODD feat/image-pipeline-cli-standard, 3 scouts).
**Audience:** any agent touching image/artifact CLIs in workflows, scripts, or docs.
Read this whole file first.

## WHY (the failure this replaces)

Agents picked registry CLIs by intuition: digest/copy resolved with `crane`
because it felt right, `oras manifest fetch` used for assembly because a lane
proved it, `skopeo` suggested in prose but never evaluated. No doc could
answer "oras vs crane, when and why" — this one does, from measured evidence
(census + upstream matrix + fit analysis, ODD T1–T3).

## Normative rules

- **MUST:** generic OCI artifact ops → `oras` (1.3.4). Blobs, manifests,
  referrers (`discover`), non-image artifacts (`attach`/`push`/`pull`).
  Precedent: `oras manifest/blob fetch` copies layers WITHOUT unpacking —
  the pivot that escapes the vfs lchown wall (runs 439/442).
- **MUST:** remote IMAGE ops → `crane` (go-containerregistry 0.22.1).
  `digest` (bare `sha256:…` on stdout), `ls`, digest-preserving server-side
  `copy`/retag, `manifest`. Precedent: G5 digest-sign + `:latest` restore
  (2026-10-31). Auth note: crane reads the podman run-dir authfile first,
  then docker config (upstream PR #1181) — CI still sets `DOCKER_CONFIG`
  explicitly per the fresh-shell rule, never rely on ambient auth.
- **MUST:** local container-storage ops → `podman-static` (5.5.2, vfs).
  `import`/`tag`/`push --format oci`/`save`/`login`. It is the ONLY
  proven-green pack/publish primitive in this sandbox (runs 381–403).
- **Overlap rulings (no taste calls):** retag/copy → `crane copy`, NOT
  `oras cp` (crane's path is run-proven here; `oras cp` exists but adds
  nothing). Digest resolve → `crane digest`, NOT `oras resolve`
  (experimental upstream) and NEVER hand-parsed `--descriptor` JSON.
  Referrers listing → `oras discover` (crane has no referrers view).
- **Adjacent, owned elsewhere:** signing/attest/verify → `cosign` (2.4.1);
  vuln scan + SBOM generation → `trivy` (0.76.1, `spdx-json`).
  SBOM consumers MUST prefer trivy output over adding `syft` (prose-only,
  unpinned — needs its own lane to enter the toolchain).
- **NEVER:** `skopeo` in this repo. REJECTED 2026-10-31 (1st evaluation):
  no official static build (third-party rebuilds only), `policy.json`
  authorship cost, and zero needed ops — single registry, no re-encode, no
  daemon/storage transports, no whole-repo sync. Revisit triggers: a second
  registry, manifest-format conversion need, or bulk `sync` mirroring.
- **NEVER:** add a fourth image CLI (or a new transport) without amending
  this doc with measured evidence. Intuition picks are the incident this
  doc replaces.

## References

- Census (S1), matrix (S2), skopeo-fit (S3): `odd/tasks/feat-image-pipeline-cli-standard.md` + Engram `odd/feat-image-pipeline-cli-standard/tasks`.
- Upstream: oras.land commands, go-containerregistry `cmd/crane/doc`, skopeo `docs/*.1.md` + `install.md`.
- Registry auth doctrine: `oci-artifact-standard.md` §Auth. CI ownership of
  `:latest`: `src-image-pipeline.md` (2026-10-31 incident rule).
