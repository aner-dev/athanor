# ODD Fix: CI job images need Node.js for actions/checkout

**Route:** user-executed (image builds are manual podman flows per `docs/conventions/registry-usage.md`; no Dockerfiles in repo). Agent prepares digests + manifest updates only.
**Authorized by:** user 2026-10-10 (PR #6 CI red root-caused to missing node).
**Launch gate:** runner Online (done 2026-10-10); jobs execute, only checkout fails.
**TDD:** disabled (images + digests). Verification = green PR gate run below.
**Delivery strategy:** 2 work-unit commits (image push is manual ceremony, digest bump + README table committed). Conventional commits only, no attribution, no push.
**Delegation mandate:** inline only (single-file edits + procedure). No subagents.
**Scope constraint:** `ubuntu-runner` image first (pr-gate runs on it); other engines only if their jobs need node. Manifest digest pins + README table ride together. Explicitly OUT: act/podman `docker cp` quirk (cosmetic once checkout works — jobs proceed past it? verify, else its own track), L6, AGENTS.md + opencode.json.

## Problem

Every PR gate job dies in ~4s at `actions/checkout@v4`: the `ubuntu-runner`
image has no `node` binary (checkout v4 requires Node 20), compounded by an
act+podman `docker cp ... path escapes from parent` error on the same step.
Proven in job log `actions_log/.../25.log.zst` 2026-10-10 (runner healthy,
Declare fine — this is purely image content).

## Evidence

- `node: executable file not found in $PATH` + `exitcode 127` in job logs.
- Runner labels resolve `ubuntu-latest` to the nodless image (helm-release
  labels + README digest table).

## Actionable Checklist

- [ ] N1 rebuild `ubuntu-runner` on Node 20+ (user: podman build, tag, push per registry-usage ceremony; record new digest, never paste secrets)
- [ ] N2 bump digest pins in `apps/forgejo-runner/base/helm-release.yaml` labels + README table (agent, single commit)
- [ ] N3 verify: open/move a PR and watch pr-gate go green end-to-end (GATE jobs must pass, SIGNAL informational)

## Acceptance Criteria

- pr-gate L2/L3 jobs green on a real PR (not just runner receiving tasks).
- Digests pinned by sha256 in both manifests and README (no floating tags).

## Applicable Checks

- `podman image inspect` digest matches pins.
- One green PR gate run observed in Forgejo UI.
- `git status` shows only helm-release + README touched.
