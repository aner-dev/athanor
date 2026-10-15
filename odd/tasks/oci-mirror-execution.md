# ODD: OCI Mirror Execution (upstream population)

**Route:** inline direct (config + CronJob manifests + secret wiring; no subagents).
**Authorized by:** user 2026-10-12 (spike verdict GO conditional).
**Status:** DRAFTED — execution pends gateway https (canonical destination
unreachable); direct-HTTP interim available per standard.
**TDD:** n/a. **Delivery:** work-unit commits, conventional, no attribution,
no push. **Delegation mandate:** inline only.

## Problem

Every reconcile reaches upstream registries implicitly (ghcr.io, quay.io, five
HTTP/S chart repos). An outage or rate-limit breaks deploys that changed
nothing. The dormant keda seed proves the shape but nothing runs it, and it
drifted on host/layout/version/secrets.

## Decisions (live in docs, referenced here)

- `docs/conventions/oci-mirror-standard.md`: single list, canonical host +
  layout, semver+limit, drift-gating, secret naming, composition table.
- `.agents/skills/forgejo-registry/references/mirroring.md`: procedures.
- Spike evidence (2026-10-12): dry-run exit 0 vs real upstreams
  (app-template 3.7.3 digest == pinned; reloader 2.2.18/2.2.17); image
  `ghcr.io/fluxcd/flux-mirror:v0.9.0@sha256:24b5e45f…`.

## Actionable Checklist

- [ ] G1 v1 list `mirrors/configs/upstream.yaml`: 5 classic charts (semver
  ranges from current pins) + top OCI artifacts by criticality (app-template,
  cilium-chart, flux-operator-chart first). Dry-run green required before merge.
- [ ] G2 CronJob (`flux-system`): schedule `0 */6 * * *`, Forbid, digest-pinned
  image, ConfigMap config, Secret env (existing secrets plane), minimal RBAC.
  Destination canonical https; direct-HTTP interim only if syncing before heal.
- [ ] G3 drift alerting: exit-2 wiring to the alerts pipeline (shape only —
  no new alerting infra in this track).
- [ ] G4 first live sync + verification: rows copied, digests match sources,
  registry UI shows artifacts; record outcome. Keda seed file retired
  alongside (or with) keda removal — never extended.
- [ ] G5 close: record steady state, hand constraint-bump ownership to the
  Renovate track (regexManager coupling, already noted).

## Scope constraints

Touch: `mirrors/configs/upstream.yaml` (new), CronJob/RBAC/Secret manifests
(new, location per app-template workload convention), the two docs above
(already merged — read-only here). Explicitly OUT: keda removal itself (owner's
track), gateway fix (other worktree), OCI consumption/gitless, workload-image
mirror policy, cosign gating (opt-in later), true air-gap project.

## Acceptance Criteria

- Dry-run green on the merged list (would-copy rows read, no failures).
- First live sync observed: artifacts in registry, digests verified, drift
  alert path exercised or explicitly deferred with reason.
- Keda seed retired or its retirement scheduled with the keda removal.

## Applicable Checks

- `flux mirror sync --dry-run -o yaml` per list change (ephemeral binary).
- kubeconform render of new manifests (L3 gate covers them once added).
- `git status` shows only the surfaces above.
