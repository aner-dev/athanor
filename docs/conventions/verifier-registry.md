# Verifier registry

One row per contract: which document states the rule, which script checks it,
what class of evidence the script produces, whether it gates or only signals,
and - the part that matters most - **what it cannot prove**.

A verifier that does not state its blind spot is a verifier whose PASS will
be over-read. Every row below therefore ends with the failure mode it does
NOT catch. When you need that evidence, the answer is a behavioural check
against the live cluster, not a stronger static script.

## Evidence classes

| Class | Meaning | Needs a cluster? |
|-------|---------|-------------------|
| `static` | The rule is fully decidable from the repo. | no |
| `static-with-unknowns` | The rule is decidable for repo-owned objects; chart-owned objects produce an `UNKNOWN` verdict that must be allowlisted. | no |
| `behavioral` | The rule is about what the running system does. | yes |

`static-with-unknowns` is not `static` with a softer edge. Its UNKNOWN
verdicts fail the gate unless they are registered in
[`tests/observability/unknown-allowlist.yaml`](../../tests/observability/unknown-allowlist.yaml)
with an owner and an expiry, and an expired entry fails.

## The registry

| Contract | Verifier | Evidence class | Gate/Signal | What it cannot prove |
|----------|----------|----------------|-------------|----------------------|
| [ADR-053 / ADR-055](../adr/053-adr-lifecycle-standard.md) — ADR lifecycle and governance | `scripts/check-adr.sh` | `static` | **Gate** (conditional: when `docs/adr/` changed) | That an ADR's *content* is true. It checks the status vocabulary, the one-status rule, bidirectional supersession links, filename/number agreement, number uniqueness and INDEX consistency - nothing about whether the decision it records was the right one. |
| [labels-taxonomy.md](../guides/labels-taxonomy.md) — closed world of label keys | `scripts/check-label-taxonomy.sh` | `static` | **Gate** | That a label is *used* correctly. It proves every key has a row, every enforced-policy key has a consumer, retired keys have no live use and every namespace carries a zone. It cannot prove the consuming selector selects what it was meant to. |
| [namespace-label-contract.md](../guides/namespace-label-contract.md) — namespace labels and zones | `scripts/check-namespaces.sh` | `static` | **Gate** | That the capability labels a namespace declares are load-bearing at runtime. It proves the enum, the capability allowlist, that no long-form selector points at a label nobody declares, and that the non-canonical short form is absent. It cannot prove the CNP that consumes them admits what it should. |
| [testing-and-validation.md](../guides/testing-and-validation.md) — every rendered kind has a vendored schema | `scripts/check-schema-coverage.sh` | `static` | **Signal** | That the schema is *correct*. It proves a vendored schema file exists for every rendered (group, kind, version), so kubeconform cannot silently fall back to a remote fetch. It cannot prove the schema matches the live CRD - a stale vendored schema passes. |
| [scrape-contract.md](scrape-contract.md) — four-layer scrape binding, lane labels, probe targets | `scripts/check-scrape-labels.sh` | `static-with-unknowns` | **Gate** | That anything is up, scraped, or received. It proves the discovery selectors match, that every lane label resolves to exactly its lane, and that a scrape's selector and endpoint port names agree with an in-repo Service. It cannot prove a chart-owned Service actually publishes the port name the scrape expects (UNKNOWN), nor that any target is alive. |
| [scrape-contract.md](scrape-contract.md) §4 — the inventory is the SSOT, and every job has a down rule | `scripts/check-vmrules.sh` | `static` | **Gate** | That the alert fires. It proves absence semantics survive (`up == 0` never appears without an `absent()` arm), that the alertgroup enum is closed, that alert names are unique across files, and that every inventory job has a down rule. It cannot prove the rule is evaluated, reaches the notifier, or that anyone reads it. |
| [tests/observability/expected-targets.yaml](../../tests/observability/expected-targets.yaml) — the inventory parses and is well-formed | `scripts/expected_targets.py` | `static` | **Gate** (via `check-vmrules.sh` and `check-scrape-labels.sh`) | That the inventory is *correct*. It proves the file parses under the flat-subset schema, that no key is missing or unknown, that the enums hold and that job labels are unique. It cannot prove the list matches reality - only the behavioural diff against `vmagent /targets` can. |
| [testing-harness.md](../../odd/tasks/testing-harness.md) S1/S2/S3 — the mandatory pre-PR testing phase over the fixed seven-probe `k8s-envelope` checklist | `scripts/check-testing-contract.sh` (via `mise run testing:contract`) | `behavioral` (four of the seven probes carry a `static` half; the verdict itself is reachable only with a cluster) | **Gate**, lane-local and pre-PR only — never a CI job | That the checklist is *sufficient*. It proves the seven probes that did run passed and that the list is still seven long, and it fails closed on a missing tool, inventory or verifier. A probe whose behavioural half is not yet wired SKIPs, so the best offline verdict is `INCOMPLETE` (exit 2), never `PASS`; and the runner reads no cluster of its own, because `CONFORMANCE_CLUSTER` is *declared* by the lane. It cannot prove an application behaves — that is `workload-conformance`, generated at runtime per workload in `odd/<feat>/testing-plan.md`, with no assertion shared with this checklist. |
| [testing-harness.md](../../odd/tasks/testing-harness.md) S4/S5 — the plan half of the same phase: the workload-conformance plan at `odd/<feat>/testing-plan.md`, and the two plan-side rules that were review-only until this row | `scripts/check-workload-plan.sh` (via `mise run testing:workload`) | `static` (one Markdown file; no cluster, no `kubectl`, no kubeconfig, no secret read, no network) | **Gate**, lane-local and pre-PR only — never a CI job | That the plan is *right*. It machine-checks the two rules `workload-conformance-standard.md` §9 listed as review obligations: **the plan file exists for the branch** (an absent plan, a stub or a `T0 skeleton` is `INCOMPLETE`, never a pass) and **the plan is filled** (full phase, no empty/placeholder assertion row, `W#` runs `1..n`, census answered, engine pinned, closed-set lane and evidence class; a malformed plan is `VIOLATION`). It cannot prove a command in the plan runs or is read-only, that an `Expected` value is the right one, that the §1 fix-locus test holds (an assertion duplicating the envelope half is a reviewer's read of the `Cannot prove` column), that a fetch-log source was fetched, or that a command printing a secret value is caught. A green here means *a filled, decoupled-by-construction plan exists* — never *the workload is accepted*. |
| [security-cadence.md](../testing/security-cadence.md) §Wire (kernel-range SIGNAL) — host-kernel CVE class as proxy | `scripts/check-kernel-range.sh` | `static` | **Signal** (proxy: in CI it measures the runner kernel, not the node) | That the node is patched. It proves the measured kernel is outside the recorded vulnerable ranges minus the baseline, and emits a one-rule SARIF artifact. It cannot prove the node's kernel — only a node-measured path plus baseline can promote it. |
| [security-cadence.md](../testing/security-cadence.md) §Wire (trivy-config SIGNAL) — IaC misconfigs over `apps/**` | `scripts/check-trivy-config.sh` | `static` | **Signal** (path-gated on `apps/**` content; fail-open) | That images are clean or the cluster is safe. It proves no NEW HIGH/CRITICAL `trivy config` finding exists in `apps/**` beyond the accepted baseline, and emits per-finding SARIF. It cannot prove image vulnerabilities (that is `trivy image`, admin-run), runtime behavior, or cluster state — only repo files. |
| [vaultwarden-verify-harness.md](../../odd/tasks/vaultwarden-verify-harness.md) T3 / S2-S7 — read-only post-merge verdicts for the merged Vaultwarden workload | `tests/scripts/test-vaultwarden-live-verdicts.sh` (offline RED/GREEN fixture: `tests/scripts/test-vaultwarden-live-verdicts-fixture.sh`) | `behavioral` | **Signal**, lane-local only — never a CI gate and never an eighth probe in `testing:contract` (fixed seven-probe list, `PROBE_COUNT_EXPECTED=7`) | No authenticated `200` or session validity, no WebAuthn, and no CNP admission/drop proof. W12 now records the measured post-merge host identity (`reserved:host` on 8080/TCP, 4470 bytes / 50 packets) and the `ingress` lane inert at 0 packets, retiring the earlier `ingress` expectation; it is still a policy-counter re-read, not a `policy-verdict` trace or a cluster-wide host-baseline audit. The edge `302` has a captured `Location`; the Secret probe is name-only, never keys or values. |
| [vaultwarden-verify-harness.md](../../odd/tasks/vaultwarden-verify-harness.md) S1/S5/S6/S11 — Markdown evidence consistency between the conformance plan and the tracker | `tests/scripts/test-vaultwarden-evidence-consistency.sh` | `static` | **Signal**, lane-local only; not wired into CI or `testing:contract` | That the recorded W10/W12 statuses are not mutually contradictory. It reads two Markdown files only: it cannot verify that the measured verdicts were real, that a FAIL was fixed, or that any live mutation was safe. |

## The behavioural gap

Everything above is static. None of it can answer the two questions that
actually mattered while the plane was dark:

- is the target up, and
- did the data arrive.

Those need the live cluster:

| Question | How it is answered | Where |
|----------|--------------------|-------|
| Which jobs resolve zero targets? | `vmagent /targets` diffed against the inventory | `scripts/check-vmrules.sh` cannot; the diff is manual/L6, see `docs/guides/testing-and-validation.md` |
| Is a target alive and scraped? | `up{job="X"}` | PromQL against the live VMSingle |
| Did an alert fire and reach the notifier? | `vmalert` `/api/v1/rules` + Alertmanager | live |
| Is the pipeline draining? | `vm_persistentqueue_bytes_pending` | live |
| Is a backup fresh, and is every volume actually enrolled in a job group? | `recurringjobs` + `volumes` + `backups.longhorn.io` | `scripts/lib/probe-p6-backup-freshness.sh` (`signal` — see below) |

The four probes that used to declare a lane without a command now carry one
(`scripts/lib/probe-p{3,5,6,7}-*.sh`) and run when their vehicle is declared. Two
rules travelled with them:

- **A vehicle is not a ladder.** `CONFORMANCE_CLUSTER=live` does not enable a
  `k3d` probe: the k3d scripts call the cluster-target guard, which refuses a
  live context by design, so enabling them under `live` would fail the run for a
  probe that was never allowed to start.
- **`gate` vs `signal`.** A gate that fails fails the run; a signal that fails is
  recorded, named in the verdict and does not block. A row may be a signal only
  when its red is debt another slice owns, or when its happy path has never run.
  Today `P6` and `P7` are signals: P6 measures 0 fresh backups over the volumes
  enrolled in a group (prior debt in `tests/conformance/p6-backup-baseline.txt`),
  and P7 cannot reach its own precondition in a lane that ships no apps. Each
  promotion condition is written beside the probe. `P5` was a signal until
  2026-11-18, when a real disposable lane passed all six of its steps; it is a
  gate now.

Until the branch lands on `main`, Flux reconciles `main` only, so the
behavioural column is unanswerable for branch content. The strongest
pre-merge substitute is `kubectl apply --dry-run=server` (server-side
admission of every rendered object) - it catches admission failures, and it
proves nothing about behaviour.

## Where the testing contract runs (lane order)

The pre-PR testing phase (`odd/tasks/testing-harness.md` S1) is enforced by
**lane position**, not by a CI job: CI runs with no cluster, no kubeconfig and no
`flux diff` on purpose (`.forgejo/workflows/pr-gate.yaml:41`), so a testing gate
that needs a cluster cannot live there. The order below is the enforcement, and
the steps are not reorderable:

| # | Step | Vehicle | Declared lane | What a verdict there means |
|---|------|---------|---------------|----------------------------|
| 1 | **Worktree** | `mise run testing:contract` and `mise run testing:workload` in the feature worktree | `CONFORMANCE_CLUSTER=none` (default) | The static halves run and their failures are real defects, and the plan half can reach `FILLED` here — it has no cluster dimension. The envelope half reports `INCOMPLETE` (exit 2), the expected offline outcome and **not** a pass: the phase has started, not finished. |
| 2 | **k3d** | the disposable lane: `mise run k3d:up`, then `CONFORMANCE_CLUSTER=k3d mise run testing:contract`, then `mise run k3d:down` | `k3d` | The behavioural halves of the probes that declare `k3d` may run. A `FAIL` here blocks the push. **Not** a guaranteed `PASS`: the ephemeral cluster ships no apps (`mise/tasks/k3d/validate`: Flux is installed but never bootstrapped), so a probe whose precondition is an in-cluster CRD exits 3 there — which is why `P7` is a `signal` and not a gate until the lane bootstraps. |
| 3 | **Push** | `git push forgejo <branch>` | — | The branch is published; nothing about testing is proven by the push itself. |
| 4 | **CI validation** | `.forgejo/workflows/pr-gate.yaml` (L1/L2/L3, contract and inventory gates) | none — offline by charter | Manifests render and validate. It never proves behaviour, and it never gains a cluster, a kubeconfig, or a `flux diff` to do so. |
| 5 | **Merge** | `gt` PR against `forgejo`, human-merged after a fresh-session review | — | PR merge is a human decision; the pre-PR verdict from step 2 is its testing evidence, not CI's green. |
| 6 | **Post-merge live testing** | the reconciled cluster | `CONFORMANCE_CLUSTER=live` | Answers the two questions with no offline equivalent — data arrival (P3) and backup freshness (P6) — plus `zero-trust-smoke.sh` on the datapath. Flux reconciles `main` only, so this is the first moment branch content can be observed running. |

Consequences worth stating plainly:

- **The pre-PR testing verdict is a pair, never one runner.** The phase
  (`S1`) is the envelope half (`mise run testing:contract`) **plus** the plan
  half (`mise run testing:workload`). The envelope proves plumbing and is
  cluster-bound; the plan proves a filled, application-shaped plan exists and is
  fully offline. `INCOMPLETE` on either side is a gap for the human, and a green
  on one side is never quoted as the phase.
- **One contract, two verifiers, no overlap.** The split is by *fix locus*, not
  by convenience: no assertion may appear in both halves
  (`workload-conformance-standard.md` §1), and neither runner reads the other
  half's file. Rule 1 below forbids splitting two *unrelated* contracts — this is
  the same contract checked where each half is decidable.
- **The worktree step never satisfies S1 on its own.** It runs the static halves
  and reports `INCOMPLETE`; only step 2 can turn that into `PASS`, so the k3d lane
  is not optional decoration in this order. The plan half is the exception: it is
  fully decidable offline, and `FILLED` there is a real verdict, not a start.
- **`CONFORMANCE_CLUSTER` is declared, never discovered.** No step may probe for
  a cluster, and the wrapper task sets no `KUBECONFIG` - it passes the lane's
  declaration through to the runner and propagates the runner's exit code
  unchanged (`0 PASS | 1 FAIL | 2 INCOMPLETE | 3 usage`).
- **Adding cluster access to a Forgejo workflow is out of bounds.** It would break
  the offline charter of every job and move a `behavioral` verifier into CI, which
  rule 5 below forbids.

### Docs-only exception (declared, never discovered)

A change whose diff touches nothing outside `docs/**`, `odd/**`, `.agents/skills/**`
and root-level `*.md` has no envelope half (nothing renders, no datapath) and no plan
half (there is no workload to plan). The pair still runs — and still reports
`INCOMPLETE`, because that verdict is what the worktree step emits and no docs change
can reach lane position 2. What the exception adds is the way to close it honestly,
not a way to silence it:

- the verdict is accepted only with the diff that proves the class, pasted in the PR
  body: `git diff --name-only <base>...HEAD`, and
- an explicit line in the same body: `Testing: N/A (docs-only) — <the command and its
  output>`.

The verdict **never** becomes `PASS`, and nothing in a runner may decide this by
itself: like `CONFORMANCE_CLUSTER`, the class is *declared* by the author and checked
by the reviewer against the pasted diff. A runner that inspects its own diff to skip
the phase is a gate that can silence itself — the failure this whole section exists to
prevent. No exit code is added: `0 PASS | 1 FAIL | 2 INCOMPLETE | 3 usage` stays the
contract.

Precedent (2026-11-14): PR #489, a postmortem plus six documentation edits, ran the
pair, reported `INCOMPLETE` on both halves and cited this class with its diff.

## Rules for adding a verifier

1. One contract, one verifier. If a script checks two unrelated contracts,
   split it.
2. Every row states its blind spot. A verifier without a blind-spot column
   is incomplete, not fine.
3. A new gate goes into `.forgejo/workflows/pr-gate.yaml` with the same
   rigour as an existing one - no cluster access, no `flux diff`, no apply.
   Lane-local pre-PR gates (no cluster reads of their own, exit 0/1/2/3) are the
   exempt class: they are enforced by lane order ("Where the testing contract
   runs"), never wired into CI.
4. A new `static-with-unknowns` verifier ships its allowlist in the same
   commit, or it ships empty and every UNKNOWN fails. An allowlist that is
   added later is a lie of omission.
5. A behavioural verifier is documented in
   [testing-and-validation.md](../guides/testing-and-validation.md) with its
   status (`planned` until it has proven itself), and it never runs in CI.
