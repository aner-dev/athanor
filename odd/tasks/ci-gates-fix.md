# Feature: ci-gates-fix (L2 payload-contract + toolchain cost)

Fix the red L2 Render gate (systemic — every PR fails it) and answer the
toolchain 6-minute cost. Branch: fix/ci-runner-cnp-fqdn (reused; gate fix
rides before the CNP review).

## Specs

- S1 L2 `render` job fails at step `Payload contract`
  (`validate-secrets-contract.sh`), NOT at kustomize. Proof: run 454 job 2
  log tail — `audit: 5 error(s), 2 warning(s)`. Kustomize itself is green
  (local PASS 166/FAIL 0; L3 green in CI).
- S2 The 5 errors are tree violations at base, no PR causes them:
  E1 `naming-vocabulary: k8s/velero/velero: target velero-s3 must be
  <app>-backup` (contract-side rule bao-audit:139);
  E2 `target-keys: velero/velero-s3: missing Secret key(s): cloud`
  (audit builds keys[] from spec.data[] only, bao-audit:327 — template keys
  invisible; contract notes say `cloud` is not stored, rendered via template);
  E3 `target-name: longhorn-s3-secret-compat must equal target`;
  E4 `naming-vocabulary: responsibility 'secret' outside vocabulary`;
  E5 `unknown-manifest: longhorn-s3-secret` (id = namespace/target of the
  compat ES — deleting compat kills E3+E4+E5 together).
- S3 Toolchain 6m35s is NOT mise: setup ≈ seconds (engine image bakes tools,
  zero cache steps in repo — confirmed). `time -p` shows 380s inside
  `test-gates-image-tools-blindspots.sh`: 7 sequential probes × (full-tree
  cp -r + guard run). Cache cannot fix CPU-bound probes. Options: parallelize
  (remote branch test/ci-blindspots-parallel exists — do NOT duplicate),
  trim probes, or accept (SIGNAL never blocks). Proposal + user decision.

## Tasks

- [ ] T1 Velero manifests: rename ES + target `velero-s3` → `velero-backup`,
  helm `existingSecret` + comments. Route: bounded writer (storage skill).
- [ ] T2 Longhorn: delete stale `external-secret-compat.yaml` (live uses
  `longhorn-secrets` per HelmRelease Ready 1.12.0; both Secrets 47h,
  compat serves no consumer). Route: same writer. Verifies E3-E5 gone.
- [ ] T3 Contract proposal for human (agent NEVER edits contract):
  secretName → `velero-backup`, drop `cloud: cloud` from target.keys
  (derived, not stored), allowlist id → `velero/velero-backup`. Human
  applies, agent re-runs audit → green.
- [ ] T4 Toolchain recommendation + question (parallel vs trim vs accept).
  No code until decided.

## Log

- L1 operator 2026-10-31: L2 fails on every PR/worktree (not one author's
  error); toolchain ~6min + CPU noise, suspected mise reinstalls, wants
  cache reuse. Evidence: runs 525-540 almost all failure; run 454 L2 dies
  in 21s at payload step; job 10 spends 380s in probes.
- L2 repro: `mise exec -- bao-audit --root .` on this tree → same 5 errors.
- L3 live: HelmRelease longhorn Ready 1.12.0; Secrets longhorn-s3-secret +
  longhorn-secrets both 47h. Compat comment (stalled reconciler 2026-10-29)
  expired.
