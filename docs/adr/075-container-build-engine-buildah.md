# ADR-075: Buildah (via podman build) as the Sole Container Build Engine

## Status
Accepted

## Date
2026-10-12

## Deciders
aner (homelab owner/operator)

## Technical Domain
Registry / OCI, CI

## Context
A `src/` tree for homelab-owned software is landing (separate worktree) and
needs a build standard before the first image exists. The only `Dockerfile` in
the repo today — the forgejo-runner image (`./Dockerfile`) — pins
`FROM fedora:latest` floating, which is exactly the practice a standard must
prohibit.

The first idea was BuildKit: it is the most capable builder and the loudest
name, so it anchored the discussion. Investigation (2026-10-12) split the
question in two: BuildKit-the-technology (Dockerfile frontend, cache mounts,
OCI output, attestations) versus `buildkitd`-the-daemon (privileged hunger,
cache storage + GC, RBAC, monitoring). All three engines are Apache-2.0, so
licensing does not discriminate.

Load-bearing facts about this homelab:

- CI runners are rootless pods driving the host `podman` socket
  (`apps/forgejo-runner/base/helm-release.yaml`; runner image ships podman +
  fuse-overlayfs + slirp4netns + subuid/subgid for UID 1000). `podman build`
  — buildah under the hood, same storage — works in jobs TODAY with zero new
  manifests. See ADR-069 for the direct-service precedent.
- Single shared node: every build CPU competes with Longhorn, VictoriaMetrics
  and the workloads; runners carry 384Mi and capacity 2.
- One architecture, a handful of builds per day, no ARM plans.
- Registry doctrine already exists: ADR-009 (prefer OCI registries),
  `docs/conventions/oci-artifact-standard.md` (short-SHA + `latest` tags,
  digest pins for consumption).

## Decision
**100% buildah, driven as `podman build`. No engine-per-job policy, no
standing revisit triggers** — a changed world gets a new ADR, not a trigger
watchlist:

1. `Containerfile`, not `Dockerfile` — engine-agnostic signal. Classic
   instruction subset only: no BuildKit-only `#syntax=` directives, because
   our engine does not implement them (present-tense reason, not future
   migration-keeping).
2. Bases reuse the image doctrine: `debian-slim` default, fully-qualified,
   digest-pinned. Never floating tags.
3. `USER` non-root mandatory; build secrets only via `--secret` /
   `--mount=type=secret` — never `COPY`, never `ENV`.
4. `podman build --format oci`, tags short-SHA + `latest` (verbatim
   `oci-artifact-standard.md`); deployments pin digests.
5. No `buildkitd` workload, no buildx anywhere (there is no Docker CLI/daemon
   in this homelab for buildx to wrap).

## Alternatives Considered
- **buildx:** rejected outright. It is a Docker-CLI wrapper around BuildKit;
  with no Docker Engine/Desktop anywhere here it is pure weight.
- **`buildkitd` daemon + `buildctl`:** rejected for now, on cost/benefit, not
  on merit. Its wins are distributed cache (`--cache-to/--cache-from`),
  cache mounts, DAG parallelism, serious multi-arch, native attestations —
  every one of them prices in build volume and shared builders we do not
  have, while the daemon prices in privilege and operations on the one box
  that runs everything. An earlier draft parked it "with triggers"
  (registry-cache payoff, multi-arch, attestations); review dropped the
  triggers as YAGNI overhead — multi-arch has no plan, cache needs volume,
  and SBOM/signing ride as separate `syft`/`cosign` steps on finished images
  with no builder dependency. If the world changes, a new ADR re-opens this,
  with measurements attached.
- **Doing nothing:** rejected by exhibit A — `FROM fedora:latest` already in
  the tree.

## Consequences
### Positive
- Zero new infrastructure: the build engine is already installed, configured
  (subuid, fuse-overlayfs) and socket-wired. First `src/` image builds on day
  one.
- One engine, one code path, one thing to debug. No per-job engine policy to
  maintain, no portability subset to police per PR.
- Rootless-by-construction builds on a shared node; no privileged CI workers
  next to production workloads.
- Host-shared podman storage gives persistent layer caching across runs for
  free (bounded by the retention policy in the convention doc).

### Negative
- Package-manager re-downloads inside repeated builds have no cache-mount
  equivalent; mitigated partially by layer caching, felt only at build
  frequencies this homelab does not have.
- If build volume ever justifies `buildkitd`, the migration is a runner
  change, not a rewrite — but it still needs writing then (accepted cost,
  see Alternatives).

### Neutral
- Classic-syntax `Containerfile`s remain mechanically portable to BuildKit;
  that is an emergent property, not a maintained policy — nothing watches it.
- Signing/SBOM stay parked as separate steps, unchanged by this decision.

## Related ADRs
- ADR-009 (Prefer OCI Registries): the registry half of this decision;
  Related-only, stays live.
- ADR-069 (Runner Direct Service Bypass Gateway): the podman-socket
  precedent this decision rides on; Related-only, stays live.
