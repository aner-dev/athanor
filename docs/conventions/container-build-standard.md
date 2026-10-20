# Container Build Standard (buildah via podman build)

**Status:** doctrine. **Decided:** 2026-10-12 (ADR-075, Proposed).
**Audience:** any agent adding a `src/<app>/` image, touching a `Containerfile`,
or wiring a build job. Read this whole file first.
**Engine:** 100% buildah, driven as `podman build`. No buildkitd, no buildx,
no engine-per-job. Rationale lives in ADR-075; this document is enforcement.

## WHY (one paragraph)

The repo's only pre-standard image (`./Dockerfile`, forgejo-runner) pins
`FROM fedora:latest` floating — unreproducible, untriagable. Meanwhile the
runners already ship everything builds need (podman + fuse-overlayfs +
slirp4netns + subuid/subgid for UID 1000, socket-mounted). Standardizing on
what is already there gives day-one builds with zero new infrastructure on a
shared single node, where a privileged `buildkitd` would tax every workload.

## Normative rules

- **MUST:** filename `Containerfile`, classic instruction subset. NEVER
  BuildKit-only `#syntax=` directives — our engine does not implement them.
- **MUST:** `FROM` fully-qualified + digest-pinned, `debian-slim` default
  (reuses the engine doctrine in `ci-runner-images.md`). NEVER floating tags,
  NEVER shortnames (no `registries.conf` dependency, no registry confusion).
- **MUST:** `USER` non-root (numeric `UID:GID` preferred). NEVER run reviewed
  workloads as root. Carve-out (2026-10-20, maintainer-accepted): CI
  **executor images** are the exception — they run as root on purpose,
  because jobs write into the baked tree (`mise install --locked` /
  `/opt/mise`, rationale in `apps/forgejo-runner/Containerfile`). The
  carve-out covers engine images under `apps/` only; anything attributed
  under `src/<app>/` stays non-root.
- **MUST:** build secrets only via `--secret` / `--mount=type=secret`.
  NEVER `COPY` or `ENV` a secret — layers are forever, even after deletion.
- **MUST:** `podman build --format oci`, tag short-SHA + `latest` (verbatim
  [oci-artifact-standard](oci-artifact-standard.md): `--reproducible`,
  `org.opencontainers.image.*` labels with source + revision).
- **MUST:** deployments pin image **digests**, never tags (precedent:
  app-template `repository-oci.yaml`, runner README digest table).
- **MUST:** `runs-on: debian-slim` for build jobs + the mise contract from
  [ci-workflow-standard](ci-workflow-standard.md) (sentinel, trust, scoped
  `--locked` list, `mise exec --`). No podman-install steps: the runner image
  already carries the CLI; jobs talk to the host socket.
- **NEVER:** `docker build`/`buildx` (no Docker anywhere here), a `buildkitd`
  workload, privileged CI workers, or pushing to any registry/owner outside
  `registry.athanor.local/athanor/*`. Sanctioned interim exception
  (2026-10-20): `forgejo.athanor.local:9443/athanor/*` — the SAME backing
  store behind the canonical hostname, digest is the identity, so the
  artifact lands in the same place while the gateway L7 block persists
  (see `ci-runner-images.md` §Rebuilding). By nature interim, not a second
  home; no push to any other host.
- **NEVER:** secrets in `Containerfile`, `.containerignore`-missing contexts
  (every `src/<app>/` ships one), or contexts that leak `../` outside the app
  dir. SCOPE the build context to the app directory, always.

## Canonical layout (`src/`, owned with the other worktree)

```
src/<app>/
  Containerfile        # this standard
  .containerignore     # mandatory — keep secrets and junk out of context
  <source...>          # the app itself (language stack's own layout)
```

`src/` = how it is **built**. `apps/` = desired state Flux reconciles.
Builds produce digests; GitOps consumes digests. Never mix the two.
Layout exception (same 2026-10-20 carve-out): a first-party CI engine image
is baked and digest-pinned BY its own consumer, so its `Containerfile` lives
beside the workload — `apps/forgejo-runner/Containerfile` — not under
`src/`. First-party app code still follows ADR-074 (`src/` only); engine
recipes are infrastructure, not app code.

## Canonical pipeline (CI shapes, exact jobs land with `src/`)

- **PR (check, SIGNAL-first):** `podman build` the touched app
  (path-filtered) — proves it compiles into a minimal image; optionally run
  the image's smoke (`--rm`, no network beyond what CNP allows). Promote to
  gate with its own change, mirroring the L1 pilot history.
- **main (publish):** rebuild + push short-SHA + `latest` to
  `registry.athanor.local/athanor/<app>`, record the digest for the consumer
  pin (verbatim the `publish-crds.yaml` pattern: render-equivalent check
  first — here `podman build` IS the check — then push).
- **Capacity note:** builds are the heaviest jobs on a shared node with
  runner capacity 2. Path-filter aggressively; if builds contend with
  workloads, the remedy is scheduling (concurrency limits, off-hours), not a
  second engine.

## Operation

- **Layer cache:** host-shared podman storage persists layers across runs
  for free. It is also unbounded: registry retention + build-storage GC get
  defined with the first pushed image, not after the first disk scare —
  retention policy: keep short-SHA tags 90d, `latest` rolling, prune
  untagged; revisit with disk evidence.
- **Rebuild cadence:** base-digest bumps (Renovate, when deployed) open a PR;
  green build-check merges; main push republishes. The loop closes itself.
- **Registry auth:** `--creds` pattern from `oci-artifact-standard.md`
  (podman `--authfile` nuance applies to logins, not to `podman build`).
- **Provenance:** SBOM (`syft`) + signing (`cosign`) run as separate steps
  on finished images — explicitly NOT a reason to revisit the engine
  (recorded in ADR-075).

## Explicitly out of scope

- `src/` scaffolding and first app (other worktree owns it).
- OCI consumption/gitless enablement (separate track).
- The gateway https unblock (other worktree) — pushes pend it like the rest.
- Multi-arch, attestations-as-gate, registry GC automation (all parked with
  the retention note above as the only day-one artifact).

## References

- Decision: ADR-075 (this doc enforces it)
- Registry/tags/auth: [oci-artifact-standard](oci-artifact-standard.md)
- Engines doctrine: [ci-runner-images](../guides/ci-runner-images.md)
- Job contract: [ci-workflow-standard](ci-workflow-standard.md)
- Socket precedent: ADR-069 + `apps/forgejo-runner/base/helm-release.yaml`
- Digest-pin precedent: app-template `repository-oci.yaml`
