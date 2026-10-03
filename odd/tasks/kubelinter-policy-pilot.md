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
