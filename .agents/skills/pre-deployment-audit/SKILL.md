---
name: pre-deployment-audit
description: "Trigger: pre-deployment audit, pre-merge gate, is this workload ready to reconcile, GO/NO-GO for one workload or PR, pre-reconcile review, audit before Flux picks it up, second opinion on a workload already authored. Composite read-only gate over 12 areas: verifies each authoring skill's output and aggregates one GO / CONDITIONAL GO / NO-GO with per-row owners. Zero edits."
license: Apache-2.0
metadata:
  author: "aner"
  version: "1.0"
---

# Pre-Deployment Audit

Scope: homelab repo only. Names, refs and shapes — never secret values.
Read-only: this skill emits verdicts, never manifests, never lanes.

## Activation Contract

Apply when a workload (or a one-workload PR) is **already authored** and the question is
"can this reconcile?" — not "what should we build?". One workload per run: name it first
(namespace + `app.kubernetes.io/name` + owning path under `apps/<app>/`). For a second
workload, rerun; never generalize a verdict across workloads.

Sibling boundary — the three never overlap:

| Skill | When | Output |
|---|---|---|
| `workload-decision-review` | BEFORE authoring | WHAT decisions + verdict table (feeds authoring) |
| **`pre-deployment-audit`** (this) | AFTER authoring, BEFORE reconcile | one aggregated GO / CONDITIONAL GO / NO-GO over 12 gates |
| `gitops-cluster-debug` / `gateway-upstream-triage` | AFTER reconcile, something is broken | diagnosis |

Not for: authoring any gate's artifact (each has an owner), cluster health sweeps, or
authoring a test plan (`docs/guides/testing-and-validation.md` owns the layers).

## Architecture: composite gate, reused owners

This skill owns **no doctrine**. Every gate reuses exactly one owner: a skill, a guide, an
ADR, or a `mise` task. The audit's contribution is the gate set, the verdict vocabulary, the
aggregation rule and the ownership handoff — nothing else.

Consequence, and it is the point: when an owner's rule changes, the fix lands in one file
and every audit follows without touching this skill. Restating an owner's threshold here
would rot and would let two documents disagree about the same rule.

**Provenance rule (hard):** a row whose verdict has no named owner — or whose named owner
skill/guide does not exist at the cited path — is `FAIL`. An assertion nobody owns cannot be
audited, and an unverifiable claim is the failure mode this whole skill exists to catch.

## Hard Rules

- **Zero edits, zero lanes.** Output is verdicts. Every `FAIL` returns to its owner lane;
  this skill does not repair, does not open branches, does not "quick-fix while auditing".
- **One workload per run.** Scope is fixed at G1; a row that proves something about a
  different object is `FAIL`, not "covered elsewhere".
- **Evidence, not assertion.** Every row quotes the command run and its observed result
  shape (count, exit code, key present/absent, rendered field). "Looks fine", "matches the
  convention" and "as far as I know" are not evidence.
- **Recount live, never trust a cached number.** Object totals, PVC/CNP/secret counts and
  feature-doc claims are re-measured in-session (anti-rot rule, owner:
  `workload-decision-review`). A number copied from a plan, a log or a previous run is stale
  until re-run.
- **Static gates never prove reachability.** A green manifest is a hypothesis. Anything that
  must cross a namespace boundary is judged by effect per the owner's live-proof gate, or
  marked `PROVISIONAL` with the exact command that would settle it.
- **No blind cluster reads.** Live checks run in the human shell (the sandbox has no
  kubeconfig); otherwise cached manifests are read and the row is `PROVISIONAL` — never
  silently upgraded to live truth, never run blind in CI.
- **Never print secret values** — SOPS content, `.data`, tokens, keyfile bytes. Names and
  paths only. A value sighted during the audit is an audit `FAIL`: stop and report.
- **Do not substitute for the owner.** A gate whose owner skill was never run is
  `PROVISIONAL` ("owner not exercised"), never a verdict this skill authors itself.

## Gate set (12, one owner each)

`Blocking?` column: whether the row participates in aggregation. Default blocking; an
`advisory` row is allowed only with the owner's recorded reason, and an advisory `FAIL` caps
the aggregate at `CONDITIONAL GO` — it can never reach `GO`.

| ID | Gate | Question | Owner (reused) | Blocking? |
|---|---|---|---|---|
| G1 | Scope + provenance | Is this exactly one workload, enumerated live? | `workload-decision-review` (anti-rot) | yes |
| G2 | Intent traceability | Does the decision trail exist and name owners? | `docs/conventions/deployment-intent.md` + `workload-decision-review` | yes |
| G3 | Envelope | Does the `HelmRelease` obey the envelope rules? | `helmrelease-baseline` | yes |
| G4 | Workload shape | Is `values:` legal for its vehicle, with real probes? | `app-template-workload` (+ `docs/conventions/app-template-values-subset.md`) | yes |
| G5 | Storage + backup | Class from SSOT, backup lane non-empty, floor met? | `storage` + `docs/guides/storage-management.md` | yes |
| G6 | Namespace + peers | Labels legal, conditional ones actually conditional? | `docs/guides/namespace-label-contract.md` + `design-cilium-policy` | yes |
| G7 | CNP / RED reachability | Is metrics reachability proven by effect? | `design-cilium-policy` | yes |
| G8 | Gateway / exposure | Attaches correctly; internal-only unless decided otherwise? | `docs/guides/gateway-backends-hierarchy.md` + `docs/conventions/website-exposure.md` | yes |
| G9 | Secrets | Names-only shapes resolve; nothing sensitive overrides? | `bao-operator` + `docs/conventions/external-secrets-contract.md` (ADR-088) | yes |
| G10 | Observability | 3 pillars × 5 stages, by effect? | `observability-audit` | advisory allowed |
| G11 | Strategy + blast radius | Honest strategy, sized impact, bounded outage? | `deployment-strategy-review` (+ `production-impact-sizing`) | yes |
| G12 | Validation + rollback | Observed validation, named rollback, base integrity? | `docs/guides/testing-and-validation.md` + `k3d-local-dev` + `scripts/check-base-integrity.sh` | yes |

### G1 — Scope + provenance

Fix identity once: namespace, app label, owning `apps/<app>/` path, target overlay. Recount
the object inventory the later gates will cite (HelmRelease, PVC/Cluster, CNP, ExternalSecret,
HTTPRoute, scrape objects) and report the counts with the command. Cached enumeration with no
live path → `PROVISIONAL`; two candidate workloads in one PR → `FAIL` (rerun per workload).

### G2 — Intent traceability

The change must carry either a pasted `deployment-intent.md` intent block or a recorded
decision verdict table (decision / verdict / evidence / owner). Missing for a new workload →
`FAIL`. Any row naming no owner → `FAIL` (provenance rule). Intent present but contradicted
by the manifests → `FAIL` citing both sides: the audit does not pick a winner between the
author's intent and the author's YAML.

### G3 — Envelope

Per `helmrelease-baseline`, cited not restated: source pinned in the sibling source file,
interval one of the owner's allowed values, CRD class stated with the owner's evidence rule,
zero NEVER keys, `upgrade.remediation` present or omitted with a recorded reason, and the
remediation budget's worst case bounded by the workload's tolerance. Read the rendered
manifest for the effective policy — a chart or `postRenderer` can move what `values:` said.
`flux build` / kustomize render must succeed and kube-linter be clean (owner's output
contract); a render failure is `FAIL` and stops later gates from being meaningful.

### G4 — Workload shape

Route by vehicle (ADR-113). `app-template` path → subset legality per
`app-template-workload` and `docs/conventions/app-template-values-subset.md`, plus probes on
real endpoints or a documented `PROBE EXEMPTION`. Vendor chart path → `values:` verified via
`helm show values` at the pin (ADR-065), never from memory. The owner's NEVER keys
(`ingress`/`route`, `networkpolicies`, `serviceMonitor`, `rawResources`, service-account or
secret material in `values`) present → `FAIL`.

### G5 — Storage + backup

Class name exists in `infrastructure/crds/system/storage-classes/storage-classes.yaml` (an
invented or bare name is `FAIL`); class choice and sizing follow the
`docs/guides/storage-management.md` decision tree; a CNPG `Cluster` carries the backup floor
(§5.5 — a Cluster without `barmanObjectStore` does not merge); the backup lane is non-empty
and its engine is the one the arbiter assigns (§5.3); never `local-path-delete` for primary
data; PVC lifecycle per ADR-098. Storage verdict without a paired backup verdict is `FAIL` —
the owner pairs them always.

### G6 — Namespace + peers

Every label on the `Namespace` appears in `docs/guides/namespace-label-contract.md` §2
(machinery labels come from the Kustomize transformer, never hand-written). Conditional
labels are the trap: `athanor.io/gateway` present **iff** the workload ships an HTTPRoute and
valued so the intended gateway's `allowedRoutes.namespaceSelector` actually matches (a wrong
or decorative value leaves routes silently unattached); `athanor.io/s3-client` iff RustFS is
consumed; `athanor.io/metrics-scrape` iff the scrape plane is opted in. Missing mandatory
`athanor.io/network-zone` fails closed and silent → `FAIL`.

### G7 — CNP / RED reachability

Policy authored by `design-cilium-policy` (its gate and lane forms, its selector rules). The
verdict must be by effect per that skill's live-proof gate — target UP **and** zero drops, or
`PROVISIONAL` with the exact settle command. A statically-green CNP claimed as reachable is
`FAIL`, not `PROVISIONAL`: that confusion is the documented failure mode, not an evidence gap.

### G8 — Gateway / exposure

The HTTPRoute attaches through the target gateway's `allowedRoutes.namespaceSelector`, so the
namespace value from G6 and the attachment claim must agree — inspect the gateway's
`allowedRoutes`, do not assume `All`. Internal-only is the default; public exposure requires
its recorded decision per `docs/conventions/website-exposure.md`, and an unrecorded public
route is `FAIL`. Workloads speaking HTTPS to Gateway-fronted endpoints carry the trust bundle
label and mount (ADR-070). Route hierarchy per `docs/guides/gateway-backends-hierarchy.md`.

### G9 — Secrets

Vehicle already decided by `workload-decision-review` — this gate checks the shape resolves,
not which vehicle. FORMA contract entries exist for every projected payload
(`contracts/contract.yaml`, `contracts/contract-allowlist.yaml`), the `ExternalSecret` refs
point at declared records with ADR-048 path shape, operator-owned credentials are read-only
mounts rather than ESO copies, and there are zero SOPS-encrypted files under `apps/`
(ADR-032). Run `mise run bao:audit` and cite its exit status; unrun → `PROVISIONAL`. Names
only throughout; a value sighted stops the audit.

### G10 — Observability

Run `observability-audit`'s 3 pillars × 5 stages for this workload and cite its verdict
table, not a summary. Keep the two planes apart: `athanor.io/scrape-target` on scrape objects
is discovery, `athanor.io/metrics-scrape` on the namespace is reachability — a `0/0` target
list and a `Policy denied` are different defects. `N/A` with a reason is first-class; a
missing dashboard is acceptable **only** with its recorded reason in the app README.
Advisory by default: observability debt blocks `GO`, never merges-by-itself.

### G11 — Strategy + blast radius

Cite `deployment-strategy-review`'s verdict read from the **rendered** object: single-writer
`RWO` stateful → the honest recreate strategy, `RollingUpdate` is `FAIL` there, and `RWX` is
only acceptable with the owner's written locks semantics. Require resources set (requests +
limits), a PDB consistent with the replica count (a PDB that outlives the only replica is
noise, not protection), and the outage window estimated **in minutes** by
`production-impact-sizing` — "a few seconds" is `FAIL`. That window, not the manifest, is
what the operator is being asked to approve.

### G12 — Validation + rollback

Observed validation at the layers the guide assigns (L1–L4 locally; L6 only with kubeconfig,
never blind in CI), citing the lane's real verdicts: `mise run testing:contract` and
`mise run testing:workload` — `INCOMPLETE` on either side is a gap, never an approval.
Changes not provable statically route through the `k3d-local-dev` disposable lane, and a
claim there must cite the run, not the intent. Then: a rollback trigger named (which signal
reverts: failed readiness, error-rate, migration state), the rollback command named
(`flux reconcile` / `helm rollback` and to which revision), and
`scripts/check-base-integrity.sh --base forgejo/main --all` green (plus
`scripts/check-adr.sh` when `docs/adr/` moved). "Rollback: git revert" alone is `FAIL` — a bad
image reconciling back is not a rollback path for a stateful workload.

## Verdict vocabulary (closed)

| Verdict | Meaning |
|---|---|
| `PASS` | Evidence satisfies the owner's rule; the evidence line is quotable. |
| `FAIL` | Evidence contradicts the owner's rule, or the row is unowned/unverifiable. Fix in the owner lane. |
| `PROVISIONAL` | Best available evidence is cached, derived or owner-not-run; the row names the exact command that settles it. |
| `UNKNOWN` | No evidence obtainable now; names what is missing and who holds it. Never a polite `PASS`. |
| `N/A` | Gate inapplicable, with the reason recorded. Never a silent skip, never used to avoid work. |

No sixth verdict. "Mostly fine", "probably", "LGTM" and "minor" are not verdicts; a
non-blocking problem is an `advisory FAIL` row with its reason.

## Aggregation (deterministic)

1. Any blocking `FAIL` → **NO-GO**. Any blocking `UNKNOWN` → **NO-GO** (no evidence is not
   evidence of readiness).
2. No blocking `FAIL`/`UNKNOWN`, but ≥1 blocking `PROVISIONAL` **or** ≥1 advisory `FAIL` →
   **CONDITIONAL GO**, and every proviso lists its settle command plus its owner lane. The
   condition is a sentence an operator can check, never "revisit later".
3. Every blocking gate `PASS` or `N/A`-with-reason, zero `PROVISIONAL`, zero advisory `FAIL`
   → **GO**.

The aggregate is computed, never argued: two runs over the same evidence produce the same
verdict. If a human wants to override, the override is recorded as a decision in the plan's
Log — the audit does not soften its own output to reach `GO`.

## Execution Steps

1. **Fix the scope** (G1): identity, owning path, overlay; recount the inventory live.
2. **Load only the owners in scope**: read each owner's Skill/guide/ADR once, at its cited
   path. Missing owner file → that gate is `FAIL` on provenance and the audit continues.
3. **Walk the gates in order, gathering evidence per gate.** Use `find`/`rg` scoped to
   `apps/<app>/`, `infrastructure/`, `docs/` with `--exclude-dir={.git,vendor,node_modules}`;
   render with `kustomize build` / `flux build` rather than reading intent.
4. **Emit the row table** (Output Contract) with `ID | Gate | Owner | Evidence | Verdict |
   Blocking?` — one row per gate, evidence quoting the command and result shape.
5. **Aggregate** per the rules above and state the verdict in one line.
6. **Hand off blockers**: each blocking `FAIL`/`PROVISIONAL` goes to its owner lane with the
   evidence that produced it — the audit assigns the lane, the parent/human decides to run it.
7. **Stop.** No edits, no lanes opened, no fixes applied while auditing.

## Output Contract

```
## Pre-deployment audit — <namespace>/<app> — <date>

Verdict: NO-GO | CONDITIONAL GO | GO

| ID | Gate | Owner | Evidence | Verdict | Blocking? |
|----|------|-------|----------|---------|-----------|
| G1 | Scope + provenance | workload-decision-review | `rg -l 'kind: HelmRelease' apps/<app>` → 1; PVC 0; CNP 2; ES 1 | PASS | yes |
| ... | | | | | |

Blockers (owner lane → evidence → what settles it):
- G5 storage — <owner lane>: <evidence line>; settles with `<command>`

Provisos (CONDITIONAL GO only): <condition, settle command, owner lane>
Advisory debt: <gate, reason, follow-up owner>
Open questions for the parent: <only genuine unknowns, never assumed>
Provenance: live <n> / cached <n> / rendered <n> / owner-not-run <n>
```

State live-vs-cached explicitly per row; the parent should never have to infer which evidence
would survive a cluster read.

## Anti-patterns (the audit smells it exists to catch)

- **Green because unrun.** A gate marked `PASS` whose owner skill never executed.
- **Borrowed numbers.** Object counts copied from the plan or a sibling document.
- **Static-as-live.** A rendered CNP, a declared label or a manifest presence read as
  reachability.
- **Ownerless verdict.** "Convention is fine", "looks standard" — unowned, therefore `FAIL`.
- **Scope creep.** Two workloads in one run, or a verdict generalized to "all stateful apps".
- **Softening.** Raising a gate's verdict to reach `GO` instead of recording the override.

## Promotion

Experimental. Reference case: the Matrix selfhost pilot (`odd/tasks/matrix-predeploy-audit.md`,
T1/T2) — a stateful, single-node, maintenance-sensitive workload whose GO decision needed the
window (G11) and the backup lane (G5) alongside the network (G7/G8) evidence. Promote to
stable on the third workload audited; demote or merge into `workload-decision-review` if two
consecutive runs find no gate that the authoring skills missed.

## References

Owners (cited, never restated):

- `.agents/skills/workload-decision-review/SKILL.md` — WHAT decisions + anti-rot + live-proof
  gate discipline.
- `docs/conventions/deployment-intent.md` — intent-block shape (G2).
- `.agents/skills/helmrelease-baseline/SKILL.md` — envelope (G3).
- `.agents/skills/app-template-workload/SKILL.md`,
  `docs/conventions/app-template-values-subset.md` — values shape (G4); ADR-113 vehicle,
  ADR-065 `helm show values` at pin.
- `.agents/skills/storage/SKILL.md`, `docs/guides/storage-management.md` — class/backup
  triage and §5.x floors (G5); ADR-145 `longhorn-strict-local`, ADR-047/052 buckets,
  ADR-098 PVC lifecycle.
- `docs/guides/namespace-label-contract.md` §2, `.agents/skills/design-cilium-policy/SKILL.md`
  — labels and policy (G6/G7).
- `docs/guides/gateway-backends-hierarchy.md`, `docs/conventions/website-exposure.md`,
  ADR-070 trust bundle — exposure (G8).
- `.agents/skills/bao-operator/SKILL.md`, `docs/conventions/external-secrets-contract.md`
  (ADR-088), `contracts/contract.yaml`, ADR-048 path standard, ADR-032 SOPS boundary (G9).
- `.agents/skills/observability-audit/SKILL.md` — 3×5 pillar audit (G10).
- `.agents/skills/deployment-strategy-review/SKILL.md`,
  `.agents/skills/production-impact-sizing/SKILL.md` (G11).
- `docs/guides/testing-and-validation.md`, `.agents/skills/k3d-local-dev/SKILL.md`,
  `scripts/check-base-integrity.sh`, `scripts/check-adr.sh` (G12).

Web precedents consulted while shaping this skill (not vendored; names kept greppable so
divergence stays visible): Anthropic's pre-deploy checklist practice for agent-authored
changes — one bounded gate set per change, evidence over assertion; and the Harness
deployment-readiness skill definitions — blocking vs advisory gates, and a readiness verdict
computed from gate results rather than narrated. This file's vocabulary and aggregation rules
are the local authority; those are sources, not standards.

- `docs/conventions/implementation-lanes.md` — which lane a returned blocker belongs to.
- `.agents/skills/homelab-vocabulary/SKILL.md` — canonical terms for the output prose.
