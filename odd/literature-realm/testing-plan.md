# Workload conformance plan — Chaptarr literature pilot (import-only)

- **Feature:** `odd/tasks/literature-realm.md` (S1, S8, T7)
- **Engine / pinned version:** Chaptarr `chaptarr/chaptarr:0.9.1000`, index digest `sha256:7bc5774c79bd6e2deb633dd8555116a672b56be03e2b756b29fb86bedd44944c` (`apps/media/chaptarr/base/helm-release.yaml:114-115`; the amd64 child digest is recorded at `:112`)
- **Lane:** `disposable-full` — the named next lane (k3d, per `.agents/skills/k3d-local-dev/SKILL.md`), **not yet exercised**; the application rows in §4 declare `live` (post-merge, human writer, agent read-only) because that lane installs Cilium and Flux and provisions neither Longhorn's `longhorn-strict-local` class nor the `qbittorrent-data` claim, so this pod can mount neither there
- **Intake:** deployment-intent block absent — the evidence chain is `odd/tasks/literature-realm.md` L3-L14 plus `apps/media/chaptarr/base/README.md`; Phase A is import-only by design (S8), so there is no acquisition contract to intake
- **Phase:** `post-exec full` — 2026-11-17

> **No lane was exercised while writing this plan, and none is claimed.** The
> authoring session had no cluster access — no kubeconfig, no `kubectl`, no
> `mise run testing:contract`. Every `Expected` value in §4 is read out of the
> envelope and the feature doc, never measured, and every `W#` is `not-run`. The
> named next lane is `disposable-full` (k3d, `k3d-local-dev` skill); the
> application assertions can only execute on `live` post-merge, or on a
> disposable instance given a claim/StorageClass overlay that does not exist yet
> (§6 names it as the scoped continuation).
>
> Written post-exec, honestly: the manifest slice (`fdf70db85`, `14d2f9d5d`,
> `0e73db787`) landed **without** a T0 skeleton in its first commit, so standard
> §2's exec-readiness half was skipped. This file does not backfill a skeleton as
> if it had existed — the fetch log's `[! not fetched this session]` rows are the
> cost of that, and they stay visible.

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | `apps/media/chaptarr/base/helm-release.yaml` + `apps/media/chaptarr/base/README.md` (repo-local envelope) | L2 | 2026-11-17 | engine tag and index digest; `/ping` anonymous with a 200 / 500-with-`Error` split when the config query throws; uid 568, `readOnlyRootFilesystem`, `emptyDir` `/tmp`; `strategy: Recreate`; `/config` 2Gi on `longhorn-strict-local`; `/data` = the whole `qbittorrent-data` claim with no subPath; no `/metrics`; no HTTPRoute (port-forward only) |
| F2 | `odd/tasks/literature-realm.md` L3 plus L11-L14 (the feature doc's recorded upstream facts and envelope log) | L2 | 2026-11-17 | Readarr v1-compatible facade exists; no OPDS; self-declared beta ("Bugs are likely"); metadata served by the hosted `api2.chaptarr.com`; SQLite default, Postgres optional; #119 (SQLite write-transaction leak on large author imports) and #376 (EPUB bundle mis-match) are the two defects S1 makes decisive; `media/books` is a writer mount and `audiobooks` stays reserved (ADR-121) |
| F3 | `apps/media/chaptarr/base/networking/cnp.yaml` + README section "Egress" + `docs/adr/122-l7-dns-egress-standard.md` | L2 | 2026-11-17 | the pod's only egress peer is the in-family gost proxy on `:8888`; no world lane and no `toFQDNs` peer, so a broken metadata leg must fail at the proxy address and can never leak direct — that is what W9's refutation is built on |
| F4 | The pinned image's `/ping` handler, upstream `chaptarr/chaptarr` at tag `0.9.1000`, path `src/Chaptarr.Http/Ping/PingController.cs` | L1 | `[! not fetched this session]` | would confirm at source that the handler is `[AllowAnonymous]` and answers 500 when the config-repository query throws; today W1, W4 and W7 rest on F1's reading of it |
| F5 | Upstream README and release notes for `0.9.1000` (`github.com/chaptarr/chaptarr`) | L1 | `[! not fetched this session]` | the beta posture ("Bugs are likely") and what upstream itself calls supported — restated from F2 (L3), not re-read this session |
| F6 | Upstream issues #119 (SQLite write-transaction leak on large author imports) and #376 (EPUB bundle mis-match) | L3 | `[! not fetched this session]` | the exact reproduction shape, the log signature and the observable of a mis-matched bundle; without it W7 and W8 assert the repo's restatement of the defects, not their measured signature |
| F7 | Upstream `tests/` and CI workflows for the pinned version | L1 | `[! not fetched this session]` | which of W1-W9 upstream already holds, i.e. what authority a red here would carry |
| F8 | `docs/conventions/workload-conformance-standard.md` §3-§6 plus `scripts/check-workload-plan.sh` (the SSOT of this file's shape) | L2 | 2026-11-17 | the closed sets (`present` / `absent` / `unknown`, evidence class, lane), the required columns, and what a green here does and does not prove |

> Layers per `docs/conventions/workload-conformance-standard.md` §4: **L1** = the
> engine's own docs/source for the **pinned** version, **L2** = the repo-local
> envelope plus the feature doc's recorded upstream evidence, **L3** = documented
> failure modes (issue threads). A row citing a search snippet would be a lead,
> not a row; none is cited. F4-F7 are the rows this plan owes and has not paid;
> they are not omitted, they are marked.

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| Anonymous health endpoint `GET /ping` on `:8789` | present | F1 (probe block: `[AllowAnonymous]` on `PingController`; 200, or 500 with status `Error` when the config query throws — a real state check, not a listener check) |
| API-key gate on `/api/v1/*` (401 without the key) | present | F1 (README "Access": `/ping` is anonymous, `/api/v1/*` requires the app-minted key from `/config/config.xml`) |
| Role-gated `GET /api/v1/health` | present | F1 (the probe comment states `/` is the UI and `/api/v1/health` is role-gated, so an unauthenticated probe answers 401 — which is why it is not the probe) |
| Readarr v1-compatible resource facade | present | F2 (L3: "Readarr v1-compatible facade exists"); the concrete resource paths appear in no fetched source, so they are listed in §2.1 as `unknown` and no row below names one |
| Container logs on stdout (`kubectl logs`) | present | F1 (README "Observability": liveness/readiness on `/ping` and container logs through the standard pipeline) |
| `/config` filesystem state: `chaptarr.db` (WAL) plus `config.xml` | present | F1 (persistence block enumerates the state; the image pins `-data=/config`, so the path is a contract with the image) |
| `/data` mount root with `media/books` under it | present | F1 (mount block: `/data` is the whole claim with no subPath; `init-media-books` creates `media/books` 568:568) |
| `/metrics` Prometheus endpoint | absent | F1 (README "metrics absence declared": no `/metrics`, no `VMServiceScrape`/`VMPodScrape`, no blackbox annotation) |
| OPDS or any reader surface | absent | F2 (L3: "No OPDS: acquisition-only, needs an external reader") |
| Acquisition surface (indexer, download client, Prowlarr sync) | absent | F2 (S8 and L11: no book indexer exists, no download client, no Prowlarr sync) plus F1 (no such keys in the values, and the CNP opens no world lane) |
| Audiobook surface (`media/audiobooks` mounted or created) | absent | F1 (README storage section: audiobooks out of scope per ADR-121; only `media/books` is created) |

> **Why this table is answered instead of `unknown`.** `unknown` is the
> T0-skeleton value, and `scripts/check-workload-plan.sh` reads an `unknown`
> present-column cell in a full plan as a violation (standard §3, §4.2). So every
> row above is answered from the source that decided it, and everything genuinely
> unverified this session lives in §2.1 with its marker attached. A `present` row
> means "a source names this surface and an assertion here can be executed from
> outside the process" — never "it passed". Nothing passed: no lane ran.

### Unverified this session — recorded as `unknown`

- **Readarr v1 resource paths.** The family convention is `/api/v1/system/status`,
  `/api/v1/health`, `/api/v1/author`, `/api/v1/book`, `/api/v1/rootfolder`,
  `/api/v1/queue`, `/api/v1/command` and `/api/v1/config/host`, and none of them
  is confirmed for Chaptarr `0.9.1000` by any fetched source: **unknown**
  `[! F4/F5 not fetched this session]`. Consequence: no row in §4 names a resource
  path; W4/W5 use `/ping` and the `/api/v1/health` gate, both of which F1 does
  name.
- **Structured log format and a settable level.** F1 says only "container logs
  through the standard pipeline". Whether lines are structured (JSON), which
  fields they carry, and whether the level is settable without a UI click:
  **unknown** `[! F5/F7 not fetched this session]`. W7 therefore counts a
  substring and says so in its `Cannot prove` column.
- **An observable library-import or scan trigger over the API.** F2 records the
  facade and the feature doc records a library import, but no fetched source
  names the command or the queue endpoint that reports one: **unknown**
  `[! F4/F6 not fetched this session]`. Consequence: the import is triggered by
  the operator in the UI (W7, W8 are `human-attest`), never by an agent-issued
  API call.
- **A status/version or schema surface** (`/api/v1/system/status`, `/swagger`,
  `/api/v1/openapi.json`): **unknown** `[! F4/F5 not fetched this session]`. This
  is why no row asserts a version string — the pin is asserted by the manifest,
  not by the app.
- **The SQLite lock symptom's exact signature.** F2 names the defect as a
  write-transaction leak on large author imports; the literal log line
  (`database is locked`, `SQLITE_BUSY`, a timeout) and whether it lands in
  container logs or only under `/config/logs`: **unknown**
  `[! F6 not fetched this session]`. W7 therefore asserts the documented `/ping`
  500 path, which F1 does name, plus a substring count whose blind spot is stated.
- **The #376 EPUB bundle mis-match's observable.** Whether a mis-matched bundle is
  visible in a list/detail field or only by opening each book: **unknown**
  `[! F6 not fetched this session]`. W8 is `human-attest` for that reason.
- **`/config/logs/*.log` files, rotation and retention.** F1 lists "the logs" as
  part of `/config` state but names no path and no rotation rule: **unknown**
  `[! F4 not fetched this session]`.
- **An upstream test suite or CI job asserting the same behaviour:** **unknown**
  `[! F7 not fetched this session]`. A red in W1-W9 has no upstream authority to
  compare against until F7 is read.

## 3. Decoupling check

- **Fix locus of every row in §4:** Chaptarr's own configuration, data or docs —
  a root folder declared in its UI, a library import against the corpus, the
  SQLite behaviour under that import, the `media/books` write path as uid 568.
  **Never the `k8s-envelope`.** If a red row would be repaired in chart values,
  CNP, PVC/StorageClass, scrape shape, `ExternalSecret` or the backup lane, it
  belongs to `conformance` and must be deleted from here.
- **Envelope probes this plan is not repeating** (`scripts/check-testing-contract.sh`,
  fixed list P1-P7, `tests/conformance/README.md`):
  - **P1 `vmservicescrape`** (static) — holds the scrape-selector half. This
    workload has no scrape surface at all (census: `/metrics` absent), so no row
    here claims one, and the absence is declared in the README instead of faked.
  - **P2 `vmprobe`** (static) — holds probe/blackbox inventory wiring. No row
    here asserts that a probe fires.
  - **P3 `data-sources`** (live) — holds "VMSingle has the series". No series is
    produced by this workload; nothing here duplicates it.
  - **P4 `cnp-connectivity`** (k3d) — holds selector liveness and policy
    admission, including the gost egress lane. W9 asserts the *application's*
    metadata outcome, not that the policy admits the packet: P4 owns admission,
    W9 owns "an author lookup returns metadata".
  - **P5 `storage`** (k3d) — holds "a PVC on `longhorn-strict-local` binds and
    survives a write". W3 asserts the *identity of the app's state across a pod
    delete* (`config.xml` digest, `chaptarr.db` still non-empty), which P5 cannot
    see: P5 knows the claim binds, never whether the app wrote its own state there.
  - **P6 `backup`** (live) — holds snapshot freshness in `athanor-backups`.
    Nothing here.
  - **P7 `secrets`** (k3d) — holds contract/manifests/naming agreement and
    projection. Phase A carries no `ExternalSecret` (the API key is app-minted
    into `/config/config.xml`), so this plan has no projection to re-assert — and
    that is exactly why the authenticated API read is deferred (§5) rather than
    bolted onto a key that would have to be printed.
- **Confirmed:** no row in §4 appears in P1-P7, and P1-P7 contain nothing this
  plan claims to prove. "Pod Running and PVC bound" is deliberately absent from
  §4: it is P5 restated, and it is the classic false green this standard exists to
  refuse.

## 4. Assertions

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Does the container actually run as uid 568, or does the non-root branch of the entrypoint only look configured? | `kubectl -n media exec deploy/chaptarr -c chaptarr -- id -u` | `568` | api-read | live | F1 | that the pod-level `runAsUser` is what produced it rather than an image that baked in 568; the manifest half is P-series render, the effect is this row |
| W2 | Is the root filesystem immutable from inside the process, so the only writable paths are the two mounts? | `kubectl -n media exec deploy/chaptarr -c chaptarr -- sh -c 'echo probe > /chaptarr-ro-probe; echo rc=$?'` | `rc=1`, with `Read-only file system` on stderr and no file created | api-read | live | F1 | that `/tmp` and `/config` are simultaneously writable — that is W3 and W6; this row only proves the write is refused |
| W3 | Is `/config` genuinely the app's state, and does that state survive a pod delete under `strategy: Recreate`? | `kubectl -n media exec deploy/chaptarr -c chaptarr -- sha256sum /config/config.xml > /tmp/chaptarr-cfg-before.txt; kubectl -n media delete pod -l app.kubernetes.io/name=chaptarr; kubectl -n media wait --for=condition=Ready pod -l app.kubernetes.io/name=chaptarr --timeout=300s; kubectl -n media exec deploy/chaptarr -c chaptarr -- sh -c 'sha256sum /config/config.xml; test -s /config/chaptarr.db; echo db_ok=$?'` | `db_ok=0` and the `/config/config.xml` digest identical to the saved first line | lane-mutation | live | F1 | that a *node-level* interruption leaves the Longhorn volume intact (P5 and the backup lane hold that half); the pod delete is a live mutation, so the human executes it and the agent only reads before/after |
| W4 | After a restart, does the pod serve `/ping` at all — i.e. did it come back into databases it can read? | `kubectl -n media port-forward svc/chaptarr 18789:8789 >/dev/null 2>&1 & PF=$!; sleep 3; curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:18789/ping; kill $PF` | `200` | api-read | live | F1 | that the schema is *correct* rather than merely readable, and that no migration re-ran destructively — `/ping` is the config-repo state check, not a migration audit |
| W5 | Is the API-key gate the only way into `/api/v1/*`, or is the facade open? | `kubectl -n media port-forward svc/chaptarr 18789:8789 >/dev/null 2>&1 & PF=$!; sleep 3; curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:18789/api/v1/health; kill $PF` | `401` | api-read | live | F1 | the authenticated 200 half: the app-minted key lives in `/config/config.xml`, and a command that prints it is a defect in this plan, so that read is deferred until the key is adopted into OpenBao (§5) |
| W6 | Is `/data/media/books` the writer mount — visible and writable as 568, with no subPath anywhere between claim and library root? | `kubectl -n media exec deploy/chaptarr -c chaptarr -- sh -c 'ls -ldn /data/media/books; test -w /data/media/books; echo w=$?; ls /data'` | a `drwxrwxr-x` line owned `568 568`, `w=0`, and `ls /data` listing both `media` and `torrents` | api-read | live | F1 | that `link(2)` between `torrents/complete` and `media/books` succeeds — that is a Phase B import property and no file is hardlinked in Phase A; same-device is implied by the single mount, not measured |
| W7 | Does a large-author import against the real corpus reproduce #119's SQLite write-transaction leak, or does the instance stay healthy under it? | `kubectl -n media logs deploy/chaptarr --since=2h > /tmp/chaptarr-import.txt; grep -c 'database is locked' /tmp/chaptarr-import.txt` (operator triggers the import in the UI first, then `/ping` per W4) | `0` matching lines, and `/ping` still `200` after the import finishes | human-attest | live | F1, F6 | the leak's signature is unverified (§2.1, F6 not fetched), so a `0` here proves "no line matching that literal", not "no leak"; the 1024Mi cap is what makes a leak visible as pressure instead of an OOMKill, and that cap is envelope |
| W8 | Do imported EPUB bundles land under their own title, or does #376 mis-match them? | `kubectl -n media exec deploy/chaptarr -c chaptarr -- ls -R /data/media/books > /tmp/books-tree.txt` (operator walks the imported list in the UI against that tree) | `0` books whose file set belongs to another title, and the on-disk book count equal to the count the operator attests in the UI | human-attest | live | F2, F6 | that "belongs to another title" is machine-decidable: no fetched source gives a list/detail field for it (§2.1), so the comparison is the operator's, recorded with a date |
| W9 | Does the metadata leg reach `api2.chaptarr.com` through gost, so an author lookup returns metadata instead of failing closed? | `kubectl -n media logs deploy/chaptarr --since=30m > /tmp/chaptarr-meta.txt; grep -c '407' /tmp/chaptarr-meta.txt` (after the operator refreshes one author) | `0` occurrences of `407`, and the operator attests one author came back with metadata | human-attest | live | F2, F3 | the proxy-side half: gost's own log format and whether it records per-request target names is unverified, so "the packet used the proxy" is inferred from a fail-closed failure mode, never observed at gost |

### Which Phase A claim each row answers

Mapping onto the five exit criteria in `apps/media/chaptarr/base/README.md`
"Phase A exit criteria": **W1 + W2** = criterion 1 (boots as uid 568, immutable
rootfs, `emptyDir` `/tmp`); **W3** = criterion 2 (`/config` is the state and
survives a pod delete under `Recreate`); **W6** = criterion 3 (the mount contract
is real, no `subPath`); **W7 + W8** = criterion 4 (the beta's write path against
*this* library: #119 and #376); **W3 + W4 + W5** = criterion 5 (restart hygiene
and the reachability contract). **W9** answers the dependency L12-L14 records as
the actual S1 blocker: the pilot resolves metadata through a hosted third party,
so a green Phase A that never reached it would answer a different question.

### Refutation map — what would make each row fail

- **W1 refuted by:** any uid other than `568`, or a pod that never reaches Running
  because the entrypoint's non-root branch refuses an unwritable `/config`.
- **W2 refuted by:** `rc=0`, or the file existing afterwards — the rootfs would be
  writable, and the `readOnlyRootFilesystem` contract would be decorative.
- **W3 refuted by:** a different `config.xml` digest after the restart, a missing
  or empty `chaptarr.db`, the pod not becoming Ready inside 300s, or a real
  (non-symlink) second copy of `/config` appearing — that last one would mean the
  claim is not what the pod mounts.
- **W4 refuted by:** any status other than `200`. A `500` is the documented
  unhealthy path (the config query throwing), and a `000` means nothing is
  listening after the restart.
- **W5 refuted by:** `200` without a key — the facade would be open, and every
  later authenticated read would be evidence of an exposure, not of behaviour.
- **W6 refuted by:** an owner/group other than `568 568`, `w=1`, or `ls /data`
  listing only `media` (which would mean a `subPath` and the `EXDEV` degradation
  the feature doc forbids).
- **W7 refuted by:** a non-zero match count, or `/ping` returning `500` after the
  import — the instance lost its config/SQLite readability under the corpus,
  which is #119 reproducing rather than merely being suspected.
- **W8 refuted by:** one or more books whose files belong to another title, or an
  on-disk count that disagrees with the UI — either is #376 reproducing.
- **W9 refuted by:** a `407` or connection error to the proxy address, an author
  refresh that returns no metadata, or a `System > Health` item naming the
  metadata endpoint. Each of those is the leg failing closed, which answers the
  S1 question negatively rather than leaving it open.

## 5. Out of scope — what this plan deliberately does not assert

- **No acquisition.** There is no book indexer in Prowlarr (S8, F2), no download
  client, no Prowlarr sync and no qBittorrent interaction. "Configure the indexer"
  is not a fix for a red row here: the indexer does not exist, and admitting one
  is a separate slice gated by `docs/guides/torrent-provider-criteria.md`.
- **No reader and no OPDS.** Chaptarr exposes neither (F2, L3). Reading a book on a
  phone needs its own reader decision, which this pilot does not make — Komga is
  the comics reader, and literature has no reader at all
  (`docs/guides/arr-stack-standards.md` L3d).
- **No audiobooks.** `media/audiobooks` is neither mounted nor created (F1,
  ADR-121 keeps them in Audiobookshelf). W5's resource-path list omits any audio
  surface for that reason.
- **No envelope assertions.** Nothing here re-proves render, schema, CNP
  admission, PVC binding, scrape wiring, backup freshness or secret projection
  (§3, P1-P7).
- **No authenticated API read *this* slice.** The API key is app-minted into
  `/config/config.xml`, and no command in this plan may print it. W5 therefore
  asserts the gate, not the authorised read; adopting the key into OpenBao is a
  later slice (README "Secrets") and the read follows it.
- **A green Phase A does not authorise Phase B.** Passing W1-W9 would mean the
  beta survived the human's library on this envelope. It would authorise nothing
  about acquisition: admitting a book indexer still needs the provider criteria,
  the acquisition/VPN plane is still a separate, unauthored feature (S7 of
  `odd/tasks/literature-realm.md`), and the reader decision is still untaken. Phase B is a decision for the
  human, recorded in the feature doc's `## Log` — not a consequence of a green
  row here.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Assertions | 0 passed / 0 failed / 9 not-run |
| Unverifiable surfaces | every §2.1 bullet: Readarr v1 resource paths, structured-log format and settable level, an API-visible import/scan trigger, a status/version or schema surface, the #119 log signature, the #376 mis-match observable, `/config/logs` paths and rotation, an upstream suite asserting the same |
| Blocked assertions | all nine: no lane ran this session (no cluster access), so W1-W9 have no recorded run. W3 additionally needs a human-executed live pod delete, and W7/W8/W9 need the operator's UI actions before the read-only half can run |
| Envelope verdict (not this plan's) | `mise run testing:contract` not run this session; with `CONFORMANCE_CLUSTER` undeclared it cannot exceed `INCOMPLETE` |
| Pre-PR phase | `unverifiable` + `INCOMPLETE` → **INCOMPLETE, not a pass** |

### Exit verdict vocabulary

- **PASS / `FILLED` (runner exit 0)** — one meaning only: this file exists, it is
  in its `post-exec full` phase, its census is answered, and its `W#` rows are
  filled, consecutive, and each cites a fetch-log row that exists. The runner says
  it itself: it "never proves a command runs, that an `Expected` value is right,
  or that the plan's assertions are decoupled from the envelope half". So a green
  here is **shape**, never `accepted`.
- **INCOMPLETE (runner exit 2)** — the plan-side state at the start of this
  session (the file was absent) and the honest state of the *workload* now: the
  lane has not run and every row is `not-run`. The pair stays INCOMPLETE while the
  envelope half also cannot run without a cluster.
- **VIOLATION (runner exit 1)** — this plan is malformed (missing section or
  column, empty or placeholder cell, unanswered census, `W#` out of sequence). It
  is a statement about the file, never about the workload.
- **A gap** — a `W#` with a recorded run whose `Expected` did not hold, or a §2.1
  surface whose absence makes a `W#` unfalsifiable. Each gap is the human's to
  close one of three ways: record the residual risk in the feature doc's
  `## Log`, scope a follow-up (the F4-F7 fetch, or the claim overlay below), or
  run the lane.
- **`accepted`** — requires recorded evidence for W1-W9 on `live` post-merge, or
  W1/W2/W4/W5/W6 on a disposable instance plus W3/W7/W8/W9 on live with a dated
  attestation. It is never reachable from shape, and never from a `disposable-full`
  run alone.
- **`rejected`** — any row refuted and reproducible: #119 reproducing under the
  corpus (W7), a mis-matched bundle set (W8), state lost across a restart (W3,
  W4), or a rootfs/identity contract that does not hold (W1, W2).

> **Next, in order.** (1) Pay the fetch debt F4-F7 — that alone converts three
> `unknown` surfaces into assertions. (2) Give the k3d lane a claim/StorageClass
> overlay so W1/W2/W4/W5/W6 can run without touching prod (the lane's own
> definitions install Cilium and Flux only; today the pod would sit Pending on two
> missing claims). (3) Run the lane and record its log. (4) Only then the live
> post-merge moment, with W3's pod delete and the W7/W8/W9 operator actions, and
> the attestation dated. Until step 4 lands, `unverifiable` is the verdict and
> `INCOMPLETE` is the phase.
