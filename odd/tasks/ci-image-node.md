# ODD Fix: CI job images need Node.js for actions/checkout

**Route:** user-executed (image builds are manual podman flows per `docs/conventions/registry-usage.md`; no Dockerfiles in repo). Agent prepares digests + manifest updates only. Reconciled 2026-10-15: `pr-gate.yaml` runs on `debian-slim` (see `.forgejo/workflows/pr-gate.yaml:15-17,32,84,104,124,155,182`), so `debian-runner` is primary; `ubuntu-runner` is fallback only.
**Authorized by:** user 2026-10-10 (PR #6 CI red root-caused to missing node).
**Launch gate:** runner Online (done 2026-10-10); jobs execute, only checkout fails.
**TDD:** disabled (images + digests). Verification = green PR gate run below.
**Delivery strategy:** 2 work-unit commits (image push is manual ceremony, digest bump + README table committed). Conventional commits only, no attribution, no push.
**Delegation mandate:** inline only (single-file edits + procedure). No subagents.
**Scope constraint:** `debian-runner` image first (pr-gate runs on `debian-slim` since fix/ci-hardening + fix/ci-gate merges #25/#26); other engines only if their jobs need node. Manifest digest pins + README table ride together. Explicitly OUT: act/podman `docker cp` quirk (cosmetic once checkout works — jobs proceed past it? verify, else its own track), L6, AGENTS.md + opencode.json.

## Problem

Every PR gate job dies in ~4s at `actions/checkout@v4` when the runner image
lacks `node` (checkout v4 requires Node 20), compounded by an act+podman
`docker cp ... path escapes from parent` error on the same step. Originally
proven on `ubuntu-runner` in job log `actions_log/.../25.log.zst` 2026-10-10
(runner healthy, Declare fine — purely image content).

Reconciliation 2026-10-15: `pr-gate.yaml` migrated to `debian-slim`
(`athanor/ci/debian-runner@sha256:3783cc01...`), `pr-gate.yaml:15-17` claims
node 20 + mise baked in, but `docs/guides/ci-runner-images.md` still lists
Node 20+ as "target content (to bake at next manual build)". Treat
`debian-runner` content as UNVERIFIED until `podman image inspect` or a green
gate run proves `node` present. If missing, same 4s death applies on Debian.

## Evidence

- `node: executable file not found in $PATH` + `exitcode 127` in job logs (2026-10-10, ubuntu-runner).
- Runner labels 2026-10-15 (`apps/forgejo-runner/base/helm-release.yaml:86-89`): `ubuntu-latest`/`ubuntu-noble` → `ubuntu-runner@sha256:008173c2...`; `debian-slim` → `debian-runner@sha256:3783cc01...` (current pr-gate engine).

## Actionable Checklist

- [ ] N1 verify/rebuild `debian-runner` with Node 20+ (user: `podman image inspect` for `node --version`; if missing, podman build, tag, push per registry-usage ceremony; record new digest, never paste secrets). `ubuntu-runner` rebuild only if a job demonstrably needs it.
- [ ] N2 bump digest pins in `apps/forgejo-runner/base/helm-release.yaml` labels + README table (agent, single commit)
- [ ] N3 verify: open/move a PR and watch pr-gate go green end-to-end (GATE jobs must pass, SIGNAL informational)

## Acceptance Criteria

- pr-gate L2/L3 jobs green on a real PR (not just runner receiving tasks).
- Digests pinned by sha256 in both manifests and README (no floating tags).

## Applicable Checks

- `podman image inspect` digest matches pins.
- One green PR gate run observed in Forgejo UI.
- `git status` shows only helm-release + README touched.
