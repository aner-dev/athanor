# ODD Pilot: kube-linter as policy layer (report-only, NO enforcement)

**Route:** gentle-orchestrator in a dedicated worktree (branch `feat/validation-kubelinter`, base = current `docs/standardizations` HEAD at launch).
**Authorized by:** user 2026-10-03 ("dale, que mas habria que analizar... ya podes crear el plan para el gentle-orchestrator").
**TDD:** disabled (shell harness + config). Verification = commands below, not tests.
**Delivery strategy:** `single-pr` — 2 work-unit commits (A harness, B triage). Gating is explicitly OUT of scope (later phase).
**Scope constraint:** policy layer only. No L6 dry-run, no admission controllers (Kyverno/OPA explicitly rejected for single-node), no custom checks for ADR-045/047 yet (horizon, not this pilot). AGENTS.md + opencode.json untouched.

## Step 0 — verify inputs (do NOT skip)

1. Raw-manifest coverage: `rg -l "kind: (Deployment|StatefulSet|DaemonSet)" apps/ infrastructure/ clusters/` (expected ~4 files, measured 2026-10-03).
2. HelmRelease opacity: `rg -l "kind: HelmRelease" apps/ infrastructure/ clusters/` (expected ~25 files). These are OPAQUE to bundle-linting — pod specs live inside charts, rendered server-side by Flux.
3. Vendored charts location: find `charts/` dirs (L2/L3 scripts prune `*/charts/*`, so they exist). Confirm kube-linter can target them via its native Helm support.
4. CI wiring: confirm no workflow invokes `validate-k*.sh` today (none found 2026-10-03); harness stays manual/local like L2/L3 until CI phase.

If (1)+(3) yield near-zero lintable surface, STOP and report back instead of building the harness.

## A — pin toolchain + report-only harness

1. `mise use kube-linter@0.8.3` (default backend `aqua:stackrox/kube-linter`; latest verified 2026-10-03). Expect `mise.toml` +2 lines-ish, `mise.lock` additions only. Drift check must stay `[]`.
2. `scripts/validate-kubelinter.sh` following L2/L3 conventions (`set -euo pipefail`, `# Policy layer:` header comment, SKIP/FAIL reporting, never pipes to apply):
   - Input = raw manifests + vendored charts (NOT the kustomize bundle — see step 0.2).
   - ALWAYS exit 0 (report-only, mirrors flux-schema FSP-2). Findings to stdout.
3. `.kube-linter.yaml` at repo root with zero exclusions initially (measure noise first, curate in B).
4. Commit: `chore(validation): add report-only kube-linter harness`.

## B — noise triage

1. Run harness, classify every finding:
   - Real hygiene gap → fix the manifest in a follow-up (NOT this pilot).
   - Single-node noise (replicas, PDB, limits on tiny apps) → `exclude` in `.kube-linter.yaml` with one-line reason per exclusion.
   - False positive → document, exclude.
2. Record inventory in this tracker (append `## Findings`).
3. Commit: `chore(validation): curate kube-linter check set for single-node`.

## Acceptance criteria

- `scripts/validate-kubelinter.sh` runs green-exit-0 on clean tree; findings print, nothing enforced.
- `.kube-linter.yaml` exists; every exclusion has a reason.
- `mise install --locked kube-linter` passes; drift `[]`.
- No Flux/HelmRelease objects linted as workloads (scope respected).
- Gating (CI fail on findings) explicitly NOT wired — later phase after B proves signal quality.

## Findings (phase B, 2026-10-03, kube-linter 0.8.3, config `.kube-linter.yaml`)

Harness: `scripts/validate-kubelinter.sh` exits 0 in all cases (report-only, findings are signal, nothing enforced).

Counts before/after curation (fresh runs, same tree):

| Metric | Before (zero exclusions) | After (25 exclusions) |
|---|---|---|
| Total findings | 1228 | 42 (noise removal 96.6%) |
| PASS (clean inputs) | 50 | 281 |
| FAIL (files with findings) | 239 | 8 (5 ours + 3 vendored cilium) |
| SKIP HelmRelease | 23 | 23 (still skipped, never linted as workloads) |
| SKIP kustomization.yaml | 130 | 130 |
| Charts linted | 1 (cilium-1.19.1, 146 templates) | 1 |

Per-check classification (verdict: keep-enabled-as-signal vs keep-excluded-as-noise):

| Check | Count | Verdict | Reason |
|---|---|---|---|
| sorted-keys | 1050 | excluded-as-noise | Key-order style; repo orders keys semantically, fires on every manifest incl. CR envelopes. |
| writable-host-mount | 19 | excluded-as-noise | Vendored CNI by design; cilium DaemonSets require writable host mounts, not our manifests. |
| no-read-only-root-fs | 15 | **enabled-as-signal** | Real hardening gap in our batch jobs (vendored cilium portion documented below). |
| unset-memory-requirements | 14 | excluded-as-noise | Single-node: no bin-packing pressure; tiny jobs + vendored CNI omit requests by design. |
| unset-cpu-requirements | 14 | excluded-as-noise | Same as above. |
| run-as-non-root | 14 | **enabled-as-signal** | Real hardening gap in our batch jobs (vendored cilium portion documented below). |
| required-label-owner | 8 | excluded-as-noise | Opinionated default key; repo uses its own label taxonomy. |
| required-annotation-email | 8 | excluded-as-noise | Opinionated default key; ownership via athanor.io/ annotations. |
| read-secret-from-env-var | 8 | excluded-as-noise | Convention clash: env-based secret consumption is current repo convention (ADR-level change, not pilot). |
| non-isolated-pod | 8 | excluded-as-noise | False positive: only honors native NetworkPolicy; repo isolates via CiliumNetworkPolicy (ADR-040). |
| env-value-from | 8 | excluded-as-noise | False positive: secrets materialize at runtime via ExternalSecrets, unresolvable by static lint. |
| dnsconfig-options | 8 | excluded-as-noise | Opinionated: cluster DNS defaults fine on single-node. |
| no-node-affinity | 7 | excluded-as-noise | Single-node: node affinity meaningless. |
| use-namespace | 6 | excluded-as-noise | Namespaces injected by kustomize/Flux; Helm templates render namespaceless by convention. |
| privilege-escalation-container | 6 | excluded-as-noise | Vendored CNI by design (datapath), cilium-only. |
| no-liveness-probe | 4 | **enabled-as-signal** | Real gap on openbao-transit Deployment; 3 batch-job hits are probe-inapplicable noise (see gating note). |
| default-service-account | 4 | **enabled-as-signal** | Real gap, all 4 in our manifests (ntfy, transit, metrics-backup, bucket-bootstrap). |
| no-readiness-probe | 3 | **enabled-as-signal** | All on batch Jobs/CronJobs (probe-inapplicable); kept for symmetry with liveness, revisit at gating. |
| minimum-three-replicas | 3 | excluded-as-noise | Single-node: replicas > 1 pointless. |
| host-network | 3 | excluded-as-noise | Vendored CNI by design, cilium-only. |
| access-to-secrets | 3 | excluded-as-noise | By-design RBAC (vendored CNI operator); check has no allowlist granularity for pilot. |
| sensitive-host-mounts | 2 | excluded-as-noise | Vendored CNI by design, cilium-agent only. |
| no-rolling-update-strategy | 2 | excluded-as-noise | Single-replica single-node: rolling strategy moot. |
| restart-policy | 2 | excluded-as-noise | False positive on Deployments (empty restartPolicy is API-defaulted). |
| access-to-create-pods | 2 | excluded-as-noise | By-design RBAC (forgejo-runner spawns build pods; vendored cilium); no allowlist granularity. |
| liveness-port | 1 | excluded-as-noise | Vendored chart artifact (cilium-envoy probe/port naming), not our manifests. |
| readiness-port | 1 | excluded-as-noise | Same as above. |
| startup-port | 1 | excluded-as-noise | Same as above. |
| privileged-container | 1 | excluded-as-noise | Vendored CNI by design (cilium-agent eBPF/datapath). |
| drop-net-raw-capability | 1 | excluded-as-noise | Vendored CNI by design (cilium-agent needs NET_RAW). |
| latest-tag | 1 | **enabled-as-signal** | Real gap: openbao snapshotter uses `openbao:latest`. |
| schema-validation | 1 | **enabled-as-signal** | Real bug: ntfy Deployment nests `containers:`/`volumes:` under `spec:` instead of `spec.template.spec`. |

What stays enabled and why (42 findings, 7 checks): `no-read-only-root-fs`, `run-as-non-root`,
`no-liveness-probe`, `no-readiness-probe`, `default-service-account`, `latest-tag`, `schema-validation`.
Each fires on fixable hygiene in OUR manifests. Vendored cilium still contributes to
`run-as-non-root`/`no-read-only-root-fs` (CNI must run as root with writable fs by design) — that
residue needs object-level ignores (`ignore-check.kube-linter.io/*` annotations or chart-scoped
config) before any gating phase; it is documented, not excluded, so the signal stays visible.

Explicit follow-up list (real gaps NOT fixed here — pilot is report-only, manifests untouched):

1. `apps/observability/ntfy/base/deployment.yaml`: fix `containers:`/`volumes:` nesting under `spec.template.spec` (schema-validation); add dedicated ServiceAccount; add liveness/readiness probes.
2. `infrastructure/controllers/core/security/openbao/base/transit-deployment.yaml`: add liveness probe, dedicated ServiceAccount, runAsNonRoot/readOnlyRootFS.
3. `openbao-cronjob-scheduled-backup.yaml`: pin snapshotter image off `:latest`; dedicated ServiceAccount; runAsNonRoot/readOnlyRootFS.
4. `metrics-backup.yaml` (victoriametrics), `job-bucket-bootstrap.yaml` (rustfs): dedicated ServiceAccounts; runAsNonRoot/readOnlyRootFS.
5. Gating phase prerequisites: object-level ignores for vendored cilium residue (runAsNonRoot/readOnlyRootFS) and batch-job probe findings; re-evaluate RBAC checks (`access-to-secrets`, `access-to-create-pods`) with allowlist granularity; decide `read-secret-from-env-var` vs repo secret-via-env convention (ADR-level).

GO/NO-GO signal-quality statement for a later gating phase: CONDITIONAL GO as report-only signal —
curation removed 96.6% noise and the remaining 42 findings are actionable and attributable (5 own
files + known vendored residue). NO-GO for gating today: vendored cilium residue and
probe-inapplicable batch findings would fail any gate without object-level ignores, which are
explicitly out of pilot scope.
