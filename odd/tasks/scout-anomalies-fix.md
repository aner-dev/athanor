# ODD Fix: scout anomalies lane (fast parallel worktree, no design)

**Route:** gentle-orchestrator in a dedicated worktree (branch `fix/scout-anomalies`, base = current `main` HEAD at launch). Parallel-safe: touches files no other track owns.
**Authorized by:** user 2026-10-05 (HelmRelease scout + pre-headscale gates tracker, Gate D).
**Launch gate:** L1→L4 baseline recorded; proceed when touched overlays build green + zero NEW failures vs baseline (scoped-gate doctrine).
**TDD:** disabled (mechanical fixes). Verification = commands below, not tests.
**Delivery strategy:** 1–2 work-unit commits (one if all trivially green, split if any item escalates). Conventional commits only, no attribution.
**Scope constraint:** the 6 items below ONLY. No redesigns, no new baselines, no secret reads (names only). If any item turns out stateful or ambiguous, SKIP it with a named follow-up instead of guessing — evidence first, always. AGENTS.md + opencode.json untouched.
**Reference:** `odd/tasks/pre-headscale-gates.md` (Gate D); ADR-047 (buckets); `infrastructure/crds/system/storage-classes/storage-classes.yaml` (class SSOT).

## Step 0 — verify inputs (do NOT skip)

1. Each anomaly still present on base HEAD (list exact hits with `rg -n`; any item already fixed upstream → drop it from scope, report, do not re-edit).
2. No other open worktree owns these files (ask-free check: `git branch -a` shows refine/* tracks; these paths are outside their task scopes — if overlap found, STOP and report).

## A — the fixes (each: verify → smallest correct edit → build touched overlay)

1. **Velero apiVersion typo:** `infrastructure/.../velero/base/helm-release.yaml` `helmb.toolkit.fluxcd.io/v2` → `helm.toolkit.fluxcd.io/v2`. Pure typo, zero behavior change.
2. **Atlas stub:** `infrastructure/.../atlas/base/helm-release.yaml` (2 lines, not a HelmRelease). Verdict with evidence: either a real skeleton (if atlas deployment is intended — check for any other atlas manifests/references first) or DELETE the file. No third option, no placeholder left behind.
3. **Bare `longhorn` storageClass** (linkding + atuin PVCs): no such class exists. Remap to the defined SSOT class that matches each workload's needs (default candidate: `longhorn-strict-local` — confirm against `storage-classes.yaml` descriptions + each PVC's size/accessMode before writing). If either PVC is already bound live and the class change would orphan data, SKIP with follow-up (stateful ambiguity — needs cluster proof, never guess).
4. **Velero bucket vs ADR-047:** `backupStorageLocation.bucket: velero-backups` contradicts the 4-bucket taxonomy (`athanor-backups`). Same statefulness rule: if backups already exist in `velero-backups` (check for any reference/manifest evidence; live-bucket proof needs cluster), SKIP with follow-up instead of orphaning history. Docs-only correction otherwise.
5. **ntfy `route-http.yaml` (0 bytes, unreferenced):** DELETE the file (verified unreferenced from its kustomization). If anything references it at Step 0, wire it instead of deleting — report which.
6. **scrape-pod stale comment:** verify post-`9069ab6` state first — likely already fixed; touch only if stale text remains.

## Acceptance criteria

- `rg` for each anomaly pattern returns zero hits (minus explicitly SKIPPED items with follow-ups).
- Touched overlays build green (kustomize + kubeconform); zero NEW L2 failures vs baseline.
- `scripts/check-adr.sh` PASS; label verifiers PASS (storage-class changes must not break closed world).
- 1–2 work-unit commits, e.g. `fix(repo): resolve scout anomalies lane (typo, stub, dangling classes)`.
- Follow-ups (NOT this task): anything SKIPPED for statefulness (bucket contents, bound PVCs) goes back to `pre-headscale-gates.md` Gate D as named items with the evidence found.
