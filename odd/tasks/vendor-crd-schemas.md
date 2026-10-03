# Feature: Vendor CRD schemas for hermetic kubeconform (phase 2)

**Route:** direct inline (sequential; user approved "dale"; multi-agent session rejected — delegation unavailable in this runtime + work is strictly sequential fetch→wire→validate).
**Authorized by:** user 2026-10-03.
**Design (approved + refined):** repo `schemas/` mirroring datree layout (`<group>/<kind>_<version>.json`, kind lowercased) so kubeconform template resolves unchanged; fetch set extracted empirically from rendered manifests (not just the 25 known); NEW `scripts/vendor-crd-schemas.sh` (committed refresh tool); script order becomes default → local → remote-datree fallback (fallback retained deliberately until cache-mtime observation proves zero remote hits — correctness first); VMProbe/VMSingle stay skipped; editor flow untouched.
**Baseline:** partial only — script timed out at 5min (18 dirs, 0 FAIL), which itself proves the pain.
**TDD:** n/a. Checks: baseline validation log before, validation log after (PASS/FAIL/SKIP identical or better), `mise tasks` n/a, `git status`.
**Delivery strategy:** `single-pr` — 1 commit (25 generated JSONs + script flag = one hermetic-validation unit).
**Scope constraint:** sequential inline. No editor changes. No version bumps of tools. AGENTS.md/opencode.json untouched.

## V5 — Redesign: single kubeconform invocation over concatenated bundle (user-proposed deepseek script, fixed)

Mandatory fixes to the pasted script: (1) same `"${@:-a b c}"` ROOTS collapse bug — fixed as before; (2) missing `---` separators between appended builds = invalid multi-doc stream (false FAILs) — prepend separator before each overlay except first; (3) single invocation loses per-overlay FAIL attribution — two-phase: on bundle FAIL, rerun per-dir (cache-warm, fast) to name culprits. Kept: trap cleanup, local-first order. Extra: `for+$(find)` word-splitting → `-print0` loop (no space-path regression).

- [x] V1 — Baseline partial (5min timeout, 18 dirs, 0 FAIL) — timeout itself proves the pain.
- [x] V2 — Bulk fetch (eaa196d): 31 schemas, datree layout, python extraction (yq eval-all aggregates across docs — documented in script).
- [x] V3 — Script order default → local → remote fallback (deliberate until cache-mtime proves zero remote hits).
- [x] V4 — Subset validation green (6 PASS, 0 FAIL, forgejo/blocky; linkding skips are layer-2's job). Full loop still slow — bottleneck is per-overlay kustomize×2 + per-dir kubeconform spawn, NOT schema fetch (zero cache writes in both runs). Redesign follow-up, out of scope.
