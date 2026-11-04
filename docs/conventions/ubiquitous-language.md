# Ubiquitous Language — Homelab Glossary (SSOT)

This document is the **single source of truth for project-specific terminology** — a local, versioned reference that fixes canonical terms for agents and the dev team (S1).

Terms live here only. The `homelab-vocabulary` skill and `AGENTS.md` reference this file; they never duplicate definitions.

## Entry schema (Pocock)

Each entry uses: **Term / Status / Definition / Avoid / Relations / Flagged ambiguity**.

- **Status:** `confirmed` (canonical), `proposed` (candidate awaiting confirmation), `rejected` (forbidden, kept on record with reason + date).

## Terms

### image-pipeline — confirmed

- **Definition:** build (buildah/podman) → tagging → push to Forgejo Container Registry; produces OCI artifacts.
- **Avoid:** "container-pipeline", "image-build", "pipeline" (unqualified).
- **Relations:** `image-pipeline` → `oci-artifacts` → `forgejo-registry`; distinct from `ci-pipeline` (tests/validation) and `flux-reconciliation` (GitOps deploy).
- **Flagged ambiguity:** pipeline alone is ambiguous; always qualify.

### oci-artifacts — confirmed

- **Definition:** OCI artifacts produced by the image-pipeline, tagged short-SHA + `latest` with digests pinned as the consumed identity.
- **Avoid:** unqualified "images" when the digest identity is meant.
- **Relations:** produced by `image-pipeline`; stored in `forgejo-registry`; consumed via digest by `flux-reconciliation`.
- **Flagged ambiguity:** none.

### forgejo-registry — confirmed

- **Definition:** The canonical Forgejo Container Registry at `registry.athanor.local`, the sole push/pull home for homelab OCI artifacts.
- **Avoid:** `forgejo.athanor.local` as a registry hostname.
- **Relations:** stores `oci-artifacts` built by `image-pipeline`.
- **Flagged ambiguity:** none.

### ci-pipeline — proposed

- **Definition:** Tests and validation (L1–L4) that verify changes without building or publishing OCI artifacts.
- **Avoid:** "image-pipeline", "build pipeline" for validation-only runs.
- **Relations:** distinct from `image-pipeline`; runs before publish.
- **Flagged ambiguity:** "pipeline" alone always qualified — use `ci-pipeline` for validation, `image-pipeline` for build/push.

### flux-reconciliation — proposed

- **Definition:** GitOps deploy path in which Flux consumes pinned OCI digests and reconciles cluster state.
- **Avoid:** "deploy pipeline", "CD pipeline" as synonyms.
- **Relations:** consumes digests from `oci-artifacts`; distinct from `image-pipeline` and `ci-pipeline`.
- **Flagged ambiguity:** none.

### postmortem — proposed (2026-11-04)

- **Definition:** registro estructurado y blameless de un incidente: timeline, causa raíz, lecciones y acciones verificables. Lleva dos campos obligatorios, ganados en el incidente del gateway de 2026-11-04: **gap de observabilidad** (qué no vio la telemetría, y por qué) y **desconocidos declarados** (lo que sigue sin explicación, con la hipótesis más fuerte y el dato que faltaría para probarla).
- **Avoid:** "post-mortem" (con guión), "review", "autopsy".
- **Relations:** child of `incident-closeout`; neighbour `TIL`; non-relation `blameless-retro-sin-artefacto` (a retro without artefact is not a postmortem). Un postmortem sin gap de observabilidad es una narración, no un postmortem: cuenta el pasado sin prevenir el siguiente.
- **Flagged ambiguity:** bare "review" never means postmortem — always qualify; "autopsy" implies blame and is forbidden. "Root cause" nunca se usa para tapar un desconocido: si el disparador no está probado, se declara como desconocido en vez de inferirse.

## Rejected terms

| Term | Reason | Date |
|------|--------|------|
| container-pipeline | Synonym of `image-pipeline`; forbidden per S3. | 2026-10-31 |
| image-build | Synonym of `image-pipeline`; forbidden per S3. | 2026-10-31 |
