# Workload conformance plan — Tankarr manga semantic pilot

- **Feature:** `odd/tasks/tankarr-manga-pilot.md`
- **Engine / pinned version:** Tankarr `v0.16.0` upstream tag, source commit `ec756ecc7c22940e89ab3534117bc05ee9ffbe9e` (`https://github.com/Renzodef/tankarr.git`)
- **Lane:** `L2-L3 local` — provider-free source test; no cluster, qBit, Prowlarr, VPN or library mount is involved.
- **Intake:** deployment-intent block absent; evidence chain is the operator request in the feature doc L1 and upstream test sources in §1.
- **Phase:** `post-exec full` — 2026-11-20 (written after the semantic run; no pre-exec skeleton is backfilled)

> Provenance: the two assertions below were executed before this file was written, in scratch `/tmp/tankarr-pilot.2w1Q8L/src`. The result is transcribed from `/tmp/tankarr-pilot.2w1Q8L/tests.log`; no live, provider or deployment result is claimed. `FILLED` is a shape verdict only.

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | https://github.com/Renzodef/tankarr/releases/tag/v0.16.0 | L1 | 2026-11-20 | Release `v0.16.0`; image `ghcr.io/renzodef/tankarr:0.16.0`; no published OCI chart verified. |
| F2 | https://raw.githubusercontent.com/Renzodef/tankarr/v0.16.0/tests/test_release_kind.py | L1 | 2026-11-20 | Negative control: `20th & 21st Century Boys Complete v2` must not match `20th Century Boys`. |
| F3 | https://raw.githubusercontent.com/Renzodef/tankarr/v0.16.0/tests/test_series_form_sync.py | L1 | 2026-11-20 | Series-form fixture for `20th Century Boys`, `last_chapter: 249`, rejecting fabricated chapter ranges. |
| F4 | https://raw.githubusercontent.com/Renzodef/tankarr/v0.16.0/contrib/helm/tankarr/values.yaml | L2 | 2026-11-20 | Chart defaults: port 8787, `/api/ready` and `/api/health`, PVC sizes, UID/GID 1000. |
| F5 | `odd/tasks/tankarr-manga-pilot.md` L2–L3 (repo-local) | L2 | 2026-11-20 | Exact command, scratch path, exit code and deployment blockers observed by the parent. |
| F6 | `docs/conventions/workload-conformance-standard.md` + `tests/conformance/workload-plan-TEMPLATE.md` (repo-local) | L2 | 2026-11-20 | Plan shape, class vocabulary, fetch linkage and envelope decoupling rules. |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| Title/release matching negative control | present | F2, F5 |
| Series-form normalization with 249-row scanlation trap | present | F3, F5 |
| Upstream test runner and pinned source checkout | present | F1, F5 |
| Chart port and probe defaults | present | F4 |
| OCI-published chart artifact | absent | F1, F5 — no verified chart OCI artifact |
| qBit/Prowlarr integration at runtime | absent | F5 — no provider, credentials or cluster in this pilot |
| ComicInfo/CBZ filesystem output | absent | F5 — semantic source tests do not write a library object |
| UID/GID 568 mount compatibility | absent | F4, F5 — chart defaults to 1000 and repo contract is 568 |

### Unverified surfaces

- Nothing here proves a real torrent grab, a provider release, Prowlarr category 7020/7030, OCR acceptance, CBZ output, `ComicInfo.xml`, hardlink behavior, or the repo's `/data` mount contract.
- The deployment blockers in F4/F5 remain open and are recorded in the research document.

## 3. Decoupling check

- **Fix locus of every assertion below:** upstream source and test fixtures — never the `k8s-envelope`.
- **Envelope probes this plan is not repeating:** P1 `vmservicescrape`, P2 `vmprobe`, P3 `data-sources`, P4 `cnp-connectivity`, P5 `storage`, P6 `backup`, P7 `secrets`. None is claimed here.
- **Confirmed:** no row in §4 proves a cluster, CNP, PVC, secret, backup or reader behavior.

## 4. Assertions

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Does Tankarr reject the wrong `20th & 21st Century Boys Complete v2` release for `20th Century Boys`? | `cd /tmp/tankarr-pilot.2w1Q8L/src && .venv/bin/python -m pytest -q tests/test_release_kind.py::test_title_must_be_a_contiguous_phrase_followed_by_a_marker` | one passed test in pytest output | log-assert | L2-L3 local | F2, F5 | that a provider would return that release, that a user wanted item is configured, or that any library file is written. |
| W2 | Does Tankarr avoid fabricating chapter ranges from the 249-row scanlation trap for `20th Century Boys`? | `cd /tmp/tankarr-pilot.2w1Q8L/src && .venv/bin/python -m pytest -q tests/test_series_form_sync.py::test_book_number_placeholders_are_discarded_without_inventing_chapters` | one passed test in pytest output | log-assert | L2-L3 local | F3, F5 | that real release names parse correctly against a live indexer or that the resulting CBZ matches the operator's edition. |

**Run state:** W1 and W2 were executed together via `bash run-tests.sh <both node IDs>` on 2026-11-20; result `2 passed in 0.12s`, exit 0. No deployment assertion was run.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Assertions | 2 passed / 0 failed / 0 not-run |
| Unverifiable surfaces | OCI chart artifact, qBit/Prowlarr runtime, CBZ/ComicInfo output, UID/GID 568 compatibility, PVC sizing, provider/VPN gates |
| Blocked assertions | no further assertion authored; deployment remains blocked by chart publication, identity mapping and human gates |
| Envelope verdict | `scripts/check-testing-contract.sh` → `INCOMPLETE` expected offline |
| Pre-PR phase | `unverifiable + INCOMPLETE` → **INCOMPLETE, not a pass** |

The semantic pilot passes. That is not a deployment approval: Tankarr remains a candidate, not an installed workload.
