# Workload Conformance Standard

The **application half** of the pre-PR testing phase: an acceptance plan generated
at runtime for exactly one workload, from that engine's own docs and its own
testing practice. Contract: `odd/tasks/testing-harness.md` S4/S5. Vocabulary:
[`workload-conformance`](ubiquitous-language.md) — this file adds procedure, it
re-decides nothing.

It owns one artifact — `odd/<feat>/testing-plan.md` — and one gate: a workload PR
does not reach `pr create` with the plan absent, unfilled, or green-by-assertion.
The envelope half is somebody else's, and stays that way (§1).

## 1. Two halves, opposite rules

| | `conformance` | `workload-conformance` |
|---|---|---|
| Object | the `k8s-envelope` | what the application does |
| Shape | one fixed list, every workload | one plan, one workload, generated |
| SSOT | [`tests/conformance/README.md`](../../tests/conformance/README.md) + `scripts/check-testing-contract.sh` (P1–P7) | `odd/<feat>/testing-plan.md` (W1…Wn) |
| Stable across workloads | yes, by construction | no, and a plan that repeats another workload's assertions is a defect |
| Vendored | never per workload | never per workload — generated at plan time |
| Verdict | `PASS` / `FAIL` / `INCOMPLETE` | `accepted` / `rejected` / `unverifiable` |

**Decoupling rule (S5: "TOTALLY DECOUPLED").** No assertion may appear in both.
The operative test is **fix locus**, not wording: *if the fix for a red assertion
would live in the `k8s-envelope` — chart values, CNP, PVC/StorageClass, scrape
shape, `ExternalSecret`, backup lane — the assertion belongs to `conformance` and
must be deleted from the plan.* Envelope asserts are exactly P1–P7; naming one in
a plan is a duplication, including "re-check after the app starts".

What the plan may do with the envelope: **name** the probe it is not repeating.
Every assertion's `cannot prove` column says which envelope probe holds that half
("P7 proves the payload projects; W2 proves the app rejects a missing key").

## 2. Where and when

One file per feature branch: `odd/<feat>/testing-plan.md`, where `<feat>` is the
stem of `odd/tasks/<feat>.md` (the ODD feature document for this branch). Not
under `tests/`, not under `apps/<app>/`, not in a skill's `assets/`.

A feature that covers several workloads carries one `## Workload: <name>` block
per workload in the same file. Never one file per workload (that is the vendored
shape S4 forbids, wearing a plan's clothes).

| Phase | When | What exists | Fail-closed if absent |
|---|---|---|---|
| **T0 skeleton** | in the plan commit (#1), before any exec | workload named, engine + pinned version, fetch targets listed (URLs), census rows present and every one `unknown`, assertions absent, open questions | the branch is not exec-ready; the testing analysis was not done before the decision it judges |
| **post-exec full** | after exec, **before `pr create`** | fetch log filled with layers/dates, testable-surface census answered, W1…Wn assertions with exact commands, verdict | the pre-PR testing phase is `INCOMPLETE`, never `PASS` |

Both phases are mandatory; the skeleton is not a draft to be replaced by
"the tests I ran". Its purpose is that the analysis cannot be retrofitted to the
result: the questions and the sources were written down before the work, so a
plan whose assertions all happen to pass the thing that was just built is visible
as what it is.

The plan is released with the PR (same branch, same PR). It is not posted on the
PR, not pasted into chat, and not rewritten after merge.

## 3. What the full plan contains

```
## Workload: <name>            (repeat per workload)
- engine / pinned version     (version the image pin or chartRef declares, never "latest")
- feature doc                  odd/tasks/<feat>.md
- lane                        L2-L3 local | instant | disposable-full | live (docs/conventions/implementation-lanes.md)
- intake                      deployment-intent block present? (docs/conventions/deployment-intent.md)

### Fetch log
| source | layer | fetched | what it decided |

### Testable surface census
| surface | present | evidence |

### Assertions
| W# | business question | command (exact) | expected | class | lane | cannot prove |

### Verdict
| workload verdict | unverifiable surfaces | blocked assertions |
```

Field rules:

- **Engine + pinned version.** Docs for the version the branch pins. A
  `/api/v3/...` endpoint that exists only in a newer upstream release is not
  evidence about this cluster. Unknown pin → say `version-unpinned` and prefer
  assertions on the documented-stable surface.
- **Fetch log.** One row per source actually read at plan time, with the layer it
  came from (`L0`–`L3`, §4). A row citing a search snippet is a lead, not a row.
- **Testable surface census.** Every candidate surface found (§4.2) marked
  `present` / `absent` / `unknown`, with the file or doc that says so. This table
  is what makes §6 fail-closed auditable instead of rhetorical.
- **Assertions.** `W1…Wn` consecutive, no reuse across workloads. The command is
  exact and pasteable — relative to the repo root, no shell variables holding
  secret values, no `kubectl exec` into a shell to type things by hand.
  `expected` is an observable value (status code, counted rows, log field), not
  "works". `cannot prove` is mandatory: an assertion whose blind spot is unstated
  will be over-read, exactly like a verifier without a blind spot
  ([`verifier-registry.md`](verifier-registry.md)).
- **Verdict.** Per workload §5; the phase verdict is the pair (plan verdict +
  `scripts/check-testing-contract.sh` verdict).

## 4. The fetch pass (runtime, per workload)

Run through `fetch-stack` as the [`fetch-strategy`](../../.agents/skills/fetch-strategy/SKILL.md)
skill defines it — cache → primary source → local extraction → private search,
paid last and at budget zero. The skill owns the chain, its fallbacks and its
quota rules; this file owns only *what must be learned*. Preferred caller:

```sh
scripts/fetch.sh search "<engine> API health endpoint"
scripts/fetch.sh scrape <upstream-docs-url>
```

### 4.1 What to fetch, in order

| # | Target | Why it must be answered before an assertion is written |
|---|---|---|
| 1 | The engine's **own docs** for the pinned version: API reference, config reference, admin/status endpoints | gives an endpoint that is documented for *this* version instead of one guessed from the UI |
| 2 | The upstream **repo's own tests and CI** (`tests/`, `integration_tests/`, `.github/workflows/`, `Makefile` test targets) | the engine's authors already decided what "working" means; a plan that contradicts them is the plan's bug |
| 3 | The engine's **documented failure modes** (trusted proxies, `X-Forwarded-*`, base URL/subpath, cookie domain, file ownership, DB lock) | those are the assertions worth writing: the ones whose absence in the plan is how the deploy looked green and behaved broken |
| 4 | **Testing best practices** for a service of this class (health vs readiness, black-box over unit, API-level over UI-level, fixture data) | keeps the plan black-box and small; a plan that needs the app's internals is really a unit test in the wrong repo |
| 5 | Objective terminology anchor (ISTQB *acceptance testing*; CNCF conformance programme) — cited, not restated | keeps the verdict vocabulary upstream; `docs/conventions/ubiquitous-language.md` holds the citations |

Order matters: 1–3 are primary sources and can be cited as evidence; 4–5 inform
shape and vocabulary and are never cited as proof that *this* deployment works.

### 4.2 Testable-surface census, from those docs

Mark each present / absent / unknown with the source that decided it:

- health / readiness endpoint the engine documents (`/api/health`, `/healthz`, `/ping`)
- an authenticated status or version endpoint (`/api/v1/system/status`)
- a self-hosted API schema or docs surface (`/swagger`, `/api/docs`, `/openapi.json`)
- structured logs and a settable level
- a self-describing data model reachable over the API (libraries, items, counts)
- a documented config-reload or scan trigger whose effect is observable
- an upstream test suite or CI job that boots the app and asserts the same thing

A surface is `present` only when a source names it **and** the assertion it feeds
is executable from outside the process. "The UI has a page for it" is not a
surface — see §6.

### 4.3 Recording

Every assertion points back to a fetch-log row. No fetch row, no assertion: an
assertion whose surface was never looked up is a guess with a command attached.
Machine-checked: the assertions table carries a `Fetch` column citing `F#` rows,
and `scripts/check-workload-plan.sh` fails a `W#` with no `F#` citation or with a
dangling one (no such row in the fetch log).

## 5. Evidence classes and lanes

A plan assertion is read-only unless it declares otherwise.

| Class | What it does | Allowed on |
|---|---|---|
| `api-read` | authenticated GET against the app's API; credential read from the process env at run time (ESO-projected, name only) | any declared lane |
| `log-assert` | a structured line/field appears after a natural operation (startup, scan) | any declared lane |
| `lane-mutation` | one declared, idempotent, self-reverting action (trigger a search, import a fixture, force a scan) **that never touches canonical data or the live cluster** | `instant` / `disposable-full` only; live needs the human |
| `human-attest` | an operator-visible outcome an agent cannot observe (browser OIDC round-trip, redirect chain, rendered UI) | recorded as `attested (who, when)`, never as agent-observed green |

Lane taxonomy, who executes it and what it may touch:
[`implementation-lanes.md`](implementation-lanes.md). A plan never runs a
`lane-mutation` on the live cluster and never claims `attested` evidence itself —
`unverifiable` with a human-attest follow-up is the honest verdict.

**No secret values.** Plans name secret paths and env var names only
(`docs/conventions/external-secrets-contract.md`); a command in the plan that
would print a value is a defect in the plan, not a step to run carefully.

## 6. Fail-closed: the engine has no testable surface

The failure mode this rule exists for: a plan that "tests" by asserting what it
can see (pod is Running, logs are quiet, the ingress returns 200) and calls it
acceptance. That is `conformance` restated — §1's prohibited duplication — and it
proves nothing about the application.

**Testable surface absent, declared.** The plan records `NO TESTABLE SURFACE` for
that workload, with, at minimum:

1. the surfaces census (§4.2) showing `absent` per candidate, each with the
   source or the negative finding that decided it;
2. the fetch log for the two attempts a reasonable reader would expect
   (engine docs, upstream repo tests) and why each failed to supply a surface;
3. what was ruled out explicitly — "no API", "only a browser UI", "opaque binary
   with no status surface", "single external dependency that cannot be exercised
   without real credentials".

**Verdict, then, is `unverifiable`** — never `accepted`. The pre-PR testing phase
is `INCOMPLETE` (the runner's own meaning: "not tested yet", not "fine"), and the
gap goes to the human, who either accepts the residual risk in the ODD `## Log`
or scopes a follow-up (a fixture lane, an upstream-supported test hook, a
`lane-mutation` against a disposable instance).

Two forbidden repairs, both of which have bitten this repo's tooling already:

- **Downgrading to an envelope assert.** "The PVC binds" is P5; it is not the
  acceptance of this workload, and writing it under a plan heading does not make
  the plan non-empty.
- **Unwiring the assertion into prose.** A step with no observable expected value
  ("check that the import looks correct") is `human-attest` or it is not an
  assertion. It never counts toward `accepted`.

## 7. Worked contrast: Lidarr vs Authelia

Same `conformance` suite — one `k8s-envelope`, one set of P1–P7 — and two plans
that share no assertion. Lidarr is the media-manager class (`arr-music` skill:
`/data` single filesystem, hardlink import, `media-library` RO to Navidrome);
Authelia is the `identity-plane` (ADR-119, `docs/conventions/ui-authentication.md`).

| | Lidarr | Authelia |
|---|---|---|
| Envelope (identical, P1–P7) | chart renders, scrape selector resolves, CNP admits, PVC binds on `longhorn-media-*`, backup lane, ESO projects the app secret | same seven, different values |
| Business question | does it search, decide and **import** an album correctly? | does it answer the authz question correctly, and does a route stay closed when it should? |
| Fetch (1–3) | upstream API docs for the pinned *arr version; `Lidarr/src/...` integration tests; documented import/hardlink and musicbrainz failure modes | Authelia docs for the pinned version (ext-authz contract, session cookie, `access_control` ordering); its integration suite; documented Envoy-vs-Cilium differences |
| Typical assertions | `GET /api/v1/system/status` authenticated (and 401 unauthenticated); indexer search through Prowlarr returns ≥1 release for a fixed query; an imported album lands under `media-library` as a **hardlink** (same inode, one filesystem) and Navidrome sees it; renaming stays Lidarr-only | `GET /api/authz/ext-authz/` `200` with a valid session and `401`/`302` without; OIDC discovery + token round-trip for one client; policy precedence — a more specific `access_control` rule wins over the catch-all; the never-protect list stays open (Forgejo git API, registry, `bao`) |
| Mutation | `lane-mutation` on a disposable lane: one search, one fixture import | `lane-mutation` only for the break-glass revert; otherwise reads |
| Typical false green | "pod Running + PVC bound" (P5 restated) while the import copies instead of hardlinking and fills the disk | "route returns 200" while the filter is attached to a **different rule** of the same route — the open rule is the hole |
| Cannot prove | that the tracker admits real traffic (that is `seed-obligation`/`torrent-provider` work), nor media quality (FLAC verification is its own skill) | that the browser session survives a real IdP round-trip — `human-attest`, not agent-observed |

Read the two columns as the shortest statement of the decoupling rule: nothing in
either plan could be fixed by editing a manifest in the other's envelope, and no
assertion appears in both.

## 8. Prohibitions

- **No vendored per-workload test asset** (S4) — not a skill, not a script, not a
  fixtures directory, not an `apps/<app>/tests/`. If a plan wants one, the plan is
  wrong: either the check is envelope (`conformance`) or it is a command.
- **No assertion duplicated across the two halves** (§1 fix-locus test).
- **No plan without a T0 skeleton** in the same branch: the phase exists to be
  seen before the result, not after it.
- **No secret values** in the plan, its commands, its evidence, or the PR.
- **No plan claiming a lane it did not run**, and no `accepted` verdict built on
  `unverifiable` surfaces.
- **No `smoke`** naming a behavioral suite of this class
  ([`ubiquitous-language.md`](ubiquitous-language.md)).

## 9. Enforcement state (honest)

| Rule | Machine-checked today | Where |
|---|---|---|
| envelope half runs, fail-closed | yes | `scripts/check-testing-contract.sh` (exit 0/1/2/3) |
| plan file exists for the branch | yes | `scripts/check-workload-plan.sh` via `mise run testing:workload` (exit 0/1/2/3) |
| plan is filled (full phase, no empty assertion row) | yes | `scripts/check-workload-plan.sh` via `mise run testing:workload` |
| every assertion cites its fetch-log source (§4.3) | yes | `scripts/check-workload-plan.sh` via `mise run testing:workload` (`Fetch` column, `F#` must exist in the fetch log) |
| no assertion duplicated across halves | **no** — the fix-locus test is a reviewer's question | this file, §1 |
| `unverifiable` recorded when no surface exists | **no** — review | this file, §6 |
| every conformance probe carries a behavioural command | yes | `scripts/check-testing-contract.sh` — a row without one is reported `NOT WIRED`, never a silent PASS |
| a probe whose red is prior debt does not block the branch | yes, by declaration | the row's `class` field (`gate|signal`); a signal is named in the verdict and never counted as a pass. Promotion condition lives with the probe's baseline |

The three plan-side checks (file presence, filled assertion table, and the
§4.3 fetch-link) landed as `scripts/check-workload-plan.sh` (`mise run testing:workload`). A green
`check-testing-contract` still says *the envelope is proven*, never *the workload
is accepted* — pre-PR is the pair, and the plan is what the reviewer reads to see
the difference.

## Related

- `odd/tasks/testing-harness.md` (S1–S7, the contract) — `docs/testing/principles.md`
  (testing is a requirement; gate/signal/planned) — `docs/guides/testing-and-validation.md`
  (L1–L6 layers).
- `.agents/skills/workload-decision-review/SKILL.md` (the envelope census this
  plan must not repeat) — `.agents/skills/fetch-strategy/SKILL.md` (the fetch chain).
- Template: [`tests/conformance/workload-plan-TEMPLATE.md`](../../tests/conformance/workload-plan-TEMPLATE.md).
