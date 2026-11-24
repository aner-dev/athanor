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

- [ ] T1 — S1-S4: open this tracker as commit #1 before any script edit; route `inline`; commit pending.
- [ ] T2 — S5: keep `cilium-dbg preflight validate-cnp` as the hard gate; make the full `cilium connectivity test` informational with `--single-node`, `--test '!/pod-to-world'`, JUnit + log artifacts, and rc echoed without aborting; route `inline`; commit pending.
- [ ] T3 — S6-S7: add `cilium status --wait` and `kubectl -n kube-system rollout status deploy/local-path-provisioner --timeout=180s` to `k3d:up` so staged P4/P5 runs see CRDs and a ready provisioner; route `inline`; commit pending.
- [ ] T4 — S4: make the loop's bootstrap stage honest (it is currently echo-only): either implement real Flux bootstrap or state explicitly that it is skipped and P7 remains SIGNAL; update the README claim; route `inline`; commit pending.
- [ ] T5 — S1-S4: static checks (`bash -n`, dry-runs), full `k3d:loop all` with rootful socket, and `CONFORMANCE_CLUSTER=k3d mise run testing:contract`; report exact verdicts. **Risk: item 5** — independent verifier required before declaring done; route `inline`; commit pending.
- [ ] T6 — S1: push branch and open PR with template body, `type:chore`, assignee `forgejo_admin`, title suffix `[fix/k3d-conformance-lane]`; route `inline`; commit/PR pending.

## Log

- L1 (original request, verbatim): "dale, ejecutá el siguiente slice y todo lo que sigue".
- L2 (merge and testing request, verbatim): "mergeá, tira postm-erge y testing".
- L3 (operator action, verbatim): "ya levanté el podman rootful, ejecutá".
- L4 (prior verdict): PR #869 merged (`6bdfd2900`); `testing:workload` FILLED; `testing:contract` with live lane INCOMPLETE (4 PASS/3 k3d-only SKIP/0 FAIL). Full k3d loop: CNP GATE PASS, connectivity 27/79 failed, mise treated it as gate; teardown OK. Staged k3d testing: P4 FAIL (no CNP CRDs), P5 FAIL (PVC Pending), P7 SIGNAL (ESO absent). Logs: `/tmp/k3d-loop-pr869-rootful.log`, `/tmp/k3d-testing-pr869.log`.
- L5 (evidence map): `mise/tasks/k3d/validate:120` runs connectivity under `set -e`; `mise/tasks/k3d/up:173-174` installs Cilium without wait; `mise/tasks/k3d/loop:43-47` only echoes bootstrap; `scripts/check-testing-contract.sh:312` keeps P7 as signal by contract. k3d-local-dev skill §Decision Gates and §Execution Steps 4-5 explicitly make connectivity informational and require `cilium status --wait`.
