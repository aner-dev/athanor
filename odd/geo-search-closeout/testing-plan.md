# Workload conformance plan — geo search / tiles viewer (geocode, suggest, routing UI)

- **Feature:** `odd/tasks/geo-search-closeout.md` (S1-S3; shipped work units T2-T5; this plan is T6's plan half)
- **Engine / pinned version:** the guard toolchain observed in this worktree on 2026-11-20 — `bash 5.3.20` (`bash --version`), `yq v4.52.2` (`yq --version`), `node v22.23.5` (`node --version`). These execute the pinned static guards; the served engines they describe (Nominatim 5.3.3 per feature-doc L2, Photon, Valhalla) are not probed from this lane.
- **Lane:** `disposable-full` — this lane's browser/cluster checks belong to a k3d disposable-full run before `pr create`; the real-cluster reconciliation is a separate post-merge `live` moment. Every row executed below is offline, read-only and local to this worktree.
- **Intake:** deployment-intent block absent; the evidence chain is `odd/tasks/geo-search-closeout.md` L1-L11 plus `odd/geo-search-closeout/handoff/t1-feature-doc.md` through `t5-adr-closeout.md` (the request is a broken search bar and a viewer feature gap, not a workload acquisition).
- **Phase:** `post-exec full` — 2026-11-20

> Honest note on the skeleton phase: no T0 skeleton was committed for this lane before exec, so the analysis below is reconstructed from the feature doc's L1-L10 and the five handoff envelopes, not retrofitted from a pre-existing skeleton. Fetch scope here is offline L2 only — the engine under test is this repo's static guard toolchain; no network fetch, no kubeconfig, no live cluster and no secret material were touched. Upstream Nominatim/Photon/Valhalla documentation was read earlier in the feature (feature doc L3/L5), not re-fetched in this plan slice.

## 1. Fetch log

Every assertion cites a row here. No row, no assertion.

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | `odd/tasks/geo-search-closeout.md` read through `## Log` | L2 | 2026-11-20 | S1-S3, the three shipped work units, the duplicate-ACAO cause (L2), the cache/probe merge constraint (L4), the Valhalla `alternates` decision (L3), the lane decision (L6) and the RED/GREEN results (L7-L10) |
| F2 | `docs/conventions/workload-conformance-standard.md` §1-§9 | L2 | 2026-11-20 | The two halves' fix-locus decoupling, the closed sets for census/class/lane, the mandatory `Fetch` column, and that an unproven surface is `unverifiable`, never an inferred green |
| F3 | `tests/conformance/workload-plan-TEMPLATE.md` | L2 | 2026-11-20 | The exact section and column shape used here, including the required verdict fields and the `Cannot prove` column |
| F4 | `scripts/check-workload-plan.sh` + `mise/tasks/testing/workload` | L2 | 2026-11-20 | The plan-side gate is `mise run testing:workload`: offline shape only, `FILLED` on exit 0, `INCOMPLETE` on exit 2; it cannot prove a command runs or an expected value is right |
| F5 | `tests/scripts/test-geo-cors-single-origin.sh` | L2 | 2026-11-20 | The geocode HTTPRoute must have exactly one ACAO under `set` pinned to the viewer origin, while suggest has none because Photon owns its own CORS header; backend refs stay nominatim:8080 and photon:2322 |
| F6 | `tests/scripts/test-tiles-viewer-cache-and-probe.sh` | L2 | 2026-11-20 | Mutable viewer assets use `Cache-Control "no-cache" always`, glyph ranges stay immutable, the in-page probe survives the merge, and Photon plus Nominatim search paths remain wired |
| F7 | `tests/scripts/test-tiles-route-alternatives.sh` | L2 | 2026-11-20 | The viewer asks Valhalla for `alternates: 2`, draws one layer per route with a colour palette and a fastest label, renders `maneuvers` text, bumps the cache-buster to `?v=typed-alts`, and keeps the probe/Photon/CORS-simple POST contracts |
| F8 | `scripts/check-adr.sh --base forgejo/main` and `scripts/check-odd-plan.sh` | L2 | 2026-11-20 | Read-only repo-level structural checks: ADR lifecycle/governance plus base collision against `forgejo/main`, and the ODD document's header/Specs/Tasks/Log shape |
| F9 | `odd/geo-search-closeout/handoff/t2-cors-single-origin.md`, `t3-cache-and-probe.md`, `t4-route-alternatives.md`, `t5-adr-closeout.md` | L2 | 2026-11-20 | The three guards each have a captured RED and GREEN; T5 records ADR-132 `Accepted` with `check-adr.sh` PASS 7/7, and the decisions each work unit preserved |
| F10 | `tests/conformance/README.md` | L2 | 2026-11-20 | P1-P7 are envelope-only (scrape, wiring, data sources, CNP, storage, backup, secrets); no HTTPRoute CORS header, viewer asset or route-render assertion belongs to that half |

Order: (1) engine docs for the pinned version, (2) upstream tests/CI, (3) documented failure modes, (4) testing best practices, (5) terminology anchor. Here all five are satisfied by the repo-local guard sources and the feature record (F1, F5-F9): the "engine docs" are the guards' own header comments and assertion bodies for this exact toolchain, and the "upstream test suite" is the repo's own shipped guards. Frames 4-5 (F2-F3, F10) shape the plan; they are not proof that the deployment works. Caller: `scripts/fetch.sh search|scrape` was not needed — no network layer was reachable or required.

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| health / readiness endpoint | absent | F5, F6, F7 — all three guards are static by design (`no cluster, no kubeconfig, no browser`); Nominatim and Valhalla `/status` appear only as viewer probe strings, not as a response read from this lane |
| authenticated status or version endpoint | absent | F5, F6, F7 — no authenticated HTTP GET is issued and no credential path is in scope; no secret names or values appear in any assertion |
| self-hosted API schema or docs surface | absent | F1 — L3 cites Valhalla's OpenAPI as upstream evidence for `alternates`, but no served schema is queried here |
| structured logs and a settable level | absent | F5, F6, F7 — the guards read source text and print their own `ok:`/`FAIL:` lines; they never read an engine's structured log field |
| data model reachable over the API | absent | F7 — `alternates[].trip` and `legs[0].maneuvers` are asserted as viewer source strings, not through a live Valhalla response |
| documented config-reload or scan trigger with observable effect | absent | F6, F7 — `/app.js?v=typed-alts` is the reload trigger in source; its observable effect is a browser cache decision, which this offline lane cannot see |
| upstream test suite asserting the same thing | present | F5, F6, F7 — the three shipped deterministic guards execute from the repo root and expose exact `PASS:`/`FAIL:` strings and exit codes; W1-W3 use that surface |

## 3. Decoupling check

- **Fix locus of every assertion below:** application-facing configuration and docs — a gateway response-header modifier, the tiles nginx/viewer ConfigMap payloads, the ADR corpus and the ODD document. None is fixed by editing a chart value, CNP, PVC/StorageClass, scrape shape, `ExternalSecret` or backup lane.
- **Envelope probes this plan is not repeating:** P1/P2 (scrape labels and wiring) hold the observability inventory; P3 (data sources) holds live series arrival; P4 (CNP connectivity) holds the Cilium-selector and policy checks; P5 (storage) holds PVC bind/write/readback; P6 (backup) holds backup freshness; P7 (secrets) holds contract/projection shape. This plan asserts none of them.
- **Confirmed:** no assertion here appears in P1-P7, and P1-P7 contain nothing this plan claims to prove. A red W1 would be fixed in the geocode/suggest HTTPRoute's header contract (the application's CORS response), not in a conformance probe.

## 4. Assertions

Class note: the closed set has no offline-static value. `lane-mutation` is used for the declared, idempotent, self-reverting local script executions W1-W5 — none touches canonical data, a kubeconfig or the live cluster. The browser and cluster moments are `human-attest` and stay `not-run` here.

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Does the geocode route emit one ACAO and leave Photon to own suggest's CORS? | `bash tests/scripts/test-geo-cors-single-origin.sh` | exit 0; `ok: geocode ACAO is a single 'set' to the viewer origin; backend and CORS methods intact`, `ok: suggest HTTPRoute has no ACAO modifier; Photon owns its CORS header`, and `PASS: one ACAO per origin, set on geocode and owned by Photon on suggest` | lane-mutation | disposable-full | F1,F5,F9 | Cannot prove here: the actual fetch response headers Firefox receives on the geocode `/search` request (two ACAO values are still possible if Nominatim's runtime env differs from the declared source); that is the k3d disposable-full browser moment below, never a PASS in this plan |
| W2 | Do mutable viewer assets revalidate while glyphs stay immutable, with the probe and both search paths intact? | `bash tests/scripts/test-tiles-viewer-cache-and-probe.sh` | exit 0; `ok: app.js, index.html and / revalidate instead of blind browser reuse`, `ok: probe is present and Photon and Nominatim search survived the merge`, and `PASS: mutable assets revalidate, probe exists, Photon and Nominatim intact` | lane-mutation | disposable-full | F1,F6,F9 | Cannot prove here: served `Cache-Control` bytes, a clicked probe, or Flux reconciliation of the tiles nginx and viewer ConfigMaps on the real cluster; the first two are the disposable-full browser moment, the last is the post-merge live moment |
| W3 | Does the viewer request two Valhalla alternates, draw them and show maneuvers without losing the earlier contracts? | `bash tests/scripts/test-tiles-route-alternatives.sh` | exit 0; `ok: alternates are requested, drawn and summarized; maneuvers render` and `PASS: Valhalla alternates and turn-by-turn are exposed in the viewer` | lane-mutation | disposable-full | F1,F7,F9 | Cannot prove here: rendered alternate lines in MapLibre or a real Valhalla `alternates[]` payload — those need the disposable-full browser/routing moment, never a PASS here |
| W4 | Is the ADR corpus consistent with its index and the base branch after T5? | `bash scripts/check-adr.sh --base forgejo/main` | exit 0; `PASS: all 7 checks hold over 130 ADR files (128 INDEX rows verified; NNN collisions checked against forgejo/main)` with checks 1-7 each `OK` | lane-mutation | disposable-full | F8,F9 | Cannot prove here: that the docs describe the running system; this is a structural check over files and the `forgejo/main` ref only |
| W5 | Is the ODD feature document still closeout-shaped? | `bash scripts/check-odd-plan.sh odd/tasks/geo-search-closeout.md` | exit 0; `PASS odd/tasks/geo-search-closeout.md` and `check-odd-plan: PASS 1 \| FAIL 0` | lane-mutation | disposable-full | F8 | Cannot prove here: that T6 is actually complete or that its Log entries are true; the checker validates document shape only |
| W6 | Does Firefox accept the geocode search response with a single ACAO? | `human: in the k3d disposable-full lane, open the viewer in Firefox, submit a city query in the search bar, and read the Network panel's geocode /search response headers` | exactly one `Access-Control-Allow-Origin: https://tiles.athanor.local`, no `NetworkError` in the console, and at least one result row rendered | human-attest | disposable-full | F1,F5 | Cannot prove here: no browser and no served response exist in this offline lane; not-run until the disposable-full moment, and never claimed as PASS by W1 |
| W7 | Do the alternate routes and maneuvers actually render in MapLibre? | `human: in the k3d disposable-full lane, set A and B, invoke the route button, and compare the drawn lines and the route-steps region` | primary plus two alternate lines in distinct colours, the primary labelled fastest, and at least one instruction string under route-steps | human-attest | disposable-full | F1,F7 | Cannot prove here: no browser or live Valhalla response here; not-run until the disposable-full moment, and never claimed as PASS by W3 |
| W8 | Does Flux reconcile the changed ConfigMaps and HTTPRoute on the real cluster? | `human: after fresh review and the human merge token, observe Flux reconciliation of the tiles viewer/nginx ConfigMaps and the geocode/suggest HTTPRoutes on the live cluster, single-writer` | Flux reports the objects ready and synced, and the rolled-out viewer serves the `?v=typed-alts` asset; no manual apply used | human-attest | live | F1,F6,F10 | Cannot prove here: this lane has no kubeconfig and must not touch the live cluster; this is the post-merge third moment, not-run and never a PASS in this plan |

### Cannot prove here

1. **Actual fetch response headers in Firefox** (W6): W1 only reads the HTTPRoute source; the browser's view of the ACAO value is the k3d disposable-full moment before PR.
2. **Rendered alternate lines in MapLibre** (W7): W3 only reads renderer source; line colours, count and maneuver text are the same disposable-full browser moment.
3. **Flux reconciliation of the changed ConfigMaps/HTTPRoute on the real cluster** (W8): the post-merge `live` third moment after fresh review and the human token; this plan never claims it as PASS and performs no cluster access.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Assertions | 5 passed / 0 failed / 3 not-run (W1-W5 executed 2026-11-20 in this worktree; W6-W8 are the two declared later moments) |
| Unverifiable surfaces | Firefox response headers (W6), MapLibre alternate rendering (W7), real-cluster Flux reconciliation of the ConfigMaps and HTTPRoutes (W8); the k3d disposable-full lane covers W6-W7 before PR, and the post-merge live third moment covers W8 |
| Blocked assertions | W6 and W7 need the k3d disposable-full lane with a browser; W8 needs the post-merge live, single-writer moment — none is claimed as PASS here |
| Envelope verdict (not this plan's) | `scripts/check-testing-contract.sh` → not re-run in this plan-only slice, no live lane declared here; the parent's pre-PR pair owns that verdict and no green is inherited |
| Pre-PR phase | plan shape `FILLED` via `mise run testing:workload`, workload verdict `unverifiable` + envelope verdict owned by the parent pair → **INCOMPLETE until the lane and post-merge moments are recorded** (an offline plan check is never acceptance) |
