# Feature: k3d conformance lane readiness and honest gate posture

Status: Active. Date: 2026-11-24. Lane: `fix/k3d-conformance-lane` from `forgejo/main@074ea7c4`.
Delivery: `ask-on-risk`. **Risk: item 5 (delivery/CI gates)** — changes what blocks validation; owns its own reviewable commit.

## Specs

- **S1** (user verbatim): "dale, ejecutá el siguiente slice y todo lo que sigue".
- **S2** (user verbatim): "mergeá, tira postm-erge y testing".
- **S3** (user verbatim): "ya levanté el podman rootful, ejecutá".
- **S4** (operator selection): "Abrir slice de harness (recomendado)".
- **S5** (observed failure, verbatim): `ERROR task failed` after `27/79 tests failed` in `cilium connectivity test`, while `cilium-dbg preflight validate-cnp` had reported `All CCNPs and CNPs valid!`.
- **S6** (observed failure, verbatim): `no matches for kind "CiliumNetworkPolicy" in version "cilium.io/v2"` in P4 when the staged runner skipped `k3d:validate`.
- **S7** (observed failure, verbatim): `persistentvolumeclaim/probe-p5-data did not reach Bound within 90s (phase 'Pending')`.

## Tasks

- [x] T1 — S1-S4: tracker abierto como commit #1 `a64ea556` antes de cualquier edición de scripts; route `inline`.
- [x] T2 — S5: Stage 3 CNP preflight sigue siendo el único gate; Stage 4 connectivity es informativa con `--single-node`, `--test '!/pod-to-world'`, JUnit + log y rc visible; route `inline`.
- [x] T3 — S6-S7: `k3d:up` ahora espera Cilium y `local-path-provisioner` antes de `done`; route `inline`.
- [x] T4 — S4: stage 2 declara `SKIPPED BY DESIGN`, sin Flux bootstrap; README corregido en las dos líneas que lo daban por hecho; P7 sigue SIGNAL; route `inline`.
- [x] T5 — S1-S4: `bash -n` PASS, `k3d:up --dry-run` PASS; staged k3d testing P4/P5 PASS, P7 SIGNAL, 0 FAIL, INCOMPLETE solo por P3/P6 live-only; full loop `done: all` con CNP gate PASS y connectivity `rc=1 — NOT A GATE`. **Risk: item 5** — verifier independiente PASS en 6/6; route `inline`.
- [ ] T6 — S1: push branch y PR con template, `type:bug` (prefijo `fix/`), assignee `forgejo_admin`, sufijo `[fix/k3d-conformance-lane]`; route `inline`; pendiente.

## Log

- L1 (original request, verbatim): "dale, ejecutá el siguiente slice y todo lo que sigue".
- L2 (merge and testing request, verbatim): "mergeá, tira postm-erge y testing".
- L3 (operator action, verbatim): "ya levanté el podman rootful, ejecutá".
- L4 (prior verdict): PR #869 merged (`6bdfd2900`); `testing:workload` FILLED; `testing:contract` with live lane INCOMPLETE (4 PASS/3 k3d-only SKIP/0 FAIL). Full k3d loop: CNP GATE PASS, connectivity 27/79 failed, mise treated it as gate; teardown OK. Staged k3d testing: P4 FAIL (no CNP CRDs), P5 FAIL (PVC Pending), P7 SIGNAL (ESO absent). Logs: `/tmp/k3d-loop-pr869-rootful.log`, `/tmp/k3d-testing-pr869.log`.
- L5 (evidence map): `mise/tasks/k3d/validate:120` runs connectivity under `set -e`; `mise/tasks/k3d/up:173-174` installs Cilium without wait; `mise/tasks/k3d/loop:43-47` only echoes bootstrap; `scripts/check-testing-contract.sh:312` keeps P7 as signal by contract. k3d-local-dev skill §Decision Gates and §Execution Steps 4-5 explicitly make connectivity informational and require `cilium status --wait`.
- L6 (2026-11-24, ejecución y verificación): work unit `4785999b` (5 files, +36/-16) corrigió los tres tasks y el README; probe regresivo `tests/scripts/test-k3d-conformance-gate-posture.sh` agregado. Staged run `/tmp/k3d-testing-fix.log`: P4 PASS, P5 PASS, P7 SIGNAL (ESO ausente por diseño), `PASS 4 | SKIP 2 | FAIL 0 | SIGNAL 1`, veredicto INCOMPLETE por P3/P6 live-only. Full loop `/tmp/k3d-loop-fix.log`: `All CCNPs and CNPs valid!`, connectivity `rc=1 — NOT A GATE` con log/JUnit en el worktree, SOPS key derivation OK (sin archivo target: NO es decrypt verification), `[k3d:loop] done: all`, cluster borrado; solo queda el cluster ajeno `feat-supersonic-config`. `gentle-ai-verify` Risk item 5: 6/6 PASS, sin bloqueos. Deuda pre-existente fuera de este slice: Stage 5 de `k3d:validate` no decrypta un archivo SOPS real.
