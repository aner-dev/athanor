# plan-check — `scripts/check-workload-plan.sh` (S4, S5)

Status: **authored, awaiting parent review** (offline script + this handoff; no
cluster, no secrets, no push). Spec: `odd/tasks/testing-harness.md` S4/S5.
Procedure: `docs/conventions/workload-conformance-standard.md` §2, §3, §6, §9.
Template read verbatim: `tests/conformance/workload-plan-TEMPLATE.md`.
Route: delegated (worker), one focused write thread inside the two authorized
paths.

## What changed

| File | Change |
|---|---|
| `scripts/check-workload-plan.sh` | **new** (670 L) — fail-closed, offline plan-side gate: presence + `post-exec full` phase + shaped §3 plan (fetch log, surface census, assertions, verdict) with no empty/placeholder row, and the §6 `NO TESTABLE SURFACE` block when the census finds no surface. Exit 0/1/2/3, `--help`, bash + awk/sed/grep only |
| `odd/testing-harness/handoff/plan-check.md` | this handoff |

Nothing else was written: no `mise` task, no workflow, no standard/TEMPLATE edit,
no plan file for a real workload (that is the runtime artifact).

## Which S# this covers

**S5** — *"crear un contrato estandarizado de un 'testing analisis' ANTES de cada
ODD, o despues del ODD exec pero ANTES del PR create … cree el `testing plan`
especifico para ese workload … TOTALLY DECOUPLED from the `testing baseline
contract`"*. Check: `plan vive en odd/<feat>/testing-plan.md` **separado**, T0
skeleton + post-exec full, cero asserts compartidos con baseline.

- The runner only ever looks at `odd/<feat>/testing-plan.md` — the S5 path, and
  by construction never at `tests/conformance/` or the envelope runner. Its
  default discovery is the glob `odd/*/testing-plan.md` (§2: one file per feature
  branch), so a plan parked under `apps/<app>/` or in a skill is invisible to the
  gate — which is the S4 prohibition, enforced by where the gate looks.
- It gates the two phases §2 defines: `T0 skeleton` is exec-readiness (verdict
  `INCOMPLETE`, never a pass) and `post-exec full` is the pre-PR artifact; the
  phase is read from the plan's own `- **Phase:**` line, so a branch cannot be
  promoted by accident.
- Decoupling is *not* re-checked here on purpose: the §1 fix-locus test is a
  reviewer's question (see blind spots). What the script proves is that the plan
  exists as a separate, filled artifact — the separation the spec asks for, not
  the semantic disjointness a reviewer reads for.

**S4** — *"Lidarr necesita un testing diferente a authelia, pero no puedo
vendorear una skill por los todos workloads"*. Check: ningun archivo
por-workload vendoreado en este feat; la rama especifica es runtime-generated.

- No per-workload asset was added, and the gate cannot be satisfied by one: it
  accepts one plan file per branch, with `## Workload: <name>` blocks **inside**
  it when a feature covers several workloads (verified: the multi-block fixture
  passes as one file). A file-per-workload layout, `apps/<app>/tests/`, or a
  skill `assets/` copy all fall outside the discovery glob and outside what the
  runner will read.

## What the runner checks (and its exit codes)

Per plan file, per `## Workload:` block when the file carries several:

1. **presence** — the file exists and has ≥5 non-blank lines (a stub is not a
   plan);
2. **phase** — exactly one of `T0 skeleton` / `post-exec full`, and it is the
   latter;
3. **shape** — `Fetch log`, `Testable surface census`, `Assertions`, `Verdict`
   sections with the columns §3/§4.2 fix (`Layer`, `Surface`+`Present`+`Evidence`,
   business question/command/expected/class/lane/cannot-prove, `Workload verdict`
   + `Pre-PR phase`);
4. **filled** — no empty, `-`, `n/a` or `<template placeholder>` cell; `W#` runs
   `1..n`; census answered (no `unknown`, evidence cited); engine pinned (not
   `latest`); lane and evidence class from their closed sets (§3, §5);
5. **§6** — a census with no `present` surface requires the explicit
   `NO TESTABLE SURFACE` block (`Absent surfaces`, `Fetch attempts`,
   `Ruled out explicitly` all filled) and the verdict `unverifiable`.

```
0  FILLED      every plan present, full-phase and shaped
1  VIOLATION   a plan exists but is malformed (missing section/column, empty or
               placeholder cell, unanswered census, §6 block missing or
               contradicted by an `accepted` verdict)
2  INCOMPLETE  plan absent, a stub, or still a `T0 skeleton`
3  usage       unknown argument, more than one path
```

Offline and inert by construction: no `kubectl`, no kubeconfig, no cluster or
network call, no SOPS/OpenBao read; the only file it opens is the plan itself
(which names secret paths and env var names only, §5). Verified by grep in
§Verification A. The script also never names an envelope probe: the plan side
stays decoupled in its own text, not just in its logic.

## TDD evidence

**Stated exception first, honestly.** The parent's authorized edit surface for
this task contains no test path, so no committed test file could be added; the
RED/GREEN evidence below is executed fixtures in a `mktemp -d` scratch tree,
recorded here instead of committed. The implementation was authored, then driven
by those fixtures — and the first RED pass caught **five real defects in my own
script**, each fixed before the GREENs below (recorded because it is the honest
order of events, not a claim of test-first authorship):

1. verdict cell extraction cut at the first `|` instead of the first *cell*
   boundary, so `Workload verdict` never parsed;
2. `read` in the verdict token loop was fed without a trailing newline, so bash
   dropped the last (only) line — the loop silently collected nothing;
3. an escaped pipe (`\|`, required by markdown for a real shell pipeline inside a
   command cell) shifted every column after it, misclassifying `Class`/`Lane`;
4. the `Assertions` section was required even when the §6 block legitimately
   replaces it (§6: "this block replaces §4 only when it is true");
5. header-field regexes assumed `- **Feature:**` but §3's own shape is
   `- feature doc: …`, so the multi-block (standard §3) form read as empty.

### RED — the gate must not pass what the contract forbids

| Fixture | Observed | Why it is the right failure |
|---|---|---|
| absent path | `rc=2` | `file does not exist (the plan is the pre-PR artifact, standard §2)` |
| zero-byte file | `rc=2` | `0 non-blank line(s): a stub, not a plan` |
| verbatim `workload-plan-TEMPLATE.md` (also run on the real repo path) | `rc=1` | `phase: names both phases … a plan is one or the other` |
| template with only `Phase:` filled | `rc=1` | placeholders + `fetch log row 1: column 'Source (URL / path)' is empty` + `census: '…' is still 'unknown'` + `assertions W1: column 'Command (exact, from repo root)' is empty` |
| valid plan with `T0 skeleton` | `rc=2` | `phase is T0 skeleton … the pre-PR phase needs post-exec full` |

Mutation probes on the filled plan (one defect each, all `rc=1`): empty
`Expected`; `Cannot prove` set to `-`; census `unknown`; `W2` renamed `W5`
(`out of sequence — expected W2`); engine `latest`; engine `<version the branch
pins>`; class `ui-click`; `Cannot prove` column renamed; `Pre-PR phase` row
deleted; `## 6. Verdict` deleted; all `F#` rows deleted; `Phase:` line deleted;
unescaped pipe in a command cell (fails closed on the shifted column).

§6 negatives: verdict `accepted` beside a `NO TESTABLE SURFACE` block → `rc=1`
`a NO TESTABLE SURFACE plan is 'unverifiable', never 'accepted' (§6)`; block and
census deleted while nothing is `present` → `rc=1` `the census finds no
'present' surface, so the plan must carry an explicit 'NO TESTABLE SURFACE'
block (§6)`.

### GREEN — the real shapes must pass

| Fixture | Observed |
|---|---|
| filled copy of the **real template shape** (template's own headings, columns, `>`-free body) | `rc=0` `PASS` |
| §6 shape: census all `absent`, block filled, verdict `unverifiable` | `rc=0` `PASS` |
| standard §3 shape: two `## Workload:` blocks in one file, disjoint assertions | `rc=0` `PASS` |

### PRESERVE / differential

Touched shared code: none. The script is new, calls no other repo script, and
nothing else in the tree invokes it yet (verified: no `mise` task, no workflow,
no README row references `check-workload-plan`). No existing command's behaviour
can therefore have changed; the differential step has nothing to compare.

Structural probes that did run: `bash -n` → `rc=0`; `--help` → `rc=0`;
`--bogus` → `rc=3`; two path arguments → `rc=3`; no argument on this branch (no
`odd/*/testing-plan.md` exists yet) → `rc=2` with the T0-skeleton starting point;
mixed block statuses → worst wins (one skeleton block in an otherwise full file →
`rc=2` naming `[Workload: beta]`; one malformed block → `rc=1` naming only that
block).

## Decisions taken here

1. **Absent/skeleton is 2, malformed is 1.** The parent's split is right and it
   is the same distinction the envelope runner makes: "not written yet" is a gap
   the human closes, "written wrong" is a defect the author fixes.
2. **Phase is read from the plan, not from git.** No `git` call, so the runner
   works in a dirty worktree, in CI, and on a pasted file. The cost: it cannot
   tell whether the skeleton commit *preceded* the exec — that stays the
   reviewer's read of the branch.
3. **`unknown` in a full-phase census is a violation, not a warning.** §3 says
   the full phase has the census *answered*; an unanswered row is exactly the
   retrofit the skeleton exists to prevent.
4. **The §6 block replaces §4, so §4 is optional when the block is present** —
   and the block is *required* the moment no surface is `present`. Both
   directions are checked; a plan cannot claim "no surface" while leaving the
   assertion table empty *and* omitting the block.
5. **A mixed plan (some `present` surfaces *and* a §6 block) is allowed** and only
   forced to verdict `unverifiable`. Whether a partial surface set is enough to
   assert on is a judgment call the standard leaves to the human; the script
   refuses to manufacture that verdict.
6. **Escaped pipes are parsed** (`\|`), because a real plan's command cell
   contains `curl … | grep` and a naive table split would misattribute every
   later column. An *unescaped* pipe is malformed markdown and fails closed.
7. **No probe IDs, no envelope names** in the script's text: the plan side never
   repeats the envelope half, and a grep for probe ids returns nothing.

## Verification

Offline, no cluster, no secrets, no push. Scratch: `mktemp -d` outside the
worktree (named in Risks).

```
# A. inert: no cluster call, no network, no secret path
grep -nE 'kubectl|kubeconfig|sops|bao|vault|curl|https?://' scripts/check-workload-plan.sh
17:#   - no cluster access, no kubeconfig, no `kubectl` — not even a version probe;   (comment only)
200:      # it inside the cell, so a plan with `curl ... | grep` does not shift every   (comment only)

# B. no envelope probe ids named
grep -nE '\bP[1-7]\b' scripts/check-workload-plan.sh
   (none)

# C. syntax + interface
bash -n scripts/check-workload-plan.sh          # rc=0
bash scripts/check-workload-plan.sh --help      # rc=0
bash scripts/check-workload-plan.sh --bogus     # rc=3
bash scripts/check-workload-plan.sh a.md b.md   # rc=3
bash scripts/check-workload-plan.sh             # rc=2 (no odd/*/testing-plan.md yet)

# D. the real template must not read as a plan
bash scripts/check-workload-plan.sh tests/conformance/workload-plan-TEMPLATE.md
FAIL  tests/conformance/workload-plan-TEMPLATE.md
  - phase: names both phases ('`T0 skeleton` | `post-exec full` — <date>'); …
rc=1

# E. the fixture matrix — 27 plan files: 5 contract REDs (absent, zero-byte stub,
#    verbatim template, template with only Phase: filled, valid T0 skeleton),
#    3 GREENs (template shape, §6 shape, §3 multi-block shape), 15 single-defect
#    mutation probes (one of them, mut-no-cannot-prove, is a no-op sed and is NOT
#    evidence), 2 §6 negatives, 2 multi-block status probes (mixed skeleton,
#    one malformed block). Every row's rc matched the tables above.
```

No line in the script or this handoff states a secret, a credential, a live
cluster claim, or a test result this session did not observe.

## Open items for the parent (outside this task's surface)

1. **Feature-doc bookkeeping is parent-owned.** `odd/tasks/testing-harness.md` is
   not in the authorized surface, so no `## Log` entry was added. Suggested
   content: `L5 (evidence): plan-side gate landed — scripts/check-workload-plan.sh
   (offline, exit 0/1/2/3), handoff odd/testing-harness/handoff/plan-check.md,
   contract standard §9 rows 2-3 now machine-checked; commit: <slice>`.
2. **`docs/conventions/workload-conformance-standard.md` §9 is now stale.** Its
   table says "plan file exists for the branch — **no**, review obligation" and
   "plan is filled … — **no**, review". Two of those four rows are now
   machine-checked. The remaining two (fix-locus decoupling, `unverifiable` when
   no surface) stay review-only, and §9's closing sentence ("the two plan-side
   checks … are deliberate follow-ups") has been fulfilled. Not edited here: the
   standard is outside the authorized surface.
3. **Wiring is a separate decision.** `mise.toml` and
   `mise/tasks/testing/*` are outside this surface, so the runner is not yet
   reachable as a task; `scripts/check-workload-plan.sh` is directly executable
   (`chmod +x`, mode 755). If the parent wants it in the pre-PR lane order next
   to `testing:contract`, that is a `mise` edit plus a
   `docs/conventions/verifier-registry.md` row (blind spot: shape only, no
   command ever executed).
4. **No real plan exists on this branch**, so the only integration proven here is
   against fixtures built from the real template shape. The first workload
   feature that writes `odd/<feat>/testing-plan.md` is the real end-to-end test;
   if its author uses headings the template does not have, the runner will name
   the missing section rather than pass silently — that is the intended
   fail-closed behaviour, not a bug, but it is worth watching on the first use.

## Risks

- Scratch fixtures live at `/tmp/gpmdRyRs/gaZn0G8a/tmp.bL8K82Lsms` (outside the
  worktree, `mktemp -d`); the parent should remove it — this worker does not run
  deletions. One fixture there, `mut-no-cannot-prove`, is a **no-op sed** (its
  expression did not match) and is *not* evidence; the real probe is
  `mut-renamed-cannot-prove`.
- The `\x1f` (unit separator) cell delimiter means a plan cell containing a raw
  US byte would misparse. Not a realistic markdown case; named for completeness.
- `check_row_filled` reports the header cell text for column naming, so a plan
  whose header cell is itself a placeholder produces an ugly-but-correct message.
