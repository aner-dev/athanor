# Workload conformance plan — al-vuelo capture bridge

- **Feature:** `odd/tasks/al-vuelo-capture-bridge.md`
- **Engine / pinned version:** repo-local Python 3 bridge (`scripts/al-vuelo/*`, `mise run al-vuelo:capture`) reusing the existing faster-whisper transcript pipeline; no new ASR engine.
- **Lane:** `L2-L3 local` — offline fake-vault and fake-Komga tests only; no live cluster or real PKM write.
- **Intake:** deployment-intent block absent; evidence chain is the operator request in the feature doc L1–L3 and the local facts in §1.
- **Phase:** `post-exec full` — 2026-11-24 (written after the local suites were executed; no pre-exec skeleton is backfilled)
- **Boundary modes:** the bridge runs `--check` (read-only state probe), `--dry-run` (prints planned artifacts and note path, writes nothing) or `--apply` (writes only inside the scoped vault); `--dry-run` and `--check` never write, start ASR, or touch credentials.

> Provenance: every assertion below was executed from this worktree on 2026-11-24 against a temporary fake vault and a fake Komga HTTP server. No real vault write, no live Komga, no credential and no cluster result is claimed. `FILLED` is a shape verdict only.

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | https://raw.githubusercontent.com/gotson/komga/master/komga/docs/openapi.json | L1 | 2026-11-24 | Komga exposes read progress, progression and positions, but no annotation endpoint; the bridge reads state only. |
| F2 | `docs/conventions/transcript-pipeline.md`, `scripts/spoken-source-curate.py`, `scripts/spoken-pkm-bridge.py`, `mise/tasks/podcast/transcribe` (repo-local) | L2 | 2026-11-24 | Existing intake → ASR → snapshot/manifest/worksheet → atomic-note path reused instead of rebuilt. |
| F3 | operator PKM note contract (private vault, path redacted) and `docs/research/source-lane-pdf-vs-asr.md` (read-only) | L2 | 2026-11-24 | Evidence bar: work, author and page or URL; derived ideas marked `[!]`; page anchors for born-digital PDFs. |
| F4 | `docs/adr/130-two-representations-per-work.md`, `docs/conventions/pansofia-state-pipeline.md` (repo-local) | L2 | 2026-11-24 | EPUB working / PDF archival; one-way flow with no reverse channel into the cluster. |
| F5 | `docs/conventions/workload-conformance-standard.md` + `tests/conformance/workload-plan-TEMPLATE.md` (repo-local) | L2 | 2026-11-24 | Plan shape, class vocabulary and envelope decoupling rules. |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| Locator contract validation and canonical digest | present | F4, F5 |
| Komga state adapter against a fake API | present | F1, F5 |
| Note stub shape (callouts, timestamps, `[!]`, manifest row) | present | F2, F3 |
| Fail-closed behaviour on missing locator | present | F4 |
| Isolation: zero writes to the real home or vault | present | F2 |
| Credential surface (no values in code or docs) | present | F4 |
| Live Komga read | absent | F1 — no cluster or instance in this lane |
| Real ASR quality on operator audio | absent | F2 — pipeline reused, not re-measured here |
| Real vault write under a scoped grant | absent | F3, F4 — deliberately out of scope |

### Unverified surfaces

- Nothing here proves that a real Komga answers, that the transcript is accurate for a given recording, or that a human-approved vault write lands.
- The ASR invocation is asserted by marker, not by transcription quality.

## 3. Decoupling check

- **Fix locus of every assertion below:** the bridge's own modules and its offline fixtures — never the cluster envelope.
- **Envelope probes this plan is not repeating:** P1 `vmservicescrape`, P2 `vmprobe`, P3 `data-sources`, P4 `cnp-connectivity`, P5 `storage`, P6 `backup`, P7 `secrets`. None is claimed here.
- **Confirmed:** no row in §4 proves a cluster, CNP, PVC, secret, backup or reader behaviour.

## 4. Assertions

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Does the bridge suite pass offline? | `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/scripts -p 'test_al_vuelo_capture.py'` | 14 tests, OK | log-assert | L2-L3 local | F2, F5 | that a real Komga or vault behaves the same. |
| W2 | Is the credential/secret surface clean? | `bash tests/scripts/test-al-vuelo-surface.sh` | exit 0, surface ok | log-assert | L2-L3 local | F4 | that no secret leaks at runtime. |
| W3 | Is the locator schema valid and fail-closed? | `python3 -m unittest` locator cases inside W1 | missing field rejected | log-assert | L2-L3 local | F4 | that operators always supply a correct locator. |
| W4 | Does apply write only inside the fake vault? | fake-HOME assertion inside W1 | zero writes outside the temp vault | log-assert | L2-L3 local | F2 | that a real grant would be scoped correctly. |
| W5 | Is the note shape correct (callouts, `[!]`, manifest)? | assertions inside W1 | exact callout and marker match | log-assert | L2-L3 local | F3 | that a human finds the note useful. |
| W6 | Is the mise task discoverable? | `mise tasks ls` filtered on `al-vuelo` | `al-vuelo:capture` listed | log-assert | L2-L3 local | F2 | that the task runs on the host shell. |
| W7 | Is the diff free of whitespace errors? | `git diff --check` | exit 0 | log-assert | L2-L3 local | F5 | nothing about behaviour. |
| W8 | Are docs links resolvable? | `scripts/check-doc-links.sh` | NEW 0 / STALE 0 | log-assert | L2-L3 local | F5 | nothing about behaviour. |
| W9 | Is the XREF index consistent? | `scripts/check-external-index.sh` | PASS | log-assert | L2-L3 local | F4 | nothing about behaviour. |
| W10 | Are banned literals absent? | hidden-aware grep over the lane | 0 matches | log-assert | L2-L3 local | F4 | nothing about behaviour. |

**Run state:** W1–W10 were executed on 2026-11-24. W1 `Ran 14 tests … OK`; W2 `surface ok: 8 file(s)`; W3–W5 covered by W1 cases; W6 listed; W7 exit 0; W8 `NEW 0 | stale 0`; W9 `PASS`; W10 exit 1 (no matches). One real failure was found and fixed before commit: the guide's relative link to the transcript convention.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Assertions | 10 passed / 0 failed / 0 not-run |
| Unverifiable surfaces | live Komga read, real ASR quality, real vault write under grant |
| Blocked assertions | no further assertion authored; live rows are post-merge attestations owned by the operator |
| Envelope verdict | `scripts/check-testing-contract.sh` → `INCOMPLETE` expected offline |
| Pre-PR phase | `unverifiable + INCOMPLETE` → **INCOMPLETE, not a pass** |

The offline bridge is proven. That is not a deployment approval: no real vault write has been exercised.