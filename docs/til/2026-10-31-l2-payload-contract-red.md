# TIL: a red L2 render gate can be a secrets-audit failure, not kustomize

**Date:** 2026-10-31 · **Track:** ci-gates-fix (follows #238, fixed by #245)

## What happened

Every PR in the repo failed the `L2 render (GATE)` job while local
`scripts/validate-kustomize.sh` was green (PASS 166 / FAIL 0). The instinct
was environment drift (vendored checkout, missing python3, mise versions).
The CI log said otherwise: L2 died after 21s — never reaching the kustomize
walk — at step `Payload contract` with `audit: 5 error(s), 2 warning(s)`.
Five tree violations at base, no author at fault: velero target naming +
a missing key, and a stale longhorn compat ExternalSecret (3 errors alone).

## Surprise

Three facts about the audit model (`mise/tasks/cluster/bao-audit`), all
measured the same session:

1. **The render job has 4 steps and kustomize is only step 3.**
   `Payload contract` is step 4, and "L2 fails" sent everyone to stare at
   overlays while kustomize was green on both sides. A 21s death means
   setup/classification, never the walk — read the failing *step* first.
2. **`keys[]` is built from `spec.data[]` only (bao-audit:327).**
   `template.data` keys are invisible to the audit, so a template-only key
   (`cloud`, rendered from s3 properties, documented as "not stored") can
   never satisfy `target.keys`. The fix was contract-side (drop the derived
   key), and no manifest reshuffle could have passed it.
3. **Error ids use `namespace/target`, and one delete kills three errors.**
   The compat ES produced `target-name` + `naming-vocabulary` + its target's
   `unknown-manifest` all at once. But it used `creationPolicy: Owner`,
   which garbage-collects the live Secret on delete — so the delete waited
   on live proof that nothing consumes it (HelmRelease Ready, live value
   `longhorn-secrets`, both Secrets 47h old).

## Rule

When L2 goes red repo-wide, pull the failing step's tail (`ci-logs.sh`),
reproduce with `bao-audit` locally, fix manifests, and hand the human a
contract proposal (the contract file is agent-edit-blocked) — then re-audit
to 0 errors before pushing. Never "fix" kustomize for an audit failure.

See also: `odd/tasks/ci-gates-fix.md` (specs S1–S2, evidence), PRs
#238 (merged without the fix — push raced the merge) and #245 (the fix).
