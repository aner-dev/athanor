# Implementation Lanes

A **lane** is the blast radius a change is allowed to touch, declared on a feature
doc header and machine-checked. It exists so ceremony tracks consequence: a
convention typo and a new `CiliumNetworkPolicy` should not cost the same amount of
proof. The vocabulary is closed and enforced — `scripts/check-odd-plan.sh` (rule 7)
accepts only `Lane: (L2-L3 local|instant|disposable-full|live|none)`, the header
contract lives in `docs/conventions/odd-plan-standard.md` § Header metadata, and the
routing verdict per diff shape lives in `.agents/skills/k3d-local-dev/SKILL.md`
Decision Gates (link, never copy).

"The diff is docs-only" is a property of the **diff**, not a sixth lane. A docs-only
branch declares `Lane: L2-L3 local`; there is no `docs-only` lane value.

## The five values

| Lane | May touch | Who executes | Must prove before the work-unit commit |
|---|---|---|---|
| `L2-L3 local` | Docs, conventions, skills, values-only edits — no cluster-shaped artifact | Agent in the assigned worktree. No cluster lifecycle. | Branch-level gates (see matrix below) plus scoped L2/L3 only where the diff has manifest scope |
| `instant` | App manifests: a workload's `values.yaml`, `HelmRelease`, plain manifests | Agent in the assigned worktree, per-worktree bare-k3s cluster `<slug>-inst` (flannel default, no Cilium, no Flux bootstrap) | `kubectl apply --dry-run=server` + `kubeconform -strict` + smoke probe on the instant cluster |
| `disposable-full` | CNP / network policy, Flux structure, kustomize graph, SOPS wiring | Agent, with full hands inside an ephemeral k3d cluster (Cilium installed, Flux bootstrapped from the slice branch) — thrown away at teardown | `cilium-dbg preflight validate-cnp` green; `cilium connectivity test` stays INFORMATIONAL (2 known platform failures); render + schema |
| `live` | The live cluster, post-merge, single writer | Human writer; agent read-only | Read-only verification always; a mutation only under the per-operation ceremony (ADR-115 §4) |
| `none` | A plan whose diff carries no verifiable artifact (deferred, decision-only) | Nobody | A written justification in the header — an unjustified `none` is a plan defect |

Layer names come from `docs/guides/testing-and-validation.md`: L1 syntax (signal),
L2 render (gate), L3 schema (gate), Policy (signal), L6 server-side (planned, never
runs blind in CI).

## Gates per lane

The PR gate is `.forgejo/workflows/pr-gate.yaml`, and it runs `on: pull_request` for
**all paths** — deliberately not path-scoped. So a lane never changes what CI runs;
it changes which proof the lane **owns locally** before the work-unit commit.

| Gate | Real posture | What it proves |
|---|---|---|
| `branch-name` | GATE | The head ref matches the closed prefix vocabulary in `docs/conventions/branch-worktree-naming.md`, read from the base ref |
| `base-integrity` | GATE (`--ancestry` + `--tree-drift`); `--stale` is SIGNAL | The branch shares history with the base and the merge deletes no file the base still has (ADR-087) |
| `render` | GATE | L2: walker classification tests, kustomize build, payload contract |
| `schema` | GATE | L3: SOPS strip tests, kubeconform over rendered objects |
| `values-subset` | GATE | The app-template chart never renders a CNP from values |
| `adr-lint` | GATE, conditional on `docs/adr/` changes | ADR numbering, lifecycle, INDEX, base collision |
| `rule-contract` | GATE | Alert-rule absence semantics, closed alertgroup enum, inventory coverage |
| `scrape-contract` | GATE | Scrape labels, gate toolchain policy, scrape coverage wiring |

SIGNAL jobs (`continue-on-error: true`, never blocking, lane-independent):
`diagrams-drift` (path-gated), `lint-signal` (yamllint + kube-linter),
`schema-coverage`, `media-signal`, `toolchain-falsification` (path-gated).

**No gate is invented, weakened, or downgraded to make a small diff pass.** A lane
that finds a gate inconvenient reports that as a finding; it does not edit the flag.
Promotion and demotion are separate decisions with trial evidence.

## Inapplicable is not skipped

`scripts/validate-changed.sh` exits 0 for a branch that changes no manifest scope
(`:41-44` — no manifest changed at all; `:64-67` — changed manifests touch no
kustomization scope). That is a gate proven **inapplicable** — L2/L3 have nothing to
say about a diff that renders nothing — not a gate skipped. The distinction is
load-bearing:

`scripts/check-base-integrity.sh` is **branch-level**, not diff-level. `--ancestry`
and `--tree-drift` are GATEs and `--stale` is a SIGNAL, and they therefore bind
**every lane, including `L2-L3 local`**. A docs-only branch can still fork from an
unrelated history or drop files the base has, and that is exactly what they catch.

So, plainly: **`L2-L3 local` skips the cluster-shaped proof — k3d lifecycle,
render/schema, CNP validation — because none of it can prove anything about a docs
diff. It never skips base integrity, branch naming, vocabulary, or ADR lint.**
ADR-087 is the authority for base integrity.

## Authorization is a separate axis

A lane says how much proof a diff owes. It does not grant access.

- **ADR-115** owns the authorization split: read-only verbs (`get`, `list`,
  `describe`, `logs`, and named read-only in-pod admin CLI invocations) need no
  per-case grant; a mutation costs a per-operation ceremony that names the exact
  command and object and is recorded verbatim in the plan's log — one grant, one
  operation, never standing authority.
- **ADR-112** owns the host-plane carve-out (scoped debug capability, read-only doas
  wrapper allowlist). ADR-115 scopes the cluster plane and does not supersede it.

## How to declare a lane

1. Read the diff's blast radius: docs/values-only → `L2-L3 local`; app manifests →
   `instant`; CNP/network/Flux-structure → `disposable-full`; live cluster →
   `live`; nothing verifiable → `none`.
2. Put the value on the feature doc header: `Lane: <value> (why this lane for this
   diff)` — the check requires the value, the parenthetical is for the reader.
3. Changing the lane later is a plan change: say why in the `## Log`, and expect the
   proof obligation to move with it.

## References

- `docs/conventions/odd-plan-standard.md` — the `Lane:` header contract and the
  repo-wide standards index
- `.agents/skills/k3d-local-dev/SKILL.md` — routing verdicts and the validation loop
- `docs/guides/testing-and-validation.md` — L1–L6 and the scoped-gate doctrine
- ADR-087 (base integrity), ADR-112 (host plane), ADR-115 (exec lanes)
