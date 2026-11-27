# Handoff — harness-contract-lanes

Spec: `odd/tasks/harness-contract-lanes.md`, T1–T5, S1–S7. Read the tracker until `## Log`.

## Coverage

| Task | Specs | Outcome |
|---|---|---|
| T1 | S1,S2 | k3d skill body gained a fallback Decision Gate row and one Instant-lane sentence; frontmatter byte-identical to base |
| T2 | S3,S4 | Shared assertion library plus durable self-test; RED before library, GREEN after |
| T3 | S5 | gost-v3 contract sourced the shared library with unchanged 57/0 output and one-target mutation behavior |
| T4 | S6 | Two expensive lessons promoted into Doctrine as rules 8 and 9 |
| T5 | S1-S7 | Scoped checks green; handoff and commit pending parent delivery |

## Evidence

- **T1:** `git diff -- .agents/skills/k3d-local-dev/SKILL.md` contains only two added lines: the Decision Gate row and the Instant-lane environmental-failure bullet. Frontmatter keys are unchanged: a diff scan for added/removed name, description, license or metadata lines produced no output. No disk registry byte change is needed because name, description and path did not change.
- **T2:** before the library existed, `bash tests/scripts/test-contract-assert-lib.sh` exited 1 with `FAIL assertion library missing`. After adding `tests/scripts/lib/contract-assert.sh`, the self-test reports `PASS exact match`, `PASS value under another key cannot pass`, `PASS missing key reports missing`, `PASS summary exact` and `contract-assert lib self-test: PASS` (exit 0). `shellcheck -x` on library, self-test and refactored contract is clean.
- **T3:** `bash tests/gost-v3-contract.sh` → `gost-v3 contract: 57 assertions, 0 FAIL` after removing local counter/helper definitions and sourcing the library. Mutation scratch with only uppercase `NO_PROXY` changed → `FAIL miniflux uppercase NO_PROXY keeps OIDC bypass (got value: "localhost")`, `57 assertions, 1 FAIL`, exit 1. The shared helper is under `tests/scripts/lib/`, which fixed probe lists and CI pathspecs do not auto-discover as a test.
- **Fresh-review hardening:** verifier NO-GO found the self-test could not catch a broad-grep mutant and that prefixed keys matched without a boundary. Fixed by moving `localhost` under `OTHER_KEY`, adding a `NO_PROXY_EXTRA` case and anchoring the awk key match. Recheck GO: broad-grep mutant fails 3 checks (exit 1), prefix case passes, self-test 12 PASS, shellcheck -x clean, gost contract 57/0.
- **T4:** `docs/meta/agentic-learning.md` Doctrine now has rule 8 (exact assertions must index by key and survive mutation) and rule 9 (an unavailable lane is not a green lane), both promoted from the 2026-11-23 expensive lessons already journaled in Engram id `2362`.
- **T5:** `scripts/check-doc-links.sh` on doctrine/tracker/skill → `3 file(s) scanned | findings 0 | baseline 0 | NEW 0 | stale 0`; `scripts/check-odd-plan.sh odd/tasks/harness-contract-lanes.md` → `PASS 1 | FAIL 0`; `git diff --check` clean. Two dead path references in the tracker were rewritten as prose so doc-links stays green.

## T5 closeout

- PR #849 merged at `1155cecfe05b0f4600bc309738f58c9fd6e9290b`; 16/16 checks green; head `d8a97c63` proven ancestor; source branch deleted remotely.
- Post-merge checks on merged main: self-test PASS, gost contract 57/0, `shellcheck -x` clean, doc-links 0 findings, `check-odd-plan` PASS 1/0.

## Boundary

No product manifests, CNP, live cluster, secret, Tor/cluster-wide change, registry refresh or new skill. Tracker is Closed and all extensions are on `forgejo/main`.
