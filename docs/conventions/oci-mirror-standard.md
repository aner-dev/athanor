# OCI Mirror Standard (upstream population via flux-mirror)

**Status:** doctrine. **Decided:** 2026-10-12 (spike verified; adopts dormant
`mirrors/configs/keda-http-mirror.yaml` pattern with corrections).
**Audience:** any agent adding a mirror entry, wiring the sync job, or
debugging why the cluster reaches upstream. Read this whole file first.
**Tool:** `flux-mirror` (`ghcr.io/fluxcd/flux-mirror:v0.9.0@sha256:24b5e45f794767b90d90a2edc4249f67ba9c27bf528f6cfe5853a6cf586329bf`,
spike-verified `--dry-run`). Goal: **reconcile-time independence** — the
cluster never reaches upstream registries at reconcile time. (Full air-gap is
a system property, not this doc; see Out of scope.)

## WHY (one paragraph)

Upstream registries (ghcr.io, quay.io, chart repos) are implicit runtime
dependencies of every reconcile: an outage or rate-limit breaks deploys that
changed nothing. The repo already decided local-first twice — containerd
mirroring without public fallback (reactive cache) and ADR-065 naming
`mirrors/` as the offline-deploy answer. This standard adds the missing half:
**proactive, declarative, audited population** of `registry.athanor.local`
via `flux-mirror`, so serving stays local even when the internet does not.

## Normative rules

- **MUST:** one mirror list, `mirrors/configs/upstream.yaml`
  (`apiVersion: mirror.plugin.fluxcd.io/v1beta1`), sections `charts[]`
  (HTTP/S sources) + `artifacts[]` (OCI-to-OCI). No per-file sprawl.
- **MUST:** destination host `registry.athanor.local`, layout
  `athanor/<name>` (verbatim [oci-artifact-standard](oci-artifact-standard.md)).
  NEVER user-namespaced layouts (`forgejo_admin/charts` dies with the keda file).
- **MUST:** `version:` semver range + `limit:` top-N (charts) /
  `selector: {semver, limit}` (artifacts). NEVER exact pins — a pinned mirror
  fossilizes vulnerabilities. `limit` doubles as the disk-retention policy.
- **MUST:** secrets `${REGISTRY_USER}` / `${REGISTRY_TOKEN}` via envsubst
  (existing secrets convention). NEVER hardcoded usernames, NEVER a second
  secret naming (`FORGEJO_PAT` dies with the keda file).
- **MUST:** sync runs as an in-cluster CronJob (`flux-system`), image pinned
  by digest, `concurrencyPolicy: Forbid`, default drift exit code (drift = 2
  = alert, never silent). Destination via direct Service DNS while gateway L7
  is down (documented interim `--insecure` over ClusterIP HTTP); canonical
  https once healed.
- **MUST:** every list change is previewed first:
  `flux mirror sync <file> --dry-run -o yaml` (exit 0, `would-copy` rows).
  Merge nothing whose dry-run you have not read.
- **NEVER:** mirror CI toolchains, OS packages, or anything non-OCI through
  this mechanism — scope is charts + OCI artifacts only.
- **NEVER:** `overwrite: true` except deliberate tag repair (drifted tags get
  investigated, not bulldozed — `--overwrite` is the incident tool).

## Composition (the three layers, no overlaps)

| Layer | Mechanism | Role |
|---|---|---|
| Population (proactive, audited) | flux-mirror CronJob (this doc) | Upstreams land in the local registry on schedule, semver-gated |
| Serving (reactive cache) | containerd mirroring, no public fallback (decided) | Kubelet pulls local-only; upstream unreachable = non-event |
| Consumption (pinned) | OCIRepository/digest pins (artifact standard) | Reconcile is content-addressed; `latest` never decides |

## Scheduling & capacity

- `0 */6 * * *` default (upstream docs' cadence; cheap: idempotent, copies
  only missing/drifted). One lightweight pod, Forbid concurrency — negligible
  against build jobs. Tune with egress evidence, not feelings.
- Semver-constraint bumps belong to Renovate `regexManager` (future coupling,
  not this doc's job): mirrors that stop tracking upstream are frozen
  vulnerabilities with extra steps.

## Migration (keda seed → v1 list)

`mirrors/configs/keda-http-mirror.yaml` (dormant seed, nothing consumes it)
is adopted structurally and corrected on all four drifted points (host,
layout, semver+limit, secret names). Its keda entry retires with the pending
keda removal; the file is superseded by `upstream.yaml`, not edited in place.

## Explicitly out of scope

- Enabling the CronJob's first live sync (pends gateway https for the
  canonical destination; direct-HTTP interim per rule above).
- OCI consumption/gitless (separate track), workload-image mirroring policy
  (images ride containerd pull-through until proven otherwise).
- True air-gap (OS mirror, toolchain vendoring, DNS/NTP independence, and
  the pull-the-plug drill that proves it) — a project, not a paragraph.
- Cosign-gated mirroring (opt-in later; config supports it day one).

## References

- Upstream: https://fluxcd.io/flux/cli-plugins/flux-mirror/ (declarative model)
- Upstream: https://fluxcd.io/flux/cli-plugins/flux-mirror/sync/ (flags, exit codes, CronJob shape)
- Procedures: `.agents/skills/forgejo-registry/references/mirroring.md`
- Seed: `mirrors/configs/keda-http-mirror.yaml` (superseded, do not extend)
- Offline-deploy backing: ADR-065; image half: forgejo-runner-enhancements track
- Tracker: `odd/tasks/oci-mirror-execution.md`
