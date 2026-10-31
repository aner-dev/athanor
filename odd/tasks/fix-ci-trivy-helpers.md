# ODD: fix-ci-trivy-helpers — trivy SIGNAL step re-exports CONTAINERS_CONF

**Objective:** trivy image scan (SIGNAL trial) goes green; cosign stays red until the human re-enters the PEM (separate ceremony, not this branch).

**Branch:** `fix/ci-trivy-helpers` (worktree `~/workspaces/homelab.fix-ci-trivy-helpers`, base `forgejo/main@349e9a03`).

**Route:** direct inline (1 file, understood, contained). **TDD:** off; verificación por efecto. **Delivery:** ask-on-risk.

## Specs

- **S1 (root cause, run 457 log).** Trivy step failed exit 125 `could not find a working conmon binary` with DEFAULT search paths — because each CI step is a fresh shell: the assemble step's `export CONTAINERS_CONF=/tmp/containers-ci.conf` does not cross over (files persist, env does not). Without the export, podman ignores the helper config.
- **S2 (fix).** One line in the trivy step: `export CONTAINERS_CONF=/tmp/containers-ci.conf` before `podman save`. No lock change, no new tool, no secrets.
- **S3 (out of scope).** Cosign `invalid pem block` = stored secret value hygiene → human re-entry in Forgejo UI (bao does NOT manage Actions secrets). Never promoted to GATE until both SIGNALs go green.

## Tasks

- [x] T0 — One-line export + verdict comment; yamllint + bash -n green.
- [ ] T1 — PR + trial (merge-push on main) + log shows trivy scanning the image.

## Log

- L1 — 2026-10-31: run 457 post-merge green everywhere except the two SIGNAL steps (cosign exit 1 PEM, trivy exit 125 conmon). Este fix ataca solo trivy.
