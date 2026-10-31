# ODD: fix-ci-trivy-helpers — trivy SIGNAL step re-exports CONTAINERS_CONF

**Objective:** trivy image scan (SIGNAL trial) goes green; cosign stays red until the human re-enters the PEM (separate ceremony, not this branch).

**Branch:** `fix/ci-trivy-helpers` (worktree `~/workspaces/homelab.fix-ci-trivy-helpers`, base `forgejo/main@349e9a03`).

**Route:** direct inline (1 file, understood, contained). **TDD:** off; verificación por efecto. **Delivery:** ask-on-risk.

## Specs

- **S1 (root cause, run 457 log).** Trivy step failed exit 125 `could not find a working conmon binary` with DEFAULT search paths — because each CI step is a fresh shell: the assemble step's `export CONTAINERS_CONF=/tmp/containers-ci.conf` does not cross over (files persist, env does not). Without the export, podman ignores the helper config.
- **S2 (fix).** One line in the trivy step: `export CONTAINERS_CONF=/tmp/containers-ci.conf` before `podman save`. No lock change, no new tool, no secrets.
- **S3 (out of scope / segundo fix).** Cosign `invalid pem block` = secret en scope
  inalcanzable (org `athanor` vs repo de user `forgejo_admin` → valor vacío;
  audit doc L4). Tras crearlo a nivel repo, attempt-3 muestra key válida pero
  `UNAUTHORIZED` al registry: `podman login` no alimenta a cosign → este fix
  escribe `/tmp/ci-auth/config.json` (vía `DOCKER_CONFIG`) desde `REGISTRY_USER/TOKEN` en el step (nunca
  en git). Trivy 125 = falta `export CONTAINERS_CONF` (S1).

## Tasks

- [x] T0 — Export CONTAINERS_CONF en el step trivy; yamllint + bash -n green.
- [x] T0b — `/tmp/ci-auth/config.json` (vía `DOCKER_CONFIG`) en el step cosign (attempt-3: key OK, falta auth registry); lint+shell green.
- [ ] T1 — PR + trial (merge-push on main) + log muestra sign y scan verdes.

## Log

- L1 — 2026-10-31: run 457 post-merge green everywhere except the two SIGNAL steps (cosign exit 1 PEM, trivy exit 125 conmon). Este fix ataca solo trivy.
- L2 — 2026-10-31: rerun attempt-2 confirma PEM intacto → causa raíz en scope (org vs user-repo, audit L4). Tras crear secrets a nivel repo, attempt-3: key válida, nuevo gap `UNAUTHORIZED` registry → fix docker-config en esta misma rama (un solo PR, aún sin revisar).
