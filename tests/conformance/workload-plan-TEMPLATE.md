# testing-plan — <feat> (<workload>)

> Template. Copy the body below into `odd/<feat>/testing-plan.md` on the feature
> branch — never edit this file into a plan, and never copy it into
> `apps/<app>/` or a skill (a per-workload vendored asset is the shape
> `odd/tasks/testing-harness.md` S4 forbids).
>
> Rules: [`docs/conventions/workload-conformance-standard.md`](../../docs/conventions/workload-conformance-standard.md).
> Envelope half is `tests/conformance/README.md` + `scripts/check-testing-contract.sh`
> — this plan never repeats it. Delete every `>` line once the plan is filled.

---

# Workload conformance plan — <workload>

- **Feature:** `odd/tasks/<feat>.md`
- **Engine / pinned version:** <engine> `<version the branch pins>` (`<path or chartRef:line>`)
- **Lane:** `L2-L3 local` | `instant` | `disposable-full` | `live` (`docs/conventions/implementation-lanes.md`)
- **Intake:** deployment-intent block <present at <path> | absent, full evidence chain>
- **Phase:** `T0 skeleton` | `post-exec full` — <date>

> T0 skeleton = written in the plan commit, before exec: workload, engine+pin,
> fetch targets as URLs, census rows `unknown`, assertions absent. post-exec full
> = after exec, **before `pr create`**: fetch log + census + `W#` assertions +
> verdict. A missing T0 skeleton is an exec-readiness gap; a missing full plan
> makes the pre-PR phase `INCOMPLETE`, never `PASS`.

## 1. Fetch log

Every assertion below cites a row here. No row, no assertion.

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | | L2 | | |
| F2 | | L2 | | |

> Order: (1) engine docs for the **pinned** version, (2) the upstream repo's own
> tests/CI, (3) documented failure modes, (4) testing best practices for the
> class, (5) terminology anchor. 1–3 are evidence; 4–5 shape the plan and are
> never cited as proof of this deployment. Caller: `scripts/fetch.sh search|scrape`;
> chain, fallbacks and quota rules: `.agents/skills/fetch-strategy/SKILL.md`.

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| health / readiness endpoint | unknown | |
| authenticated status/version endpoint | unknown | |
| self-hosted API schema or docs surface | unknown | |
| structured logs + settable level | unknown | |
| data model reachable over the API | unknown | |
| observable scan/reload trigger | unknown | |
| upstream test suite asserting the same thing | unknown | |

> `present` requires a source that names the surface **and** an assertion
> executable from outside the process. "The UI has a page for it" is not a
> surface — that is §6's fail-closed case.

## 3. Decoupling check

- **Fix locus of every assertion below:** application configuration, data or
  docs — never the `k8s-envelope`.
- **Envelope probes this plan is not repeating:** <P1–P7 names, with the half each
  one holds — e.g. "P7 proves the payload projects; W2 proves the app rejects a
  missing key">
- **Confirmed:** no assertion in this plan appears in P1–P7, and P1–P7 contain
  nothing this plan claims to prove.

> If a red assertion would be fixed in chart values, CNP, PVC/StorageClass,
> scrape shape, `ExternalSecret` or the backup lane, it belongs to `conformance`
> and must be deleted from here.

## 4. Assertions

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | | | | | | F1 | |
| W2 | | | | | | F1 | |

> `W#` consecutive, unique to this workload, never reused from another plan.
> `Command` is pasteable and read-only unless `Class` is `lane-mutation`
> (`instant`/`disposable-full`; live needs the human). `Expected` is an
> observable value — status code, row count, log field — never "works".
> `Class` ∈ `api-read` | `log-assert` | `lane-mutation` | `human-attest`.
> `Fetch` cites the fetch-log row(s) the assertion draws on (`F#`, §4.3: no fetch row, no assertion).
> Secret paths and env var names only; a command that would print a value is a
> defect in this row.

## 5. No testable surface (only when §2 says so — otherwise delete)

- **Verdict:** `NO TESTABLE SURFACE`
- **Absent surfaces:** <each candidate + the source or negative finding that decided it>
- **Fetch attempts:** <F# rows that were expected to supply a surface, and why each did not>
- **Ruled out explicitly:** <no API | browser-UI only | opaque binary | external dependency that cannot be exercised without real credentials>

> This block replaces §4 only when it is true. It never substitutes an envelope
> assert for an application assertion, and a prose step with no observable
> expected value is `human-attest` or it is not an assertion. Verdict is
> `unverifiable`, the phase is `INCOMPLETE`, and the gap goes to the human for an
> `## Log` decision or a scoped follow-up.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `accepted` \| `rejected` \| `unverifiable` |
| Assertions | <n passed / n failed / n not-run> |
| Unverifiable surfaces | <list or none> |
| Blocked assertions | <W# + why, or none> |
| Envelope verdict (not this plan's) | `scripts/check-testing-contract.sh` → `PASS` \| `FAIL` \| `INCOMPLETE` |
| Pre-PR phase | `<plan verdict> + <envelope verdict>` |

> The pre-PR testing phase is the pair, and `INCOMPLETE` on either side is not a
> pass (`docs/testing/principles.md`). Evidence stays in the plan and the ODD
> `## Log`; the PR body cites the pair, never a paraphrase of it.
