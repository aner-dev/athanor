# ODD Fix: CI job images need Node.js for actions/checkout

**Route:** user-executed ceremony for image builds (manual podman flows per `docs/conventions/registry-usage.md`; the recipe is `apps/forgejo-runner/Containerfile`). Agent prepares digests + manifest updates only. Reconciled 2026-10-15: `pr-gate.yaml` runs on `debian-slim` (see `.forgejo/workflows/pr-gate.yaml:15-17,32,84,104,124,155,182`), so `debian-runner` is primary; `ubuntu-runner` is fallback only.
**Authorized by:** user 2026-10-10 (PR #6 CI red root-caused to missing node).
**Launch gate:** runner Online (done 2026-10-10); jobs execute, only checkout fails. 2026-10-19: jobs no longer even reach checkout — the image pull fails (see the outage section below).
**TDD:** disabled (images + digests). Verification = green PR gate run below.
**Delivery strategy:** work-unit commits, no push — as of 2026-10-20, seven shipped on `fix/runner-image-pins` (PR #78: digest pins, README table, guide, pr-gate, Containerfile, CNP) plus the fix-round unit in `odd/tasks/ci-engine-image-fix-round.md`. Conventional commits only, no attribution.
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

## 2026-10-19 — CI outage root-caused: engine image gone + registry auth

Every job of every run since 2026-10-10 died in ~0.2s. Two stacked defects,
both confirmed against the registry and the job logs
(`/data/actions_log/<owner>/<repo>/<xx>/<task>.log.zst` in the forgejo pod):

1. **Registry auth.** The runner pulls through the HOST rootless podman
   (`DOCKER_HOST=/run/user/1000/podman/podman.sock`, uid 1000 = aner); the
   pull went out anonymous:
   `unable to retrieve auth token: invalid username/password: unauthorized`.
   The stored `aner` credential was already dead (401 on `/api/v1/user` and
   on `/v2/token`). Fixed on the host: `podman login` for
   `forgejo.athanor.local:9443`. The durable mechanism, re-verified
   2026-10-20 (corrected by review S5): the credential actually lives in
   `~/.config/containers/auth.json` (XDG config — reboot-durable); the
   transient runtime path `/run/user/1000/containers/auth.json` does NOT
   exist and digest pulls still succeed, so the earlier "both authfiles"
   wording was wrong. Proof by effect, not by reading the token:
   `podman login --get-login forgejo.athanor.local:9443` → `forgejo_admin`;
   `podman pull` by digest rc=0. NOT reproducible from the
   repo — the durable least-privilege path is the token broker ODD.
2. **The pinned digests do not exist.** All four pins in
   `apps/forgejo-runner/base/helm-release.yaml` return HTTP 404
   (`manifest unknown`). The registry only holds the upstream BASE images
   under the `athanor/ci/*` names — no CI engine at all. Proven by reading
   the image config blobs: `debian-runner` has ONE layer, its history is
   `# debian.sh --arch 'amd64' out/ 'bookworm'`, and `command -v node mise
   git` inside the pulled image all come back AUSENTE. Same shape for
   `ubuntu-runner` (plain `ubuntu:24.04`), `alpine-runner` (alpine
   minirootfs) and `wolfi-base` (chainguard via apko).

Consequence: the engine image the gate needs (bash, git, curl, python3,
Node 20+, mise — see §Target content) has to be REBUILT and PUSHED (user
ceremony), and only then can the pins point at it. Re-pinning at the current
base images would make the pull succeed and the job die at
`actions/checkout` instead — a different red, not a green one.

Operational note: the runner reads `config.yaml` from a `subPath` mount
(`/prefix/etc/runner/config.yaml`). A ConfigMap data change rolls the
Deployment automatically — app-template computes `checksum/configMaps`
(3.7.3 and ≥5.x alike). Verify with
`kubectl rollout status deploy/forgejo-runner -n forgejo-runner`; keep the
manual `rollout restart` only as an explicit fallback.

3. **Egress: the runner could not fetch the actions.** The runner clones the
   action repository (`actions/checkout` → `data.forgejo.org`) from its own
   pod BEFORE the job container runs a step. The runner's CiliumNetworkPolicy
   (`apps/forgejo-runner/base/networking/cnp.yaml`) did not allow that host,
   so every job died at "Checkout" with `Failed to connect to server`. Same
   class of gap for `github.com` / `api.github.com`, the hosts the lockfile
   downloads tool assets from when a tool is not baked. Fixed in the CNP.

## Evidence

- `node: executable file not found in $PATH` + `exitcode 127` in job logs (2026-10-10, ubuntu-runner).
- Runner labels 2026-10-15 (`apps/forgejo-runner/base/helm-release.yaml:86-89`), since SUPERSEDED — those pins 404'd: `ubuntu-latest`/`ubuntu-noble` → `ubuntu-runner@sha256:008173c2...`; `debian-slim` → `debian-runner@sha256:3783cc01...`. Current pins (2026-10-19 re-pins, `helm-release.yaml:91-95`): ubuntu `40855cec...`, alpine `1af954b2...`, debian `f4d13f9f...` (the engine pr-gate runs on), wolfi `10b4d2f9...`.

## Actionable Checklist

- [x] N1 rebuild + push `debian-runner` with Node 20+, mise, git, curl, python3. Verification done 2026-10-19: the published image was the plain `debian:bookworm-slim` base — `node`, `mise` and `git` all ABSENT. Rebuilt 2026-10-19 from `apps/forgejo-runner/Containerfile` (base digest-pinned, gawk + mise-managed Python + `MISE_AUTO_INSTALL=false` added) and pushed as `athanor/ci/debian-runner` (tags `bookworm-slim`, short-SHA, `latest`).
- [x] N2 bump digest pins in `apps/forgejo-runner/base/helm-release.yaml` labels + README table + `docs/guides/ci-runner-images.md` (agent, single commit). Pinned to the digest the registry serves for `bookworm-slim`; the other three labels re-pinned off their dead digests onto the ones that exist (base-only images — the guide now says so).
- [ ] N3 verify: open/move a PR and watch pr-gate go green end-to-end (GATE jobs must pass, SIGNAL informational). Requires the pins to be merged; the runner Deployment rolls automatically on the ConfigMap change (app-template `checksum/configMaps`, manual restart only as fallback). Everything up to the roll is proven locally: the engine image runs `mise install --locked <gate list>`, L2 (`PASS 133 | FAIL 8 | SKIP 3`, identical to the base) and `check-adr` (`PASS: all 6 checks`) inside the image.

## Acceptance Criteria

- pr-gate L2/L3 jobs green on a real PR (not just runner receiving tasks).
- Digests pinned by sha256 in both manifests and README (no floating tags).

## Applicable Checks

- `podman image inspect` digest matches pins.
- One green PR gate run observed in Forgejo UI.
- (superseded 2026-10-20) `git status` scope: the original "only helm-release + README" is stale — PR #78 ended at 11 files (pins, README digest table, SSOT guide, pr-gate, engine recipe, CNP).
