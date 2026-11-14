# slice3-wiring — the plan half joins the pre-PR lane, locally (S1, S4, S5)

Status: **wired locally, offline-only**. This slice puts
`scripts/check-workload-plan.sh` — authored and `bash -n`-clean in the previous
slice — behind a mise task so the pre-PR phase is runnable as a *pair* with no
cluster and no CI change. It adds no Forgejo workflow step, reads no secret,
sets no `KUBECONFIG`, and pushes nothing.

Spec: `odd/tasks/testing-harness.md` S1 — *"SIEMPRE, antes de crear el PR, DEBE
haber una fase de testing"*. S4/S5 are the plan half that phase must include.
Procedure: `docs/conventions/workload-conformance-standard.md` §2, §3, §6, §9.
Lane order: `docs/conventions/verifier-registry.md` § "Where the testing contract
runs".

## What changed

| File | Change |
|---|---|
| `mise/tasks/testing/workload` | **new** (2101 B, `755`) — thin wrapper: `exec scripts/check-workload-plan.sh "$@"`. Owns no rule and reads no plan; sets no `KUBECONFIG`; forwards arguments verbatim; propagates exit codes unchanged (`0 FILLED | 1 VIOLATION | 2 INCOMPLETE | 3 usage`) |
| `mise.toml` | one entry, `[tasks."testing:workload"]` (`file = "mise/tasks/testing/workload"`), beside `testing:contract` in the testing section |
| `tests/conformance/README.md` | § "Running it" gains the two `mise run` one-liners and the pair statement: a pre-PR verdict is the envelope runner **plus** the plan checker, and `INCOMPLETE` on either side is a gap |
| `docs/conventions/verifier-registry.md` | new registry row for S4/S5 (`scripts/check-workload-plan.sh` via `mise run testing:workload`, class `static`, Gate) carrying the two plan-side rules **machine-checked**; lane step 1 names both tasks; two consequences state the pair and the by-fix-locus split |
| `odd/testing-harness/handoff/slice3-wiring.md` | this file |

`mise/tasks/testing/contract` and `scripts/check-testing-contract.sh` are byte-identical
to the base (`git diff -- mise/tasks/testing/contract` empty).

## The two plan-side rules, now machine-checked

`workload-conformance-standard.md` §9 listed them as review obligations, not
claims. They are claims now, and the registry row says so with its blind spot:

| Rule | Was | Now |
|---|---|---|
| the plan file exists for the branch | review at `pr create` (§2) | presence check — absent plan, stub or `T0 skeleton` is `INCOMPLETE` (exit 2) |
| the plan is filled (full phase, no empty assertion row) | review (§3) | `post-exec full` phase, no empty/`-`/`n/a`/placeholder cell, `W#` runs `1..n`, census answered, engine pinned, closed-set lane and evidence class — a malformed plan is `VIOLATION` (exit 1) |

Still review-only and outside this runner: the §1 fix-locus test (no assertion
duplicated across halves), whether an `Expected` value is the *right* one, and
whether a command prints a secret value.

## Pre-PR means both runners, and neither reads the other half

```sh
mise run testing:contract   # envelope half — cluster declared by the lane; offline verdict INCOMPLETE (exit 2)
mise run testing:workload   # plan half — one Markdown file, no cluster dimension at all
```

The envelope half is `behavioral` and only reaches `PASS` in the k3d lane; the
plan half is `static` and can reach `FILLED` in a bare worktree. So the worktree
step produces one real verdict and one start, and a green on one side is never
quoted as the phase.

## Evidence (observed in this worktree)

| Command | Observed |
|---|---|
| `bash -n mise/tasks/testing/workload` | `rc=0` |
| `mise tasks ls \| grep '^testing:'` | `testing:contract` and `testing:workload`, each with its description |
| `mise run testing:workload -- --help` | the runner's own usage text (mise banner shown, text identical to `scripts/check-workload-plan.sh --help`), `rc=0` |
| `diff <(scripts/check-workload-plan.sh --help) <(mise run testing:workload -- --help \| strip-banner)` | no differences — arguments forwarded verbatim |
| `mise run testing:workload -- --bogus` | runner usage error, `rc=3` — exit code propagates through mise unchanged |
| `mise run testing:workload` | `check-workload-plan: no odd/*/testing-plan.md on this branch` → `INCOMPLETE`, `rc=2` |
| `git diff -- mise/tasks/testing/contract` | empty — `testing:contract` untouched |

The no-argument run is the honest result, not a defect: this branch has no plan
file yet, so the plan half is `INCOMPLETE` by definition and the phase is a gap
the human resolves before `pr create`.

Note on arguments: mise forwards task arguments after `--` only. Bare
`mise run testing:workload --help` is mise's task help, not the runner's; the
task header says so, matching `testing:contract`.

## Not touched, and why

- **No Forgejo workflow change.** `pr-gate.yaml` stays offline-by-charter and
  gains no testing job; verifier-registry rule 5 keeps behavioural verifiers out
  of CI, and this slice needs no cluster at all.
- **No k3d run.** The plan half has no cluster dimension, so a cluster would not
  change its verdict.
- **`docs/conventions/workload-conformance-standard.md` §9** still says the two
  rules are review-only — see risks.
- **`odd/tasks/testing-harness.md`** task lines and Log stay as they are: the plan
  document is the parent's surface.

## Risks

- **§9 is now stale by one slice.** `workload-conformance-standard.md` §9's table
  still reads `no — review` for plan presence and the filled table, and its
  closing sentence calls them "deliberate follow-ups … not claims made here".
  Both are now machine-checked by `scripts/check-workload-plan.sh`. The file was
  outside this slice's edit surfaces, so the correction belongs to whoever owns
  it; until then the registry row and this handoff are the accurate statement.
- **Nothing refuses `pr create`.** Enforcement is the documented lane order plus
  human review; no hook blocks a `gt pr create` whose plan verdict was
  `INCOMPLETE` or `VIOLATION`.
- **mise adds its own failure line.** On a non-zero exit mise appends
  `[testing:workload] ERROR task failed` to stderr; the exit code and the
  runner's own output are unchanged, so a lane step branching on `$?` is safe,
  but a step matching stderr text must match the runner's lines.
- **Stale-worktree currency** (AGENTS.md): this task runs whichever
  `scripts/check-workload-plan.sh` the worktree carries.
