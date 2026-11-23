# harness-contract-lanes — exact env assertions and honest validation-lane fallback

Objective: turn two expensive lessons from the gost/miniflux migration into durable harness behavior: a k3d decision gate for environmental lane failure, and a reusable exact-env contract assertion library with a mutation-probe test. No product workload changes.

Status: Active. Date: 2026-11-23 (created).
Branch `refine/harness-contract-lanes` from `forgejo/main` (`73f5c6a43`). Delivery: skill body edit, shared shell assertion lib + self-test, one contract refactor, doctrine promotion. Test runner: `tests/scripts/test-contract-assert-lib.sh`, `tests/gost-v3-contract.sh`, `shellcheck`, scoped doc-links, `check-odd-plan`.
Lane: L2-L3 local

## Problem

The v3 migration session exposed two reusable gaps. First, `k3d:instant` could not start because the host has no delegated cgroup controllers; the correct fallback (disposable container plus explicit limitation) existed only in one feature doc. Second, a broad `grep -F` assertion for `NO_PROXY` was false-green because the value appeared twice; the fix was a per-key exact assertion plus a mutation probe, again trapped in one feature doc. A verifier NO-GO had to catch both. This slice promotes them into the harness.

## Specs

- **S1** User request, verbatim: `"esos 2 candidatos me parecen buena idea, analizalos de nuevo mas deeply, y planeá esa integracion y extension del harness y ejecutá"`. The two candidates are the k3d fallback gate and the exact-env assertion pattern; both must be planned and executed here.
- **S2** `k3d-local-dev` must gain a Decision Gate row: when a prescribed k3d lane cannot start for an environmental reason (no delegated cgroup controllers or equivalent host prerequisite), do not report the lane as green. A disposable container proof is acceptable only when the tracker/handoff records the failed lane, the substituted mechanism, the exact evidence and the reduced coverage. Body-only edit: do not change frontmatter name/description/path, so the disk skill registry needs no byte change.
- **S3** Create `tests/scripts/lib/contract-assert.sh` with counters and `assert_has`, `assert_absent`, `assert_env_value` and `assert_summary`. `assert_env_value` must index by env key, compare the exact trimmed value line, and report the observed value on failure. Output format must remain compatible with current contract scripts (`PASS <label>`, `FAIL <label>`, `<name>: N assertions, M FAIL`).
- **S4** Add `tests/scripts/test-contract-assert-lib.sh` as a RED/GREEN durable self-test. It must prove: exact match passes; a value present only in another env key does NOT pass; missing key fails; counters and summary are exact. Run it before the library exists to observe RED, then GREEN after implementation.
- **S5** Refactor `tests/gost-v3-contract.sh` to source the shared library and remove its local duplicates. Preserve the existing 57 assertions, labels, section output and exit behavior. Re-run with a temporary mutation of only uppercase `NO_PROXY` and require exactly one targeted FAIL. No git-history read, cluster access or secret material in the contract.
- **S6** Promote the two expensive lessons into `docs/meta/agentic-learning.md` Doctrine as new numbered rules: exact env assertions need key-indexing plus mutation probes; unavailable lanes need honest fallback records. Keep the journal raw. No new skill and no registry refresh.
- **S7** No product manifests, CNP, live cluster, secret, Tor/cluster-wide change or published PR merge from this lane. Push and PR are reviewable delivery; merge needs fresh review and the operator token.

## Tasks

- T1 [x] S1,S2 — Edit the k3d skill body with the fallback Decision Gate row and one Instant-lane sentence; confirm frontmatter untouched and body within style budget. Route: inline. Evidence: L5, handoff.
- T2 [x] S3,S4 — RED self-test for the assertion library, then implement `tests/scripts/lib/contract-assert.sh` and make it GREEN. Route: inline. Evidence: L6, handoff.
- T3 [x] S5 — Refactor `tests/gost-v3-contract.sh` onto the library, preserving output and 57/0; mutation probe must fail exactly one assertion. Route: inline. Evidence: L7, handoff.
- T4 [x] S6 — Append the two doctrine rules to `docs/meta/agentic-learning.md`. Route: inline. Evidence: L8, handoff.
- T5 [ ] S1-S7 — Run all scoped checks, handoff, commit, push and open the PR. Route: inline. Fresh review and merge remain human-token gated.

## Log

- L1 (user, verbatim, 2026-11-23): `"esos 2 candidatos me parecen buena idea, analizalos de nuevo mas deeply, y planeá esa integracion y extension del harness y ejecutá"`.
- L2 (evidence, 2026-11-23): `docs/meta/agentic-learning.md` was loaded as doctrine and `meta/agentic-learning` was searched before planning; Engram id `2362` already journaled the three close-out lessons. `.agents/skills/k3d-local-dev/SKILL.md` has its Decision Gates table at `:42-55`, Instant lane at `:57-63` and Output Contract at `:83`. No repo-local style guide exists; the installed skill's bundled LLM-first guide requires frontmatter/Activation/Hard Rules/Decision Gates/Execution/Output/References and a 180–450 token body target (1000 hard max). Body-only edits do not change the disk skill registry.
- L3 (evidence, 2026-11-23): `tests/gost-v3-contract.sh` currently defines `pass`/`fail`/`assert_has`/`assert_absent`/`assert_env_value` locally at `:43-74` and runs 57 assertions. No shared assertion lib exists; `tests/secrets/lib.sh` is domain-specific. `mise/tasks/testing/contract` and `pr-gate.yaml` use fixed probe lists, so `tests/scripts/lib/` is not auto-discovered as a test.
- L4 (decision, 2026-11-23): keep the fallback rule in `k3d-local-dev` as a decision gate, not a new skill; keep the assertion helper under `tests/scripts/lib/`, not `scripts/lib/`, because it is test-only. Doctrine gets two rules because each lesson was expensive and therefore eligible under the loop's promotion bar. Registry stays byte-identical.
- L5 (skill evidence, 2026-11-23): `.agents/skills/k3d-local-dev/SKILL.md` gained one Decision Gates row for environmental lane failure and one Instant-lane sentence requiring failed-lane/substitute/coverage records. `git diff` on the skill shows only the two added lines; frontmatter keys are byte-identical, so no registry refresh. Handoff: `odd/harness-contract-lanes/handoff/plan.md` (T1).
- L6 (RED → GREEN, 2026-11-23): `bash tests/scripts/test-contract-assert-lib.sh` before the library exited 1 with `FAIL assertion library missing`. After `tests/scripts/lib/contract-assert.sh`, the same test exits 0 with `contract-assert lib self-test: PASS`, including a case where a value appears only under another env key and is rejected, and an exact summary check. `shellcheck -x` on library/self-test/contract is clean. Handoff: `odd/harness-contract-lanes/handoff/plan.md` (T2).
- L7 (contract refactor, 2026-11-23): `tests/gost-v3-contract.sh` now sources the shared library and no longer defines `TOTAL`/`FAILURES`/`pass`/`fail`/`assert_*` locally. `bash tests/gost-v3-contract.sh` → `gost-v3 contract: 57 assertions, 0 FAIL`, exit 0. Scratch mutation of only uppercase `NO_PROXY` → `FAIL miniflux uppercase NO_PROXY keeps OIDC bypass (got value: "localhost")`, `57 assertions, 1 FAIL`, exit 1. Handoff: `odd/harness-contract-lanes/handoff/plan.md` (T3).
- L8 (doctrine + scoped checks, 2026-11-23): `docs/meta/agentic-learning.md` Doctrine rules 8 and 9 promote exact key-indexed assertions with mutation probes and honest fallback records for unavailable lanes. Scoped checks all exit 0: `scripts/check-doc-links.sh docs/meta/agentic-learning.md odd/tasks/harness-contract-lanes.md .agents/skills/k3d-local-dev/SKILL.md` → `3 file(s) scanned | findings 0 | baseline 0 | NEW 0 | stale 0`; `scripts/check-odd-plan.sh odd/tasks/harness-contract-lanes.md` → `PASS 1 | FAIL 0`; `git diff --check` clean. Handoff: `odd/harness-contract-lanes/handoff/plan.md` (T4).
