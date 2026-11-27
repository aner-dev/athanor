# Handoff T6 (partial) — workload testing plan

Date: 2026-11-20. Route: inline parent + one bounded writer for the new plan file; lane `disposable-full`.

## What landed

- `odd/geo-search-closeout/testing-plan.md`: `post-exec full` plan with fetch log F1–F10,
  testable-surface census, decoupling check, assertions W1–W8 and an honest verdict.
  W1–W5 pin the three shipped guards plus ADR/ODD structural checks; W6–W7 are the
  k3d disposable-full browser moment (Firefox ACAO headers, MapLibre alternates);
  W8 is the post-merge live Flux reconciliation moment.
- Workload verdict is `unverifiable` with 3 not-run rows; plan-shape gate is `FILLED`.
  No cluster, browser, kubeconfig or secret was touched.

## Evidence

`mise run testing:workload -- odd/geo-search-closeout/testing-plan.md` → exit 0,
`check-workload-plan: PASS 1 | FAIL 0 | INCOMPLETE 0`, `verdict: FILLED`.

Repo-wide `mise run testing:workload` still reports INCOMPLETE because the
pre-existing `odd/manga-comics-reader/testing-plan.md` is a T0 skeleton; that is
outside this lane and is recorded as a gap, not silently repaired.

## Gap

No T0 skeleton was committed before execution in this lane; the plan was
reconstructed from feature-doc L1–L11 and handoffs T1–T5. The envelope half
(`CONFORMANCE_CLUSTER=none` → 5 SKIPs) still needs the k3d disposable-full run,
and W8 remains post-merge only.
