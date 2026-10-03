# ODD Pilot: server-side diff as L6 (report-only, NEVER applies)

**Route:** gentle-orchestrator in a dedicated worktree (branch `feat/validation-server-diff`, base = current HEAD at launch).
**Authorized by:** user 2026-10-03 (testing-and-validation canon sequencing).
**TDD:** disabled (shell harness). Verification = commands below, not tests.
**Delivery strategy:** `single-pr` — 2 work-unit commits (A harness, B baseline). Enforcement is explicitly OUT of scope (later phase).
**Scope constraint:** L6 only — diff/what-would-change reporting. No L1–L4 work, no admission controllers, no CI gating. AGENTS.md + opencode.json untouched.

## Why L6 differs from L1–L4

L1–L4 run WITHOUT a cluster (static, hermetic). L6 answers "what WOULD change
if Flux reconciled now" against the LIVE cluster (`flux diff` / server dry-run).
It needs kubeconfig, it never runs blind in CI, and it NEVER pipes to apply.

## Step 0 — verify preconditions (do NOT skip)

1. Cluster reachability from this machine: `kubectl cluster-info` (or equivalent).
   If unreachable: STOP, report blocked — L6 cannot pilot without a live target.
2. `flux` CLI present via mise (`flux2` pinned in `mise.toml`).
3. Record which kustomizations Flux currently manages (`flux get kustomizations`).

If (1) fails, STOP and report back instead of building the harness.

## A — report-only diff harness

1. `scripts/validate-server-diff.sh` following L2/L3 conventions (`set -euo pipefail`,
   `# L6:` header comment, per-kustomization reporting, read-only):
   - For each Flux kustomization: `flux diff kustomization <name>` (or server
     dry-run equivalent); collect output to a report.
   - ALWAYS exit 0 (report-only, mirrors policy-pilot discipline).
   - NEVER `apply`, NEVER `--dry-run=client` masquerading as server truth.
2. Commit: `chore(validation): add report-only server-diff harness`.

## B — baseline record

1. Run harness once against the current cluster; record the baseline diff
   inventory in this tracker (append `## Baseline`).
2. Classify: expected drift vs surprise. Surprises become follow-up work,
   NOT this pilot.
3. Commit: `chore(validation): record L6 baseline diff`.

## Acceptance criteria

- Harness runs green-exit-0 with kubeconfig present; fails LOUD (non-zero +
  clear message) without one — never silently empty.
- Nothing applied, nothing gated; report artifact exists.
- Gating on diff (CI fail on drift) explicitly NOT wired — later phase.
