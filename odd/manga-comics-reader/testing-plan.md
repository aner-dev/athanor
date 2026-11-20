# Workload conformance plan — Komga reader (RO comics/manga)

- **Feature:** `odd/tasks/manga-comics-reader.md` (S1–S4, T1–T5; closed 2026-11-20)
- **Engine / pinned version:** Komga `gotson/komga:1.30.1`, index digest
  `sha256:d43bb3b57aeeafd274ea805214f5da71ff9306accf012fb14cc13dedc3307212`
  (`apps/media/komga/base/helm-release.yaml`, chartless bjw-s app-template 5.3.0)
- **Lane:** `disposable-full` — the 2026-11-16 k3d lane recorded in the feature
  doc L5 (CNP preflight GATE GREEN; no application assertions were authored or
  run there). Application rows below are `live` post-merge/follow-up: Gateway
  listener, DNS and the real library corpus are not reproducible in that lane.
- **Intake:** deployment-intent block absent — evidence chain is
  `apps/media/komga/base/README.md`, `docs/research/manga-comics-lane.md` and
  `odd/tasks/manga-comics-reader.md` L1–L5. Reader-only scope (S1): no
  acquisition, no enrichment; UI library registration and directory seeding are
  operator steps, not manifest state.
- **Phase:** `post-exec full` — 2026-11-20 (closeout rewrite; no new exec)

> **Honest provenance.** No lane, cluster, live endpoint or upstream fetch was
> run for this rewrite. The k3d facts quoted here come from the parent tracker's
> L5 (`/tmp/komga-k3d-lane2.log`, 2026-11-16), not a fresh log; the pod-stall
> fix facts come from `odd/tasks/komga-pod-stall.md` L3/L4 and the postmortem.
> The original T0 skeleton was written post-exec and never existed before exec;
> this file does not backfill one. F2/F3 stay explicitly `[! not fetched this
> session]`: `FILLED` below is a shape verdict from
> `scripts/check-workload-plan.sh`, never an `accepted` workload or a live pass.

## 1. Fetch log

Every assertion below cites a row here. No row, no assertion. F2/F3 are retained
unfetched; they decide nothing and no `W#` leans on them as evidence.

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | `apps/media/komga/base/README.md` + `apps/media/komga/base/helm-release.yaml` (repo-local envelope) | L2 | 2026-11-20 (closeout re-read) | Pin `1.30.1` + index digest, port 25600, `GET /` as liveness/readiness, role-gated actuator (`health: roles: ADMIN`, anonymous 401/403), uid/gid 568 + RO rootfs, `/config` sqlite/Lucene/logs, one `media-library` entry with two RO `subPath` mounts (`media/comics`, `media/manga`), no `/metrics`, no `ExternalSecret`, UI-declared libraries, operator precondition for dirs 568:568 |
| F2 | upstream Komga docs for the pinned `1.30.1` (API/health/libraries, `[! not fetched this session]`, retained from the T0 target) | L1 | `[! not fetched this session]` | Nothing this session. Fetch debt only: no concrete REST/OPDS path, schema path or log-level knob is claimed below from this row |
| F3 | upstream `gotson/komga` tests/CI at the pinned version (`[! not fetched this session]`, retained from the T0 target) | L1 | `[! not fetched this session]` | Nothing this session. The census row for an upstream suite is therefore `absent` *for this plan*; no `W#` cites F3 as positive authority |
| F4 | `odd/tasks/manga-comics-reader.md` L3/L5 + `odd/tasks/komga-pod-stall.md` L3/L4 (repo-local trackers) | L2 | 2026-11-20 (closeout re-read) | Recorded k3d facts from L5 (preflight validate-cnp EXIT 0, connectivity informational, testing pair INCOMPLETE, no secrets in the slice), A/B/C throwaway result → single-entry/two-subPath fix, PR #587 `133a3332f` and #602 `372b322d5` ancestry of `forgejo/main`; no live pod/probe result |
| F5 | `docs/research/manga-comics-lane.md` + `docs/research/postmortem-2026-11-17-komga-pod-stall.md` (repo-local research and incident record) | L2 | 2026-11-20 (closeout re-read) | Reader verdict, REST+OPDS+Kobo/KOReader surface, Komelia as reference client, phase-2 exclusions, UI library caveat, and the 2026-11-17 incident snapshot; the postmortem is historical, not a live measurement |
| F6 | `docs/conventions/workload-conformance-standard.md` §3–§6 + `scripts/check-workload-plan.sh` + `tests/conformance/workload-plan-TEMPLATE.md` | L2 | 2026-11-20 (closeout re-read) | Required fields/columns/closed sets and what the runner does and does not prove (shape only; no command execution, no expected-value review, no §1 fix-locus check) |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| Web UI / documented listener target `GET /` on `:25600` | present | F1 (`liveness`/`readiness` `httpGet.path: /`; README: 2xx/3xx as soon as Tomcat is up) |
| Role-gated actuator diagnostics (`GET /actuator/health`, `health: roles: ADMIN`) | present | F1 (README + manifest comment: anonymous 401/403, hence not used as a probe) |
| REST + OPDS + Kobo/KOReader application surface | present | F5 (research §2 names the surface); concrete resource paths are not in any fetched source → §2.1 |
| UI-declared libraries with per-library scan settings | present | F1 ("Libraries: UI-declared, not manifest-declared"; the env placeholder only seeds a DB default on migration) |
| App-written state under `/config` (`database.sqlite`, sessions/tasks, Lucene index, logs) | present | F1 (persistence block + README shape table) |
| Two RO library roots in one `media-library` entry (`/data/media/comics`, `/data/media/manga`) | present | F1 (`globalMounts` with `subPath: media/{comics,manga}`, `readOnly: true`, including the 2026-11-17 single-entry fix note) |
| Prometheus `/metrics` endpoint | absent | F1 (README "Observability": actuator is role-gated, no Prometheus registry, no scrape labels) |
| Secret surface (`ExternalSecret`, app API token in v1) | absent | F1 (README "Secrets": none by design; admin and client API key are minted in the UI) |
| Acquisition or enrichment surface (komf/comictagger/Mylar/Suwayomi) | absent | F1 + F5 (reader-only slice; all four are phase 2) |
| Upstream test/CI suite available to this plan for the pinned version | absent | F3 `[! not fetched this session]` — no fetched row supplies it; kept as explicit fetch debt, never as authority |

### §2.1 Unverified surfaces (prose, deliberately not census cells)

- **Concrete REST/OPDS resource paths for `1.30.1`.** F5 names the surface but
  neither F1 nor F5 writes a path; F2 was not fetched. No `W#` below names a
  guessed endpoint.
- **Schema/docs path (`/swagger`, `/openapi.json`) and exact status/version
  response shape.** Not named in any fetched source; F2 not fetched. No version
  assertion is written — the pin is a manifest fact (F1), not an observed app
  response.
- **Structured-log fields and a settable log level.** F1 names logs only as
  `/config` state; F2 not fetched. No `W#` counts a log field.
- **Upstream suite contents.** F3 not fetched; a red here has no upstream
  authority to compare against yet.
- **Live pod state (IP, `Running`, probe status), Gateway listener/DNS, and the
  real contents of `media/comics`/`media/manga`.** No evidence in the repo from
  this closeout; the k3d facts in F4 stop at CNP preflight and the testing
  verdicts. None of these is asserted as passed.

## 3. Decoupling check

- **Fix locus of every row in §4:** Komga's own configuration, data or UI state
  (library registration, scan trigger, role gate, listener) — never the
  `k8s-envelope`. A red repaired in chart values, CNP, PVC/StorageClass, scrape
  shape, `ExternalSecret` or the backup lane belongs to `conformance` and must
  be deleted from here.
- **Envelope probes this plan is not repeating** (`scripts/check-testing-contract.sh`,
  P1–P7): **P1** `vmservicescrape` (no scrape surface exists here; F1), **P2**
  `vmprobe` (holds probe/blackbox wiring; W1 is an application listener read,
  not a probe firing), **P3** `data-sources`, **P4** `cnp-connectivity` (holds
  policy admission and the internal route; W1 never claims Gateway/DNS), **P5**
  `storage` (holds PVC binding/mount shape, including the single-entry fix; W3
  holds only the app's UI registration against those roots), **P6** `backup`
  (Longhorn group membership), **P7** `secrets` (there is no projected secret in
  this slice, so no key is read or printed).
- **Confirmed:** no row in §4 appears in P1–P7. "Pod `Running` + IP + probes
  green" is deliberately absent: it is envelope evidence and no live evidence
  exists in this repo.

## 4. Assertions

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Does the reader answer the documented UI/listener surface on its service port? | `kubectl -n media port-forward svc/komga 125600:25600 >/dev/null 2>&1 & PF=$!; sleep 3; curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:125600/; kill $PF` | one status line with `2xx` or `3xx` | api-read | live | F1 | that Kubernetes liveness/readiness probes are green, that the pod is `Running` with an IP, that the Gateway/DNS path works, or that any library has content; P2/P4 own those halves |
| W2 | Are admin-only diagnostics gated against anonymous callers? | `kubectl -n media port-forward svc/komga 125601:25600 >/dev/null 2>&1 & PF=$!; sleep 3; curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:125601/actuator/health; kill $PF` | one status line with `401` or `403` | api-read | live | F1 | the authenticated admin 200 half, a version string, or any role mapping; no credential is read, minted or printed by this row |
| W3 | Are exactly the two expected libraries registered in the UI at the two declared roots? | `kubectl -n media exec deploy/komga -- ls -ld /data/media/comics /data/media/manga > /tmp/komga-library-roots.txt; printf '%s\n' 'operator: record the Komga UI library list with date' > /tmp/komga-ui-attest.txt` | operator attestation dated with `comics -> /data/media/comics` and `manga -> /data/media/manga`, and both paths listed in `/tmp/komga-library-roots.txt` | human-attest | live | F1, F5 | that the PVC/subPath mount itself is correct (P5), that the dirs were pre-seeded 568:568 before first start, or that files are readable; no pass is recorded here |
| W4 | Does a per-library scan make real files visible in the reader's own data model? | `kubectl -n media logs deploy/komga --since=30m > /tmp/komga-scan.txt; printf '%s\n' 'operator: trigger one scan per library in the UI, then record both library counts with date' > /tmp/komga-scan-attest.txt` | operator attestation dated with `comics >= 1 book` and `manga >= 1 book` after the scans, plus the captured log file | human-attest | live | F1, F5 | content quality, completeness against the source corpus, any acquisition, or a machine-readable count (no fetched API path, §2.1); the precondition dirs may still be empty |

**Run state:** W1–W4 are `not-run`. No command in §4 has a recorded execution
in this repo: the 2026-11-16 k3d lane predates these assertions and ran no
application probes, and this closeout had no cluster access. The commands are
the exact future checks, not evidence that they passed.

## 5. Out of scope — deliberately not asserted

- No pod-level claim: no `Running`, IP, CiliumEndpoint, probe or Phase-2
  image-degradation assertion (that was the incident's envelope/ops half).
- No acquisition or enrichment: komf, comictagger, Mylar3 and Suwayomi are
  phase 2 (F1/F5); admitting a provider needs its own decision.
- No client-side pass: Komelia is the reference client (F5) but no browser or
  Android round-trip is attested here.
- No authenticated API reads: the admin/client key is minted in the UI and no
  command in this plan may print a value (standard §5).
- No envelope re-check: render, schema, CNP, storage, backup and secrets stay
  with P1–P7.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Pre-PR phase | `unverifiable` + `INCOMPLETE` → **INCOMPLETE, not a pass** |
| Assertions | 0 passed / 0 failed / 4 not-run |
| Unverifiable surfaces | §2.1: concrete REST/OPDS paths, schema path and version response, structured logs/level, upstream suite, live pod state and probes, Gateway/DNS, real library contents |
| Blocked assertions | W1–W4: no cluster or live endpoint in this closeout; W3/W4 additionally need the operator's UI registration, scans and dated attestation |
| Envelope verdict | `mise run testing:contract` not run in this closeout; F4 records it as `INCOMPLETE` on 2026-11-16 (4 probes need a live cluster); INCOMPLETE is not a pass |

`FILLED` from `scripts/check-workload-plan.sh` is a **shape** verdict only: the
file is `post-exec full`, the census is answered, W1–W4 are consecutive and
cite existing fetch rows. It never proves a command runs, an `Expected` is
right, or that §1's fix-locus test passes (that one is a reviewer's question).
Until a lane executes W1–W4 and records evidence, the workload verdict stays
`unverifiable` and the pre-PR phase stays INCOMPLETE.
