# ODD Fix: stale service-DNS in observability manifests (post ADR-024 rename)

**Route:** gentle-orchestrator in the current worktree (no new worktree — docs-only sibling work already landed on this branch).
**Authorized by:** user 2026-10-03 ("dale" — prepare fix prompt for the gentle-orchestrator).
**Launch gate:** ONLY after the kube-linter worktree merges (`wt merge` by user) + full validation L1→L4 green on the post-merge HEAD. This fix must be linted together with everything else, not before.
**TDD:** disabled (manifest patch). Verification = commands below, not tests.
**Delivery strategy:** `single-pr` — 1 work-unit commit, DNS-only.
**Scope constraint:** two files, hostname strings only. No label changes (ADR-045 SSOT),
no pathing changes (ADR-007), no secret reads (reference `vm-auth-credentials` by
name only, never print values), no Cilium/NetworkPolicy edits. AGENTS.md + opencode.json untouched.
**Reference:** `docs/guides/observability-stack.md` ("Known drift" section) documents WHY.

## Step 0 — verify inputs (do NOT skip)

1. Drifts still present post-merge:
   `rg -n "observability\.svc" infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-engine-vmalert.yaml infrastructure/controllers/extended/observability/victoriametrics/base/storage/metrics-backup.yaml`
   (expected: 3 hits in vmalert file + 3 hits in backup file, measured 2026-10-03).
2. No namespace named `observability` exists:
   `rg -l "kind: Namespace" -g "namespace.yaml" | xargs rg "name:"` must NOT list `observability`
   (pipeline namespace is `victoriametrics` per ADR-024).
3. Resolve the live Alertmanager service name — do NOT assume it:
   `kubectl get svc -n victoriametrics | rg -i alertmanager`
   (operator convention predicts `vmalertmanager-vmalertmanager`; the stale string
   says `vmalertmanager-observability`, which matches nothing — trust the cluster).
4. Known-good anchors (do not modify these files, use as ground truth):
   - `.../observability/alerts/vmagent-metrics-collector.yaml` → remoteWrite
     `http://vmsingle-athanor-metrics-db.victoriametrics.svc:8428/api/v1/write`
   - `apps/observability/ntfy/base/server.yaml` + `.../rustfs/base/storage/job-bucket-bootstrap.yaml`
     → S3 endpoint `rustfs.rustfs.svc.cluster.local:9000`.

If step 0 shows the drifts already fixed upstream, STOP and report back instead of patching.

## A — patch vmalert URLs

File: `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-engine-vmalert.yaml`

1. `spec.datasource.url` → `http://vmsingle-athanor-metrics-db.victoriametrics.svc:8428`
2. `spec.remoteWrite.url` → `http://vmsingle-athanor-metrics-db.victoriametrics.svc:8428/api/v1/write`
   (mirrors the known-good vmagent remoteWrite exactly).
3. `spec.notifier.url` → `http://<svc-from-step-0>.victoriametrics.svc:9093`
   (namespace corrected + service name from live cluster, never from the stale string).

## B — patch vmbackup URLs

File: `infrastructure/controllers/extended/observability/victoriametrics/base/storage/metrics-backup.yaml`

1. Snapshot create/delete host → `vmsingle-athanor-metrics-db.victoriametrics.svc.cluster.local:8429`
   (same service as vmagent writes to, snapshot port `8429`).
2. S3 endpoint → `http://rustfs.rustfs.svc.cluster.local:9000`
   (matches ntfy server.yaml + bucket bootstrap job).

## Acceptance criteria

- `rg -n "observability\.svc|rustfs-namespace" infrastructure/controllers/extended/observability/victoriametrics/` returns zero hits.
- `kustomize build` (or Flux dry-run) of the victoriametrics overlay succeeds; see
  `docs/guides/testing-and-validation.md` (L1→L4 local; L6 needs kubeconfig, never blind).
- kube-linter harness reports no new findings on the two touched files.
- Commit: `fix(observability): correct stale service DNS post ADR-024 rename` (conventional commits only, no attribution).
- Follow-up (NOT this task): after Flux reconciles, confirm `VMAlert` datasource reachable
  and one nightly `vm-backup-athanor` CronJob succeeds; record outcome in a TIL.
