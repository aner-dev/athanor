# Workload conformance plan — Komga reader (RO comics/manga)

- **Feature:** `odd/tasks/manga-comics-reader.md`
- **Engine / pinned version:** Komga `gotson/komga:1.30.1` + digest
  `sha256:d43bb3...c7212` (`apps/media/komga/base/helm-release.yaml`)
- **Lane:** `disposable-full` (k3d `feat-manga-comics-reader`, 2026-11-16, evidence
  `/tmp/komga-k3d-lane2.log`) + `live` post-merge (Gateway listener + DNS + S3 are
  main-only/prod-only state the lane cannot prove)
- **Intake:** deployment-intent block absent; research chain in
  `docs/research/manga-comics-lane.md` + Q2 tagging/indexers verdict (feature doc L3)
- **Phase:** `T0 skeleton` — 2026-11-16 (written post-exec: no skeleton existed at
  exec; exec evidence lives in the lane log cited above)

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | `apps/media/komga/base/README.md` + `helm-release.yaml` (repo-local) | L2 | 2026-11-16 | heap default, scan-per-library, `/` probe, digest pin |
| F2 | gotson/komga upstream releases + docs (libraries/scan/API) [! not fetched this session] | L2 | pending | engine behavior + failure modes for assertions |
| F3 | upstream tests/CI for the pinned version [! not fetched this session] | L2 | pending | which assertions upstream already holds |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| health / readiness endpoint (`GET /` 2xx/3xx) | unknown | F2 |
| authenticated status/version endpoint (Spring actuator, role-gated) | unknown | F2 |
| self-hosted API schema (REST; Komelia uses it) | unknown | F2 |
| structured logs + settable level | unknown | F2 |
| data model reachable over the API (libraries/series/books) | unknown | F2 |
| observable scan/reload trigger (per-library scan) | unknown | F2 |
| upstream test suite asserting the same thing | unknown | F3 |

## 3. Decoupling check

- **Fix locus of every future assertion:** application configuration, data or
  docs — never the `k8s-envelope`.
- **Envelope probes this plan is not repeating:** P1–P7
  (`scripts/check-testing-contract.sh`): render, schema, taxonomy, payload
  contract, CNP static gate.
- **Confirmed:** no assertion will be placed here that belongs to P1–P7.

## 4. Assertions

_none yet (T0 skeleton). Full-plan rows (W#) need F2–F3 fetch + a lane that can
reach the app: `disposable-full` with Flux reconcile of the slice branch, or
`live` post-merge for the Gateway route._

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` (T0 skeleton, no assertions run) |
| Assertions | 0 passed / 0 failed / 0 not-run |
| Unverifiable surfaces | all of §2 (pending F2–F3) |
| Blocked assertions | none authored yet |
| Envelope verdict (not this plan's) | `scripts/check-testing-contract.sh` → `INCOMPLETE` (4 probes need a cluster; no live lane this session) |
| Pre-PR phase | `unverifiable + INCOMPLETE` → **INCOMPLETE, not a pass** |

> Next: scoped fetch (F2–F3 via `scripts/fetch.sh` per fetch-strategy) → post-exec
> full plan → re-measure assertions against `disposable-full` (Flux-reconciled) or
> `live` post-merge. The k3d CNP gate (`preflight validate-cnp` EXIT 0,
> 2026-11-16) already holds and is independent of this plan.
