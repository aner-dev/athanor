# ODD: kubeconform-file-input — stop the L2+L3 stdin flake

Status: Active (Date: 2026-11-21)
Branch `fix/kubeconform-file-input` (worktree `homelab.fix-kubeconform-file-input`)
Lane: L2-L3 local (validator + structural check; CI proves the gate)
Base: forgejo/main a9b4c15f9fea0ac007b415544d819fdf9f1dafd6
TDD: on (reproduce stdin failure, then prove file input is stable)
Delegation: inline parent
Risk: item 5 (CI/delivery environment) — one-line validator change with a structural regression check

Header: replace kubeconform's stdin invocation in `validate-render-once.sh` with a file argument, eliminating the nondeterministic YAML parse errors that have blocked PR #787 and previously #781/#783.

## Specs

- **S1:** "stdin - ConfigMap jellyfin-plugin-seed failed validation: error unmarshalling resource: error converting YAML to JSON: yaml: line 553: did not find expected key"
- **S2:** "stdin - ConfigMap jellyfin-plugin-seed is invalid: problem validating schema. Check JSON formatting: jsonschema validation failed with 'https://raw.githubusercontent.com/yannh/kubernetes-json-schema/master/master-standalone-strict/configmap-v1.json#' - at '/data/versions': got array, want null or string"
- **S3:** "FAIL overlays: 0 | PASS overlays: 274 | SKIP (build): 1 | SKIP (empty): 3"
- **S4:** User selection 2026-11-21: "Investigar el GATE" — authorized a separate lane to capture the runner's exact bundle and fix the real root cause.

## Tasks

- [x] T1 Add structural regression check asserting validator passes the bundle as a file argument (S1-S3) Route: inline + test Commit: this round (tests/scripts/test-validate-render-once-input.sh)
- [x] T2 Change `kubeconform ... < "$BUNDLE"` to `kubeconform ... "$BUNDLE"` with rationale comment (S1-S3) Route: inline Commit: this round (scripts/validate-render-once.sh)
- [ ] T3 Prove stability: 10 consecutive full gates green + file/stdin differential on captured bundle (S1-S3) Route: inline Commit: running (job-10)
- [ ] T4 Signed commit, push, PR with evidence, CI green and merge (S4) Route: inline + gt CLI Commit: pending
- [ ] T5 Rerun PR #787 failed job on the advanced base and merge it (S4) Route: inline + gt CLI Commit: pending

## Log

- L1: PR #787 run 1334 failed twice identically on `jellyfin-plugin-seed` YAML/schema messages (lines 822 and 553, then 285/639/202/511/654 in local reproductions). MAX_FIX_ATTEMPTS=2 was reached; no third rerun and no merge with red GATE.
- L2: Diagnostic lane `fix/render-gate-diagnostics` instrumented `validate-render-once.sh` to copy the failing bundle to `/tmp/render-gate-failed-bundle.yaml` and print redacted context. The bundle is valid: extracted documents pass kubeconform individually.
- L3: Differential on the **same** bundle with the validator's exact flags and an existing cache dir: file argument passed 6/6; stdin failed 4/6 with shifting line numbers and shifting attributed resources. Root cause is kubeconform 0.8.0's large multi-document stdin stream handling, not any manifest in the repo.
- L4: The earlier Jellyfin seed reflow (PR #783) was a plausible hardening but did not eliminate the flake; this fix targets the actual transport boundary. No `--admin` bypass and no rerun of #787 are allowed before this fix lands.
- L5: T1/T2 evidence. Structural test failed RED before the change (`bundle is not passed as a file argument`) and passed GREEN after. `bash -n` and `git diff --check` rc 0. The validator now passes `$BUNDLE` as a file argument with a comment naming the kubeconform stdin issue.
- L6: First stability loop (job-10) was 10/10 rc 0 but a verifier caught a BLOCKER: `mktemp` produced an extensionless bundle path, and kubeconform 0.8.0 silently validates **zero** positional files without `.yaml`/`.json` suffix. Controlled proof: identical invalid ConfigMap reported `Invalid: 1` at `invalid.yaml` and `Valid: 0` at an extensionless path. Fixed by creating the bundle with a `.yaml` template and upgrading the regression test to assert a non-vacuous gate: a valid one-resource overlay must report `Valid: [1-9]`, and an invalid ConfigMap must report `Invalid: 1` and rc 1. Test passes. Second loop (job-11) requires both rc 0 and a non-zero `Valid:` count on every gate.
