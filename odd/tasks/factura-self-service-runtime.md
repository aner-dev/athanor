# Factura E self-service runtime (ADR-144)
Status: Active. Date: 2026-11-24 (last Status change).
Branch `feat/factura-self-service-gate` based on `forgejo/main`.
Lane: L2-L3 local (scripts, skills and tests; no ARCA call, credential or live emission).
Risk: item 1 (irreversible fiscal emission; ADR-144 keeps the act human-owned)

## Specs

- **S1** "ejecutá adr-144 y fijate que no haya conflictos con demas worktrees"
- **S2** ADR-144 default is self-service `CANDIDATE_ONLY` preparation; paid contador escalates licensed acts and event triggers.
- **S3** The agent never calls `FEXAuthorize`, never signs, never submits or files; the human issues the Factura E and captures CAE.
- **S4** Port only artifacts compatible with ADR-144; do not port the old homologation/emission client, ADR-134 duplicate, or finance INDEX wholesale.

## Tasks

- T1 (S1,S4) — Reconcile worktree state and port the ADR-144-compatible harness: `accountant-calc`, `accountant-ledger`, `accountant-due-check`, `factura-e` draft/archive path and their tests. Route: writer worker. Status: done. Commit: pending.
- T2 (S2,S3,S4) — Port `contaduria-router`, patch `economia-contador` to ADR-144 (human emission, no homologation call, contador escalation), and update trackers/research supersession notes. Route: writer worker. Status: done. Commit: pending.
- T3 (S1-S4) — Run focused shell tests, check-odd-plan, check-adr, check-doc-links, diff-check and base integrity. Route: parent inline. Status: done. Commit: pending.
- T4 (S1-S4) — Independent verifier for Risk item 1, PR, CI and merge. Route: parent inline. Status: in progress. Commit: pending.

## Log

- L1 (user, verbatim, 2026-11-24): "ok, que sigue? o terminamos todo, ejecutá adr-144 y fijate que no haya conflictos con demas worktrees"
- L2 (execution evidence, 2026-11-24): ported only ADR-144-compatible artifacts: accountant calc/ledger/due-check, factura-e draft/archive with refusal guard, their four test suites, finance due-check task, contaduria-router skill and economia-contador ADR-144 patch. Excluded ADR-134 duplicate, WSFEX homologation client and ARCA credential task. Tests: accountant-calc 328/328, ledger 78/78, due-check 146/146, factura-e 107/107 (659 assertions total). `bash -n` PASS for all nine files. Checks: check-odd-plan PASS, check-adr PASS 7/7 over 143 files/141 rows, check-vocabulary PASS, scoped doc-links PASS, diff-check PASS. Scoped worktree status showed only this lane modified the ported paths; no network/credential calls and the only emission-token matches are refusal guards/prohibitions.
- L3 (verification, 2026-11-24): independent verifier GO for Risk item 1. Reproduced 328/78/146/107 test counts, bash -n, check-odd-plan PASS, check-adr PASS 7/7 over 143 files/141 rows, check-vocabulary PASS, scoped doc-links PASS, diff-check PASS and base-integrity PASS. Confirmed no other worktree modifies the 14 ported paths, no network/credential calls, and every emission token is inside a refusal guard or prohibition. Advisory only: `scripts/factura-e.sh` flat-JSON reader assumes one field per line; behavior is byte-identical to the source worktree and outside this slice.
