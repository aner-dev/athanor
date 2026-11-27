# T2 wiring — the pre-PR testing lane, local-only (S1)

Status: **wired locally, awaiting the k3d behavioural slice**. This slice adds the
entrypoint and the enforced lane order. It deliberately adds no CI job and no
cluster access anywhere: `.forgejo/workflows/pr-gate.yaml:41` states the charter
(no `flux diff`, no kubeconfig, no cluster access in any job), and a testing gate
that needs a cluster cannot live there.

Spec: `odd/tasks/testing-harness.md` S1 — "SIEMPRE, antes de crear el PR, DEBE
haber una fase de testing". S2/S3 (fixed checklist, per-probe offline-or-k3d
command) landed in T2's runner; this slice makes that runner part of the lane,
names it in the verifier registry, and writes down the order that enforces it.

## What changed

- `mise/tasks/testing/contract` (new, `755`) — thin wrapper: `exec
  scripts/check-testing-contract.sh "$@"`. It owns no checklist and no probe; it
  sets no `KUBECONFIG`, reads no kubeconfig, performs zero cluster reads, and
  passes `CONFORMANCE_CLUSTER` through from the lane (the runner defaults it to
  `none`). Exit codes propagate unchanged, so a lane step can branch on them.
- `mise.toml` — declares `testing:contract` (`file = "mise/tasks/testing/contract"`),
  under a section comment stating the two invariants: lane-local gate only, never
  a Forgejo workflow.
- `docs/conventions/verifier-registry.md` — one registry row for
  `testing-harness.md` S1/S2/S3 (evidence class `behavioral`, because the verdict
  is reachable only with a cluster; five of the seven probes carry a `static` half)
  with the blind spot spelled out, plus a new section "Where the testing contract
  runs (lane order)" that is the enforcement text.
- `odd/testing-harness/handoff/wiring.md` — this file.

## The lane order (the actual enforcement)

| # | Step | Vehicle | Declared lane |
|---|------|---------|---------------|
| 1 | Worktree | `mise run testing:contract` | `none` (default) |
| 2 | k3d | `mise run k3d:up` → `CONFORMANCE_CLUSTER=k3d mise run testing:contract` → `mise run k3d:down` | `k3d` |
| 3 | Push | `git push forgejo <branch>` | — |
| 4 | CI validation | `.forgejo/workflows/pr-gate.yaml` (L1/L2/L3, contract, inventories) | never declares one |
| 5 | Merge | `gt` PR, human-merged after a fresh-session review | — |
| 6 | Post-merge live testing | the reconciled cluster | `live` |

Step 1 is a start, not a finish: offline it reports `INCOMPLETE` (exit 2). Step 2
is the only place a pre-merge `PASS` is reachable. Step 4 proves manifests, never
behaviour, and must not gain a cluster or a kubeconfig to try.

## Evidence (observed in this worktree)

| Command | Observed |
|---|---|
| `bash -n mise/tasks/testing/contract` | `rc=0` |
| `mise tasks ls \| grep '^testing:'` | `testing:contract` listed with its description |
| `mise run testing:contract --help` | mise task help, `rc=0` (bare `--help` is mise's, not the runner's) |
| `mise run testing:contract -- --help` | the runner's usage text, `rc=0` |
| `mise run testing:contract` | `probes: 7 \| PASS 2 \| SKIP 5 \| FAIL 0` → `verdict: INCOMPLETE`, `rc=2` |
| `mise run testing:contract -- --bogus` | usage error, `rc=3` |

The `INCOMPLETE` run is the honest offline result, not a defect: P1/P2 pass
statically, P3–P7 skip for lack of a declared cluster. Nothing in this slice
executes a probe's behavioural half — `CONFORMANCE_CLUSTER=k3d` changes the report
text and still SKIPs, which is why the wiring is not yet a pre-PR gate in practice.

Note on arguments: mise forwards task arguments after `--` only, so the header of
`mise/tasks/testing/contract` says so; bare `mise run testing:contract --help`
shows mise's task help.

## Not touched, and why

- **No Forgejo workflow change.** `pr-gate.yaml` stays offline-by-charter; a
  `behavioral` verifier in CI is forbidden by verifier-registry rule 5.
- **No k3d run.** The behavioural halves still SKIP when a `k3d` lane is declared,
  so a cluster run would burn the lane without changing a verdict. That slice owns
  wiring P4/P5/P7 and adds its own evidence.
- **`tests/conformance/README.md` "Running it"** still shows the direct script
  invocation; naming `mise run testing:contract` there is a one-line follow-up
  outside this slice's edit surfaces.
- **`odd/tasks/testing-harness.md`** T2 line and Log stay as they are — the plan
  document is the parent's surface, not this worker's.

## Risks

- The gate is only as real as the lane: nothing yet refuses `gt pr create` when the
  last `testing:contract` verdict was `FAIL` or `INCOMPLETE`. Enforcement today is
  the documented order plus human review of the ODD doc.
- `mise run testing:contract` in a stale worktree runs whichever
  `scripts/check-testing-contract.sh` that worktree carries (AGENTS.md skill/CLI
  currency rule).
