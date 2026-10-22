# ODD: VictoriaMetrics round fix — make `feat/victoriametrics` shippable, slice by slice

**Status:** **R3/R4 invalidated 2026-10-22 (session 2).** The record below is kept as measured; the false
claims are corrected in place and the measured recovery plan is §8. **Read §8 before executing anything.**
**Parent feature:** `odd/tasks/victoriametrics-foundation.md` (the work that produced this branch).
**Worktree:** `~/workspaces/homelab.feat-victoriametrics`
Branch `feat/victoriametrics` @ `ffa676bc`, plus the commit that adds this file. The plan is bookkeeping:
it never rides a slice branch and never reaches `main` on its own.
**Reading this plan from a slice worktree:** the slice worktree is cut from `forgejo/main` and does **not**
contain this file. Read it read-only from the feature worktree path
`~/workspaces/homelab.feat-victoriametrics/odd/tasks/victoriametrics-round-fix.md`, and do not copy it into the
slice branch.
**Target base:** `forgejo/main` @ `788e5e0a` — moved twice since this plan was authored (`3f2c3948` → `f9250928`
→ `788e5e0a`). Every cut takes the tip of `main` at cut time, never this number.
**Remote:** `forgejo` (canonical). `github`, `github-backup`, `origin` are mirrors — never push feature work there.

**Authorized by:** user, 2026-10-22 — "crea un ODD de round fix plan .md en sí, para ser ejecutado".
This document authorizes planning and local git work on the branch. **Push, PR creation and merge stay a
user order** (§2 G-3). No cluster mutation is authorized by this document.

**Route:** `delegated-direct` for any block that touches 2+ non-trivial files; `direct-inline` for single-file
edits and read-only measurement.
**Delegation precondition:** the parent feature ran direct-inline because both subagent types failed on
2026-10-20 (`Model unavailable: opencode/muse-spark-1.3-contributor-free`). Re-test ONE explore subagent at
R0.4. If it still fails, work direct-inline and record the routing defect in §7; do not silently skip the
writer trigger.

**TDD:** disabled — inherited from the parent document, same reason (manifests, shell and git plumbing; no
runner gives a meaningful RED). Verification is static gates plus pasted command output. Do not invent RED
evidence.

**Delivery strategy:** `feature-branch-chain`, inherited and **re-cut in R2**. The review unit is a slice
(`PR-1a` … `PR-5`), never the accumulated branch.

**Launch gate:** every task closes with a pasted command result. An assertion without a pasted result is not
evidence. If kubeconfig is unavailable in the executing session, hand the command to the user and mark the
task PENDING — never claim a live result unseen.

**Scope:** `odd/tasks/**`, `docs/conventions/llm-usage-tracking.md` (one loose edit), slice-branch construction
from `forgejo/main`, static gates, PR bodies, and the post-merge live proofs the parent document left PENDING.

**Explicitly OUT:** any new observability design change; any edit to `feat/llm-usage-observability` (PR #83,
see G-1); `kubectl apply` of hand-edited manifests; reading or printing secret values; rewriting the history of
`feat/victoriametrics`; re-litigating decisions B1–B11 of the parent document.

---


## Problem


### 1.1 Measured state (2026-10-22) — the five blockers

| # | Blocker | Evidence (command → result) |
|---|---|---|
| B-1 | **No PR, no push** | `git rev-parse @{u}` → `fatal: no upstream configured`. `git ls-remote --heads forgejo \| grep -i victoria` → only `feat/victoriametrics-localpath`, `fix/forgejo-metrics` (different SHAs). Open PRs: `#107`, `#83`, `#14` — none is this branch |
| B-2 | **48 commits behind** | `git rev-list --left-right --count forgejo/main...HEAD` → `48  38`. `scripts/check-base-integrity.sh --base forgejo/main --all` → ancestry PASS, tree-drift PASS, warning "rebase onto it (or merge it in) before the PR lands" |
| B-3 | **Conflict candidates** | same script: `docs/adr/INDEX.md`, `.forgejo/workflows/pr-gate.yaml` changed on both sides since `ddb1293b` (main: `#102` gate sentinel, checkout vendoring, ADR-095 renumber) |
| B-4 | **Dirty tree** | `git status --porcelain` → ` M docs/conventions/llm-usage-tracking.md` (12+/6−, a supersede note) |
| B-5 | **Live proofs PENDING** | parent doc §"Blocker L": T0 and T3 unchecked; T3.8 `/targets` diff and T5.4 restore RTO need the branch on `main`, because Flux reconciles `main` only |

Static gates **are** green on the current tree (measured, not asserted):
`check-base-integrity` PASS · `check-adr` PASS (92 ADR files) · `check-scrape-labels` PASS (14 UNKNOWN, not
counted as OK) · `check-vmrules` PASS (87 rules, 1 known baseline finding, 0 new).

### 1.2 Three defects the review found in the parent plan itself

**S-1 — the slice table is stale: it would ship the reviewed defects back.**
`PR-1a` is defined as `6ec4577f~1..8282dd8e` (4 commits). The review round 2 fixes landed **after** that
boundary and touch exactly the `PR-1a` files: `158e0541` (memory request above the working set, R5/R6/R9) and
`0806589c` (`infra-operations` instead of `infra-foundation`, R10). Built as written, `PR-1a` would land
`requests.memory: 512Mi` and the priority class the review rejected — the exact findings it claims to close.
`ae98eb95` (correct the sizing citation in the same manifest) has the same problem.

**S-2 — the slices are not independently mergeable, in any order.** Proven by file provenance
(`git log --diff-filter=A -- <path>`):

| Slice | Hard dependency | Why |
|---|---|---|
| `PR-1c` (`605572ff`) | needs `PR-1b` | it modifies `scripts/expected_targets.py`, added by `3dce4737` (1b) |
| `PR-1d` (`4ca72192`, `9520cdb0`) | needs `PR-1c` | it modifies `scripts/check-scrape-labels.sh`, rewritten by `605572ff` (1c) |
| `PR-2` (`34cdf9f5`) | needs `PR-1b` | it edits `tests/observability/expected-targets.yaml` (1b) |
| `PR-3` (`f31dd04d`) | needs `PR-1d` | it edits `tests/observability/rule-baseline.yaml`, added by `4ca72192` (1d) |

Only `PR-1a` is independently mergeable onto current `main`. Any parallel pushing of 1b–PR-3 produces
non-rendering branches and gate noise.

**S-3 — collision with open PR #83 (`feat/llm-usage-observability`, 15 ahead / 103 behind).**
`git diff --name-only d96f66c9..feat/llm-usage-observability` intersects this branch's `PR-1a` scope on
`metrics-db-vmsingle.yaml` and `alerts-engine-vmalert.yaml`, plus `docs/conventions/llm-usage-tracking.md`
(the file that is dirty here). Worse, #83's version is **behind** this branch on substance:

| Fact | #83 | this branch | `forgejo/main` |
|---|---|---|---|
| TSDB memory request | `512Mi` | `1Gi` (R5/R6/R9) | `512Mi` (128Mi limit, OOM-killed) |
| `selectAllByDefault` | `true` | `false` (B1: single collector) | `true` |
| `disableSelfServiceScrape` | absent | `true` (B2) | absent |
| snapshot Secret | `vm-auth-credentials` (**no longer exists**) | `victoriametrics-metrics` (ADR-088 contract) | `victoriametrics-metrics` |

Landing #83 as-is would re-introduce a dead `secretKeyRef` (pod `CreateContainerConfigError`) and a second
collector. That does not decide the order — G-1 does — but it makes the default defensible.

---


## Specs

- **S1** Push, PR creation and merge are a user decision (G-3). A task may cut a branch, cherry-pick, run gates and write a PR body; it may not push, open a PR or merge without an explicit user order recorded in this Log. Check: no `git push`, `tea pr create` or merge appears in a task's evidence before that order.
- **S2** Every non-merge commit in `ddb1293b..HEAD` is assigned to exactly one slice or to bookkeeping, and a range (`A..B`) never defines a slice. Check: the re-cut slice table below enumerates commit SHAs, and `git log --oneline` accounts for every one of them.
- **S3** Slices are sequential, and no slice claims an independent mergeability it does not have: `1b → 1c → 1d → 2/3/4/5`, because 1c modifies a file 1b adds, 1d modifies a file 1c rewrites, PR-2 edits 1b's inventory and PR-3 edits 1d's baseline. Check: the dependency column of the slice table.
- **S4** A slice branch is cut from the tip of `forgejo/main` at cut time — never from `feat/victoriametrics`, never from a stale base. Check: `check-base-integrity.sh --base forgejo/main --all` plus the recorded fork point.
- **S5** Every task closes with a pasted command result; an assertion without pasted output is not evidence, and an unavailable live check is recorded PENDING rather than claimed. Check: each Log entry carries its output, and R5.4/T3.8 are recorded NOT EXECUTABLE instead of ticked.
- **S6** PR #83 (`feat/llm-usage-observability`) is not regressed: if it lands first, its dead `vm-auth-credentials` Secret is fixed inside #83, and this chain never drops its substance silently (G-1). Check: the #83 decision in the Log and the `secretKeyRef` measurement in D-5.
- **S7** The loose `docs/conventions/llm-usage-tracking.md` edit travels as bookkeeping, excluded from every slice cherry-pick, and reaches `main` with #83's rework or a docs PR (G-2). Check: no slice commit list contains `daaaf33a`.
- **S8** Both plans land on `main` in the harness's four-part shape — header with a branch line, `## Specs`, `## Tasks`, `## Log` — because `scripts/check-odd-plan.sh` gets scoped enforcement on changed plans (T12 of `odd/tasks/agentic-harness-standard.md`). Check: `scripts/check-odd-plan.sh <plan>` prints PASS for each.
- **S9** Cherry-pick rewrites identity: a delivered commit is verified by its NEW SHA, never by the original, and the originals are kept as history. Check: `git merge-base --is-ancestor <new-sha> forgejo/main` on the delivered SHAs.
- **S10** No secret value is read, printed or derived anywhere in this chain; secrets are named, never dereferenced. Check: no `-o jsonpath='{.data}'`/`custom-columns` and no secret file read in any task evidence.
- **S11** Every live proof is taken after a merge, never against a slice branch, because Flux reconciles `main` only. Check: R5's revision `main@sha1:8a3a268e`, and R5.4 deferred instead of faked.
- **S12** A `/targets` baseline is measured against the inventory that is on `main` at measurement time — 43 jobs after PR-1b, 55 after PR-2 — never against a working tree that already carries a later slice. Check: D-9's corrected procedure.

### Decision register (verbatim)


**G-1 — merge order vs PR #83.** **ANSWERED 2026-10-22: A.**
Land `PR-1a` first; rebuild #83 afterwards with its vmsingle/vmalert hunks dropped (superseded by 1a), keeping
its llm-usage dashboard, `llm-usage-rules.yaml` and doc. If `main` moves before R3, re-read this paragraph; the
alternatives stay recorded for the record.
- **A (chosen):** land `PR-1a` first, then rebuild #83 on `main` without its vmsingle/vmalert hunks.
- **B (not chosen):** land #83 first; `PR-1a`'s hunks would need re-resolving against #83's weaker shape, and
  the dead `vm-auth-credentials` reference must be fixed inside #83 before merge.
- **C (not chosen):** close #83 and re-open its substance as a slice of this chain.

**G-2 — where the loose `docs/conventions/llm-usage-tracking.md` edit lands.** **ANSWERED 2026-10-22:
recommended path.** Commit it on `feat/victoriametrics` as bookkeeping (no data loss) in R1.1, and **exclude it
from every slice cherry-pick**; it travels with #83's rework under G-1. An own `docs/` PR stays the fallback if
#83 is closed instead.

**G-3 — push / PR authorization.** Repo law: `forgejo` is canonical and "the user pushes and opens Forgejo
PRs". R4 stops and asks. No push happens under this plan without an explicit order in the session.

---


### Re-cut slice table (verbatim)


Every commit below is a non-merge commit, so `git cherry-pick` is valid. Ranges are gone on purpose: review
commits landed out of band and `A..B` no longer means "this slice".

| Slice | Commits | Authored | Content | Depends on |
|---|---|---|---|---|
| `PR-1a` | `6ec4577f` `f56ca339` `2795c35a` `8282dd8e` `ae98eb95` `158e0541` `0806589c` | 739 — 160 manifests + 579 doc (re-measured per commit in §8 D-2; the earlier `281 (+ doc)` was never measured that way) | plane restore: vmsingle sizing, vmalert write path, priority classes, the reviewed corrections | — |
| `PR-1b` | `3dce4737` `1e50bb7a` `b72f8827` `8b0a1282` | 792 | inventory SSOT + parser, scrape contract, verifier registry | 1a |
| `PR-1c` | `605572ff` | 694 | inner-binding check + UNKNOWN allowlist | 1b |
| `PR-1d` | `4ca72192` `9520cdb0` | 569 | rule-contract checker + baseline + CI gate | 1c |
| `PR-2` | `d0fca2f1` `9a52ae28` `25d91664` `0e0b590b` `b0539f7e` `f506965d` `7cd28e96` `b55c70db` `34cdf9f5` | 831 | single collector, discovery repair, kube-state-metrics, probes | 1b |
| `PR-3` | `badbe87d` `f31dd04d` `7eb1f9df` | 1221 | absence semantics, watchdog + witness, explicit selection | 1d |
| `PR-4` | `4fa55cdc` `9c9aae4c` | 909 | data lifecycle, backup, ADR-091/092/093/094, zone correction | 1d |
| `PR-5` | `7c223892` | 180 | agent skill + registry + ADR-076 amendment | 1d |
| bookkeeping | `b0c949a0` `0dac16e4` `debe8850` `a31ba372` `ab063c36` `fd36761d` `352b0702` `3a9979c7` `ffa676bc` `R1.1` | — | doc trail and the two sync merges | never cherry-picked |


### Risk register (verbatim)


| Risk | Trigger | Mitigation |
|---|---|---|
| S-1 recurs | someone builds `PR-1a` from the old `6ec4577f~1..8282dd8e` range | R3.2's explicit commit list; R3.3's grep gate |
| #83 lands first and regresses the Secret name | G-1 answered "B" | fix `vm-auth-credentials` → `victoriametrics-metrics` inside #83 before merge; re-run R3.3 against the new base |
| `INDEX.md` / `pr-gate.yaml` conflict at cut time | main moves again | resolve in the slice branch, never in the feature branch; `check-adr.sh` and the gate's own `render` job are the verdict |
| ADR number taken while this sits | new ADR lands on `main` as `091`–`094` | R0.3 before every cut; renumber the branch's ADRs if it happens (do not renumber `main`'s) |
| Live proofs unexecutable | no kubeconfig in the session | R3.5 and R5 stop, hand the command to the user, mark PENDING; never claim a result unseen |
| Slice order violated | two slice PRs open at once | S-2's dependency table; sequential only |


## Tasks

- T1 [x] S5 — R0: re-verify and re-measure the five blockers, and re-test one delegation. Route: inline. Commit: `35380253`.
- T2 [x] S7 — R1: commit the loose `llm-usage-tracking.md` edit as bookkeeping. Route: inline. Commit: `daaaf33a`.
- T3 [x] S2 — R2: re-cut every commit of `ddb1293b..HEAD` onto exactly one slice. Route: inline. Commit: `93d4b65f`.
- T4 [~] S4 — R3: build PR-1a on current `main`; the first attempt pushed the whole feature branch, so it was re-cut (D-2, D-5). Route: inline.
- T5 [x] S1 — R4: open the PR under the user gate — #110 closed unmerged, #112 merged at `72bb0c1f`. Route: inline.
- T6 [x] S5 — R5: post-merge live proofs; R5.1–R5.3 PASS, R5.4 NOT EXECUTABLE. Route: inline.
- T7 [x] S2 — R6: plan PR-1b..PR-5 with the S-2 dependency edges and a cut rule per slice. Route: inline.
- T8 [x] S5 — R7: fresh-session review of the round. Route: delegated. Verdict: ready to merge.
- T9 [x] S4 — PR-1a: cut `feat/observability-plane-restore-v2` from `main`, merged as #112 (`6289f4de`…`66b67b47`). Route: inline.
- T10 [x] S4 — PR-1b: cut `feat/observability-inventory` from `28c2ed00`, 4/4 clean picks, PR #117 open with CI 8/8 green, not merged. Route: inline. Commit: `4375a872`.
- T11 [ ] S3 — PR-1c: inner-binding check plus the UNKNOWN allowlist (`605572ff`). Route: inline.
- T12 [ ] S3 — PR-1d: rule-contract checker, baseline and CI gate (`4ca72192` `9520cdb0`). Route: inline.
- T13 [ ] S3 — PR-2: single collector, discovery repair, kube-state-metrics, probes (9 commits). Route: inline.
- T14 [ ] S3 — PR-3: absence semantics, watchdog and witness, explicit selection (`badbe87d` `f31dd04d` `7eb1f9df`). Route: inline.
- T15 [ ] S3 — PR-4: data lifecycle, backup, ADR-091/093/094 and the zone correction (`4fa55cdc` `9c9aae4c`). Route: inline.
- T16 [ ] S3 — PR-5: agent skill, registry line and ADR-076 amendment (`7c223892`). Route: inline.
- T17 [ ] S8 — PR-0: migrate both plans to the harness shape and land them on `main`. Route: inline.

## Log

- L1 (user, verbatim, 2026-10-22): "crea un ODD de round fix plan .md en sí, para ser ejecutado"
- L2 (process, 2026-10-22): this plan was authored from a read-only review of the worktree, after the parent feature's review showed no PR, a 48-commit drift, a dirty tree, pending live proofs and a collision with open PR #83. The record below is kept as measured; false claims are corrected in place rather than rewritten away.
- L3 (evidence, 2026-10-22): R0–R7 closed — handoff envelope `odd/victoriametrics-round-fix/handoff/worker` (Engram) covers T1 T2 T3 T5 T6 T7. R3's first attempt is recorded as invalidated, not deleted (D-1, D-2).
- L4 (review, 2026-10-22): R7 fresh-session verdict "ready to merge" — handoff envelope `odd/victoriametrics-round-fix/handoff/review` (Engram) covers T8. Q1..Q6 PASS; the full table is preserved below.
- L5 (evidence, 2026-10-22): PR-1a delivered as #112 — handoff envelope `odd/victoriametrics-round-fix/handoff/worker` covers T4 T9. The pushed branch carried the whole feature branch and was replaced by a re-cut from `main`, never rewritten (D-2).
- L6 (evidence, 2026-10-22): PR-1b cut and gated, PR #117 open — handoff envelope `odd/victoriametrics-round-fix/handoff/worker` covers T10. One gate is red on `main` itself and belongs to PR-1c (D-7).
- L7 (open, 2026-10-22): T11–T17 remain. T17 (PR-0) needs its own worktree, which is a human-only action (`wt switch -c docs/victoriametrics-plan-record --base forgejo/main`). PR-2's live proof also waits on the `blocky` regression that #113 left on `main`.

### Preserved record — the original sections, verbatim

The body below is the plan's own history, kept byte-for-byte under the Log as the shape requires. Its
headings are demoted one level so the four parts stay the only top-level sections.

### R0 — Re-verify, re-measure, re-test delegation

**R0.1** Re-run the five blocker measurements and paste them into §7. Expect B-1..B-5 unchanged; a change is
news, not noise. Start with a fetch so the base is not stale:
```
git fetch forgejo
git rev-parse --abbrev-ref --symbolic-full-name @{u}
git rev-list --left-right --count forgejo/main...HEAD
scripts/check-base-integrity.sh --base forgejo/main --all
git status --porcelain
./scripts/tea-forgejo.sh pulls list --state open --limit 20 -o simple
```
**Acceptance:** the five results are pasted, the measured `forgejo/main` tip is named, and any drift from §1.1
is reconciled before R2. If the tip moved, re-read G-1 before R3.

**R0.2** Re-derive the slice table from the commits, not from the parent document's prose:
```
git log --reverse --format='%h|%s' ddb1293b..HEAD
git log --format='%h %s' ddb1293b..HEAD -- odd/tasks/victoriametrics-foundation.md
for c in <slice commits>; do git show --numstat --format='' "$c"; done
```
**Acceptance:** every commit in `ddb1293b..HEAD` is assigned to exactly one slice or to "bookkeeping"
(doc commits, the two sync merges). Zero orphans.

**R0.3** ADR number collision check against the real base (main already took 095 via `b7b18fdc`):
```
scripts/check-adr.sh --base forgejo/main
```
**Acceptance:** PASS, 7/7 checks, and no `09x` number used by this branch is claimed on `main`.

**R0.4** Delegation re-test: launch ONE `gentle-ai-explore` subagent with a trivial read-only task.
**Acceptance:** either it returns (then R3 delegates the writer work) or the failure is recorded in §7 and the
round continues direct-inline.

### R1 — Close the loose work (small, do it first)

**R1.1** Answer G-2, then commit the loose edit with its evidence.
```
git add docs/conventions/llm-usage-tracking.md
git commit -m "docs(conventions): record the pinned provider economics and the corrected spend"
```
**Acceptance:** `git status --porcelain` is empty; the commit SHA is recorded in §6; the commit is marked
`bookkeeping — never cherry-picked into a slice`.

**R1.2** Record in the parent document that the loose edit exists and where it is destined (G-2 answer).
**Acceptance:** one line in the parent doc's Progress section naming the commit and its destination.

### R2 — Re-cut the delivery plan (kills S-1 and S-2)

**R2.1** Replace the parent document's slice table with the commit-list table in §4, including the review
commits inside `PR-1a` and an explicit **sequential** order `1a → 1b → 1c → 1d → 2 → 3 → 4 → 5`.
**Acceptance:** the table names commits (not `A..B` ranges, which stop being meaningful once review commits
land out of order), sizes are measured, and the dependency edges of S-2 are stated as the reason for
sequential order.

**R2.2** Add one rule to the parent doc: **a slice branch is cut from the tip of `main` after the previous
slice merged**, never from the feature branch. The feature branch is the record; `main` is the target.
**Acceptance:** the rule is written; it explicitly retires the "sync the feature branch with main" work item
(the 48-behind blocker is resolved per slice at cut time, not by syncing `feat/victoriametrics`).

**R2.3** Note the per-slice authored-line counts (measured): 1a 281 · 1b 792 · 1c 694 · 1d 569 · 2 831 ·
3 1221 · 4 909 · 5 180. Slices 3 and 4 exceed the ~400 advisory heuristic — record that as accepted, with the
parent document's reason (one coherent behavior per slice), not as a defect.
**Acceptance:** the numbers are in the table; nothing is split to fit a cosmetic budget.

### R3 — Build `PR-1a` on current `main` (no push)

**R3.1** Ask the user to create the slice worktree (agents never run `wt`/`git worktree`):
```
wt switch -c feat/observability-plane-restore --base forgejo/main
```
Slug is 29 chars, inside the gate's ~30-char warning threshold; branch name matches
`^feat/[a-z0-9]+(-[a-z0-9]+)*$`.

**R3.2** Inside that worktree, trust and install the pinned toolchain first (the gates and the render need it),
then cherry-pick the `PR-1a` commits, in this order:
```
mise trust && mise install --locked
git cherry-pick 6ec4577f f56ca339 2795c35a 8282dd8e ae98eb95 158e0541 0806589c
```
`0806589c` also edits the parent document; keep the edit, resolve any hunk against the doc as it exists on
`main` (it does not exist there — the doc arrives in `6ec4577f` inside this same slice, so the hunks apply
cleanly). Do **not** cherry-pick `a31ba372` or `ab063c36`: those are branch sync merges with no content.
**Acceptance:** 7 commits on top of `forgejo/main`; `git log --oneline forgejo/main..HEAD` pasted.

**R3.3** Prove the plane fix is the reviewed one, not the original:
```
git show HEAD:infrastructure/controllers/extended/observability/victoriametrics/base/observability/databases/metrics-db-vmsingle.yaml | grep -nE 'memory:|cpu:|priorityClassName'
git show HEAD:infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-engine-vmalert.yaml | grep -n 'url:'
```
**Acceptance (corrected in §8 D-5):** `requests.memory: 1Gi`, `limits.memory: 2Gi` (= 2048Mi),
`priorityClassName: infra-operations` on **all four** components, and `remoteWrite.url` **without**
`/api/v1/write`. Any deviation means S-1 was not actually fixed — stop and fix the slice.

`selectAllByDefault: false` and `disableSelfServiceScrape: true` are **NOT** PR-1a's: they are introduced by
`d0fca2f1`, `9a52ae28` (PR-2) and `7eb1f9df` (PR-3). Demanding them here would pull later slices into slice 1.

**R3.4** Run the gates the slice must pass, and paste each result:
```
scripts/validate-changed.sh forgejo/main
bash scripts/validate-secrets-contract.sh
scripts/check-base-integrity.sh --base forgejo/main --all
scripts/check-adr.sh --base forgejo/main
```
Expect the documented known-red overlays (keda `config.yaml`, Flux CRs carrying `spec:`, SOPS secrets) to be
absent from a scoped run; if `validate-changed.sh` reports a failure in a file this slice touched, that is a
real failure.
**Acceptance:** L2+L3 scoped green, payload contract green, base integrity PASS, ADR lint PASS.

**R3.5** Strongest pre-merge live proof available (server-side dry-run, secrets filtered):
```
mise exec -- kustomize build infrastructure/controllers/extended/observability/victoriametrics/production \
  | grep -v 'kind: Secret' > /tmp/opencode/pr-1a-rendered.yaml
kubectl apply --dry-run=server -f /tmp/opencode/pr-1a-rendered.yaml
```
**Acceptance:** the API server accepts every object, or the exact rejection is pasted and triaged. If there is
no kubeconfig, mark PENDING and hand the command to the user.

**R3.6** Update the parent document inside the slice branch: `PR-1a` row says what actually shipped (commit
list + the two review commits), and the Progress entry stops claiming "no push" for this slice.
**Acceptance:** the slice branch's doc matches its own diff.

### R4 — Open the PR (user-gated)

**R4.1** Stop and ask G-3. No push without an explicit order in the session.

**R4.2** On the order: push, then create the PR from the template — never inline `-d`:
```
git push -u forgejo feat/observability-plane-restore
cp .forgejo/PULL_REQUEST_TEMPLATE.md /tmp/opencode/pr-body-1a.md
# fill every section; the | File | Change | table must match R3.2's diff exactly
./scripts/tea-forgejo.sh pulls create --title "fix(observability): restore the metrics plane with the reviewed sizing" \
  --description-file /tmp/opencode/pr-body-1a.md \
  --base main --head feat/observability-plane-restore
```
**Acceptance:** PR index + URL recorded; body came from `--description-file`; the file table matches the diff;
CI `base-integrity`, `branch-name`, `render`, `schema`, `adr-lint` jobs are green.

### R5 — Post-merge live proofs (closes Blocker L for T0/T3)

Runs only after `PR-1a` is merged and Flux reconciled `main`. This is the point where the parent document's
T0.4 and T3.8 become executable.

**R5.1** Reconciliation proof:
```
kubectl get gitrepository -n flux-system flux-system -o jsonpath='{.status.artifact.revision}'
kubectl get kustomization -n flux-system -o wide
```
**Acceptance:** the artifact revision is the merge commit; all layers `Applied`.

**R5.2** Plane health:
```
kubectl -n victoriametrics get pods
kubectl -n victoriametrics get pod -l app.kubernetes.io/name=victoria-metrics-single -o jsonpath='{.items[*].spec.containers[*].resources}'
```
**Acceptance:** VMSingle `1/1 Running` with a stable restart count (not `CrashLoopBackOff`), `1Gi` request /
`2048Mi` limit on the pod spec, `priorityClassName: infra-operations` on all four components.

**R5.3** Write path:
```
kubectl -n victoriametrics logs deploy/vmalert-central-vmalert --since=15m | grep -c 'unsupported path requested'
```
**Acceptance:** `0`. Any hit means the base-endpoint fix did not reach the live CR — stop, do not paper over.

**R5.4** Target coverage (T3.8):
```
kubectl -n victoriametrics port-forward svc/vmagent-vmagent 8429:8429 &
# then, in a second shell: compare /targets against tests/observability/expected-targets.yaml
```
**Acceptance:** zero inventory jobs missing from `/targets`; the diff is pasted into the parent document.

**R5.5** Tick T0 and T3 in the parent document **only** with R5.2–R5.4 pasted, then commit that doc change on
a `docs/` branch and open it as its own PR (no manifest content). Recompute nothing else.

### R6 — Plan the remaining chain, do not execute it here

**R6.1** Write the slice order and the cut rule for `1b → 1c → 1d → 2 → 3 → 4 → 5` per §4, each as a task
block with its own gates.
**Acceptance:** S-2's dependency edges appear as the ordering reason for each slice; no slice claims
independent mergeability it does not have.
Out of scope for this round: executing those slices. They get their own round when 1a is on `main`.

---

### R6 Detail — Remaining Slice Task Blocks (for future rounds)

#### PR-1b: Inventory SSOT + Parser + Scrape Contract + Verifier Registry (792 lines, depends on 1a)
**Files (measured in §8 D-6 — 5, not 8):** `scripts/expected_targets.py` (168),
`tests/observability/expected-targets.yaml` (389), `docs/conventions/scrape-contract.md` (158),
`docs/conventions/verifier-registry.md` (73+2), `docs/guides/labels-taxonomy.md` (1/1).
`flat_yaml.py`, `scrape_bindings.py` and `unknown-allowlist.yaml` are **PR-1c's**, not this slice's.
**Gates (corrected in §8 D-6):**
- `scripts/validate-changed.sh forgejo/main` — scoped L2+L3 (no manifest is touched, so trivially green)
- `scripts/check-scrape-labels.sh` — **main's** version; it does not consume the new inventory yet
- `scripts/check-base-integrity.sh --base forgejo/main --all`
- `scripts/check-adr.sh --base forgejo/main`
- **NOT** `check-vmrules.sh`: it does not exist on `main` and arrives with PR-1d (`4ca72192`)
**Cut rule:** Branch from `forgejo/main` after PR-1a merged. Cherry-pick: `3dce4737 1e50bb7a b72f8827 8b0a1282`

#### PR-1c: Inner-Binding Check + UNKNOWN Allowlist (694 lines, depends on 1b)
**Files:** `scripts/check-scrape-labels.sh` (extended), `scripts/check-vmrules.sh`
**Gates:**
- `check-scrape-labels.sh` PASS (inner binding check for in-repo Services only; chart Services = UNKNOWN allowlisted)
- `check-vmrules.sh` PASS
- No expired allowlist entries
- `validate-kustomize.sh` green
**Cut rule:** Branch from `forgejo/main` after PR-1b merged. Cherry-pick: `605572ff`
**Dependency:** Modifies `scripts/check-scrape-labels.sh` (rewritten by 1b) — MUST follow 1b

#### PR-1d: Rule-Contract Checker + Baseline + CI Gate (569 lines, depends on 1c)
**Files:** `scripts/check-vmrules.sh`, `scripts/vmrules.py`, `tests/observability/rule-baseline.yaml`, `tests/observability/fixtures/`, `.forgejo/workflows/pr-gate.yaml` (wired)
**Gates:**
- `check-vmrules.sh` PASS (no NEW findings; 1 known baseline)
- `check-scrape-labels.sh` PASS
- `validate-kustomize.sh` green
- `check-adr.sh` PASS
**Cut rule:** Branch from `forgejo/main` after PR-1c merged. Cherry-pick: `4ca72192 9520cdb0`
**Dependency:** Modifies `scripts/check-scrape-labels.sh` (rewritten by 1c) — MUST follow 1c

#### PR-2: Single Collector + Discovery Repair + Kube-State-Metrics + Probes (831 lines, depends on 1b)
**Files:** `infrastructure/controllers/extended/observability/victoriametrics/base/observability/scrapes/*.yaml`, `infrastructure/controllers/extended/observability/kube-state-metrics/**`, `infrastructure/controllers/extended/observability/victoriametrics/base/observability/probes/*.yaml`, `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-infra-observability-baseline.yaml` (port 9962), `tests/observability/expected-targets.yaml` (edited)
**Gates:**
- `check-scrape-labels.sh` PASS (all port-name bindings fixed)
- `check-vmrules.sh` PASS
- `validate-kustomize.sh` green for victoriametrics + kube-state-metrics overlays
- `check-base-integrity.sh --base forgejo/main --all` PASS
- Live proof: zero inventory jobs at `0/0` (T3.8 behavioral diff)
**Cut rule:** Branch from `forgejo/main` after PR-1b merged. Cherry-pick: `d0fca2f1 9a52ae28 25d91664 0e0b590b b0539f7e f506965d 7cd28e96 b55c70db 34cdf9f5`
**Dependency:** Edits `tests/observability/expected-targets.yaml` (added by 1b) — MUST follow 1b

#### PR-3: Absence Semantics + Watchdog + Witness + Explicit Selection (1221 lines, depends on 1d)
**Files:** `infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/*.yaml` (absence rules, watchdog), `docs/adr/092-absence-semantics-and-deadman-switch.md`, `docs/guides/alerts-pipeline.md`, `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-engine-vmalert.yaml` (selectAllByDefault: false), `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager.yaml` (selectAllByDefault: false), `scripts/check-vm-heartbeat.sh`
**Gates:**
- `check-vmrules.sh` PASS (no bare `up == 0`; all absence rules have `absent()` arm + `labels.job`)
- `check-scrape-labels.sh` PASS
- Watchdog rule firing (`vector(1)`)
- `/api/v1/rules` shows same loaded set (explicit selection)
- `validate-kustomize.sh` green
- `check-adr.sh` PASS (ADR-092)
**Cut rule:** Branch from `forgejo/main` after PR-1d merged. Cherry-pick: `badbe87d f31dd04d 7eb1f9df`
**Dependency:** Edits `tests/observability/rule-baseline.yaml` (added by 1d) — MUST follow 1d

#### PR-4: Data Lifecycle + Backup + ADR-091/092/093/094 + Zone Correction (909 lines, depends on 1d)
**Files:** `infrastructure/controllers/extended/observability/victoriametrics/base/storage/metrics-backup.yaml` (s3.configFile), `infrastructure/controllers/extended/observability/victoriametrics/base/namespace.yaml` (zone: observability), `infrastructure/controllers/extended/observability/blackbox-exporter/base/namespace.yaml`, `infrastructure/controllers/extended/observability/node-exporter/base/namespace.yaml`, `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-infra-observability-baseline.yaml` (zone corrections), `docs/adr/091-single-writer-collection-and-target-resolution.md`, `docs/adr/093-metrics-data-lifecycle.md`, `docs/adr/094-observability-namespace-topology.md`, `docs/conventions/metrics-cardinality.md`, `docs/guides/observability-stack.md`, `docs/til/2026-10-21-*.md`
**Gates:**
- `check-adr.sh` PASS (4 ADRs: 091, 093, 094 + 092 from PR-3)
- `validate-kustomize.sh` green
- Backup CronJob renders with `-s3.configFile` (no env refs to missing keys)
- Zone labels: victoriametrics/blackbox-exporter/node-exporter → `network-zone: observability`
- `validate-secrets-contract.sh` PASS
**Cut rule:** Branch from `forgejo/main` after PR-1d merged. Cherry-pick: `4fa55cdc 9c9aae4c`
**Dependency:** Depends on 1d's rule-baseline for absence rules; zone correction unlocks CNP lanes

#### PR-5: Agent Skill + Registry + ADR-076 Amendment (180 lines, depends on 1d)
**Files:** `.opencode/skills/victoriametrics-ops/SKILL.md`, `.opencode/skills/workload-decision-review/SKILL.md` (inventory line), `docs/adr/076-mcp-servers-policy.md` (amendment)
**Gates:**
- Skill registry updated (`skill-registry` skill)
- `workload-decision-review` skill carries inventory registration line
- ADR-076 amendment records `mcp-victoriametrics` deferred with revisit trigger
- `validate-kustomize.sh` green
- `check-adr.sh` PASS
**Cut rule:** Branch from `forgejo/main` after PR-1d merged. Cherry-pick: `7c223892`
**Dependency:** Documents the working plane state (T7.1: written against TARGET state, not green plane)

### R7 — Review the round (fresh session)

**R7.1** Open a NEW session (never reuse the execution session) for the review: PR readiness, gaps, plan
compliance, and whether R2's table matches the commits.
**Acceptance:** the review verdict is written into §7 with the reviewer session identified. RDD remains
`disabled/unmanaged` unless the user enables it.

---

### 6. Commit / evidence table (fill as tasks close)

| Task | Commit | Lines | Message | Evidence |
|---|---|---|---|---|
| R1.1 | `daaaf33a` | 12+6− | docs(conventions): record the pinned provider economics and the corrected spend | bookkeeping — never cherry-picked into a slice; travels with #83's rework (G-2) |
| R2.x | `93d4b65f` | 33+20− | docs(odd): re-cut the VictoriaMetrics slices onto the real commits | parent doc table now names commits; R1.2 Progress line included |
| R3.2 | — | — | (cherry-picks, no new content commit) | |
| R3.6 | — | — | docs(odd): record what PR-1a actually ships | |
| R5.5 | — | — | docs(odd): close T0 and T3 with the post-merge live proof | |

### 7. Progress

- [x] R0 — re-verified: B-1..B-5 unchanged except ahead 38→39 (this plan's own commit), one new open PR #109 (docs/til, no file intersection); forgejo/main tip unchanged at `3f2c3948`
- [x] R1 — loose work committed (`daaaf33a`) (G-2 answered)
- [x] R2 — slices re-cut, dependency edges recorded, sync work item retired (`93d4b65f`)
- [~] R3 — the *content* was built and its gates were green, but the branch that got pushed was **not** the
  slice: it is the whole `feat/victoriametrics` history plus a merge of `main` (§8 D-2). Re-cut required.
- [~] R4 — PR #110 was opened and then **closed without merging** (measured in session 2). It was reopened on
  user order, measured (`changed_files 122`, `mergeable: false`), and closed again at 15:32 with the reason and
  a pointer to this re-cut (comment 501). Not shippable as it is (§8 D-1).
- [x] R5 — **executed 2026-10-22 (session R5)**: R5.1/R5.2/R5.3 PASS with live output, T0.1–T0.4 ticked in
  `victoriametrics-foundation.md`; **R5.4 NOT EXECUTABLE** (needs PR-1b's inventory), so T3.8 stays unchecked.
  See "R5 outcome" in §8.
- [x] R6 — remaining chain planned: detailed task blocks for PR-1b through PR-5 with gates, dependencies (S-2 edges), and cut rules documented above.
- [x] R7 — fresh-session review (session R7, 2026-10-22, reviewer session, read-only on the slice). Verdict: **ready to merge**. Q1..Q6 all PASS — see R7 verdict block below.
- [x] PR-1b — **cut 2026-10-22 (session 3)**: `feat/observability-inventory` from `28c2ed00`, 4/4 clean
  cherry-picks, 5 files / +789 −1, three gates PASS. **Not pushed, no PR** (R4 user gate). One gate is
  red-on-base and belongs to PR-1c (§8 D-7).
- [ ] PR-0 (docs route) — the round-fix plan and the re-cut foundation doc are still off `main` (§8 D-8).

Routing defect log:

- 2026-10-22 (execution session, fresh): R0.4 re-test FAILED — the runtime rejected the
  subagent launch (`permission.rejected: Permission denied: subagent`). The round continues
  direct-inline for every remaining task, as the plan prescribes; the writer trigger is
  recorded here rather than silently skipped.
- 2026-10-22 (session 2): delegation RE-TESTED and it WORKS — `gentle-ai-verify` was launched in the
  background to run R3.4's gates on the re-cut slice. The rejection recorded above was a runtime state,
  not a permanent capability. The writer trigger still did not fire: the only edits were single-file doc
  changes and two cherry-pick conflict resolutions.

### R7 verdict (reviewer session R7, 2026-10-22 — read-only on `feat/observability-plane-restore-v2` @ `66b67b47`)

Slice measured against `forgejo/main` @ `788e5e0a` (re-fetched: tip unchanged). RDD disabled/unmanaged; no receipt requested or fabricated.

| Q | Question | Verdict | Evidence |
|---|---|---|---|
| Q1 | Scope: no PR-2/3/4 content? | **PASS** | `diff --stat forgejo/main..HEAD`: 5 files, +870/−11 — the four manifests + foundation doc. `grep -c llm-usage-tracking` → 0; 0 ADR files; 0 kube-state-metrics files. Diff hunks are resources + `priorityClassName` + `remoteWrite.url` + comments only. D-4 `athenor.io` typo absent from slice YAML (belongs to PR-3 `7eb1f9df`). Doc mentions `selectAllByDefault`/`disableSelfServiceScrape` 5× in prose (unchecked tasks T2.1/T4.4) — by design, not functional content. |
| Q2 | Values: 1Gi/2Gi + infra-operations ×4? | **PASS** | `metrics-db-vmsingle.yaml:94,97` `memory: "1Gi"` / `"2Gi"` (= 2048Mi); `priorityClassName: infra-operations` at `vmsingle:66`, `vmagent:97`, `manager:35`, `vmalert:38`. `main` ships `64Mi`/`128Mi`, no priority class. |
| Q3 | Write path: base URL, right semantic? | **PASS** | `vmalert:16,45` `url: "http://vmsingle-…:8428"` (no `/api/v1/write`); manifest comment (vmalert:39-44) states the operator appends the path and VMAgent uses the URL verbatim — embodied by `vmagent:59` carrying the full `/api/v1/write` path. |
| Q4 | Absent keys correct, not a regression? | **PASS** | `git log --all -S`: `selectAllByDefault` changers are `d0fca2f1`(PR-2)/`7eb1f9df`(PR-3); `disableSelfServiceScrape` changers are `d0fca2f1`/`9a52ae28`(PR-2). No PR-1a commit's manifest hunks touch them (the `158e0541` hit is a context line from PR-2 content already on the branch; the `6ec4577f` hits are doc prose). Slice HEAD keeps `selectAllByDefault: true`, no `disableSelfServiceScrape` — correct. |
| Q5 | Doc byte-identical to `0806589c`? | **PASS** | `git diff --quiet 0806589c -- odd/tasks/victoriametrics-foundation.md` silent. Extra prose vs the 7 picked diffs comes from the picked commits' own hunks (bookkeeping `b0c949a0`/`0dac16e4`/`debe8850`, review `fd36761d` via `ae98eb95`/`0806589c`) — nothing invented, nothing lost. Acceptable: it is the slice's own review record. |
| Q6 | Matches §4 PR-1a row + §8 re-cut, 739 lines? | **PASS** | 7 cherry-picks in order, subjects 1:1 vs `6ec4577f f56ca339 2795c35a 8282dd8e ae98eb95 158e0541 0806589c` (new SHAs `6289f4de…66b67b47`). Authored sum recomputed: +682/−57 = 739 (not 281). Vs-main footprint 5 files +870/−11. CI run 174: 7/7 Successful (5 GATE + 2 SIGNAL), PR shows "No Conflicts". #110 stays closed. |

Findings: no CRITICAL / MAJOR / MINOR. Two SUGGESTIONS, neither blocking: (S-1) vmsingle limit literal is `"2Gi"` while R3.3's grep list writes `2048Mi` — same quantity, no action. (S-2) future slices rebasing onto `main` after #112 merges will inherit the foundation doc — expected per the cut rule, no action now.

**ready to merge.**

### 8. Session-2 correction and the recovery plan (measured 2026-10-22)

Read this before touching the chain. Every number below is a pasted command result.

### D-1 — PR #110 was closed, never merged

```
GET /repos/forgejo_admin/athanor/pulls/110
  state: closed   merged: False   merged_at: None   merge_commit_sha: None
  closed_at: 2026-10-22T11:28:44-03:00
```

None of PR-1a's commits is an ancestor of `main`:

```
NOT MAIN  6ec4577f f56ca339 2795c35a 8282dd8e ae98eb95 158e0541 0806589c
```

So `forgejo/main` @ `788e5e0a` still ships the defect this slice exists to fix:

| Path on `main` | Measured |
|---|---|
| `.../databases/metrics-db-vmsingle.yaml` | `memory: 64Mi` request / `128Mi` limit, no `priorityClassName` |
| `.../alerts/alerts-engine-vmalert.yaml` | `selectAllByDefault: true`; `remoteWrite.url` ends in `/api/v1/write` |
| `.../victoriametrics/base/namespace.yaml` | `athanor.io/network-zone: "infra"` |
| `.../observability/kube-state-metrics` | absent |

Live (kubeconfig `athanor`, Flux on `main@788e5e0a`):

```
vmsingle-athanor-metrics-db-65cd45c459-bn7s8   1/2   CrashLoopBackOff   124 (4m21s ago)
  SPEC    vmsingle req={"cpu":"250m","memory":"64Mi"} lim={"memory":"128Mi"}
  STATUS  vmsingle ready=false restarts=122 last=OOMKilled
  priorityClassName: infra-foundation (deploy victoriametrics)
```

**Consequence:** R5 cannot run. A live proof needs a merge; there is none.

### D-2 — the pushed branch is not the slice

`feat/observability-plane-restore` on `forgejo` points at `adae2dd5`, whose parents are `35380253`
(tip of `feat/victoriametrics`) and `f9250928` (then-`main`). The "align" commit was made on the
feature branch and pushed as the slice head, so the PR carries the whole branch:

```
git log --oneline forgejo/main..adae2dd5 | wc -l     -> 43
GET /pulls/110   changed_files 122   +5760 / -318   mergeable: false
```

PR-1a's real footprint, measured per commit (`git show --numstat`), is **5 files**:

| Commit | Files | +/- |
|---|---|---|
| `6ec4577f` | `odd/tasks/victoriametrics-foundation.md` | 388/0 |
| `f56ca339` | `alerts-engine-vmalert.yaml`, `metrics-db-vmsingle.yaml` | 17/4 |
| `2795c35a` | the four manifests | 37/7 |
| `8282dd8e` | `odd/tasks/victoriametrics-foundation.md` | 67/3 |
| `ae98eb95` | `metrics-db-vmsingle.yaml`, foundation doc | 108/20 |
| `158e0541` | `alerts-engine-vmalert.yaml`, `metrics-db-vmsingle.yaml` | 26/9 |
| `0806589c` | the four manifests, foundation doc | 39/11 |

= 160 lines across four manifests + 579 in the foundation doc = **739**, not the `281 (+ doc)` §4
recorded. R3.2's acceptance ("7 commits on top of `forgejo/main`") was recorded as met; the pushed
branch never met it.

`POST /pulls/110/update` returns `merge failed because of conflict`: the branch carries `daaaf33a`
(the `docs/conventions/llm-usage-tracking.md` edit that G-2 forbids inside a slice) and `main` moved
that same file in #111.

### D-3 — the worktree was polluted, and is now clean

61 dirty entries, all with mtime `2026-10-22_15:04:48`: the tree of `adae2dd5` had been materialized
over `HEAD` (`3ca467aa`) without a commit. Verified before touching anything — every modified
tracked path matched `adae2dd5` exactly, the 12 tracked deletions were upstream removals (`keda`,
`trust-manager`, `velero`, `cert-manager` kustomizations), and 16 of the 17 untracked paths already
existed in `adae2dd5`. **Only `odd/tasks/fix-ci-baseline.md` was unique**, and it was preserved.
Recovery: `git restore --source=HEAD --worktree -- .` plus a scoped delete of the duplicates.
`git diff HEAD` is now empty and `git status` shows exactly one untracked file.

### D-4 — a latent defect in PR-3's commits

`7eb1f9df` (PR-3) writes `athenor.io/config: "true"` in `alerts-manager.yaml` — a typo for
`athanor.io`. It is **not** in PR-1a's diff (the `configSelector` block arrives with `7eb1f9df`, and
`0806589c`'s own hunk there is 8/2, the priority class), but it must be fixed inside PR-3 before that
slice lands, or the `VMAlertmanagerConfig` selection matches nothing.

### D-5 — R3.3 demanded two keys that belong to later slices

The slice was re-cut as `feat/observability-plane-restore-v2` from `forgejo/main` `788e5e0a` (worktree
`~/workspaces/homelab.feat-observability-plane-restore-v2`) and all seven commits applied. Two conflicts
appeared in `odd/tasks/victoriametrics-foundation.md`, both resolved by taking the picked commit's version:
`ae98eb95` and `0806589c` are the slice's own review record, and their hunks carry prose from three
bookkeeping commits (`b0c949a0`, `0dac16e4`, `debe8850`) and one review commit (`fd36761d`) that were never
cherry-picked. Verified afterwards: the doc in the slice is **byte-identical** to
`0806589c:odd/tasks/victoriametrics-foundation.md`, so nothing was invented and nothing was lost.

R3.3 then failed its own grep — correctly, because the checklist was wrong, not the slice. Measured:

| Key | Reality | Introduced by |
|---|---|---|
| `requests.memory: 1Gi`, `limits.memory: 2Gi` (= 2048Mi) | present | `158e0541` (PR-1a) |
| `priorityClassName: infra-operations` on all four components | present | `0806589c` (PR-1a) |
| `remoteWrite.url` without `/api/v1/write` | present | `f56ca339` (PR-1a) |
| `selectAllByDefault: false` | **absent, by design** | `d0fca2f1` (PR-2), `7eb1f9df` (PR-3) |
| `disableSelfServiceScrape: true` | **absent, by design** | `9a52ae28` (PR-2), `d0fca2f1` (PR-2) |

`git log --all -S` proves it: neither key exists in any PR-1a commit. R3.3's acceptance list was corrected
in place. Do not "fix" the slice to satisfy the old list — that would pull PR-2 and PR-3 content into slice 1.

Measured footprint of the re-cut slice vs `forgejo/main`: **5 files, +870 / −11** (773 of those lines are the
foundation doc).

### D-6 — PR-1b's file list and gate list are wrong, and its inventory has no consumer yet

Pre-flight for PR-1b (`3dce4737 1e50bb7a b72f8827 8b0a1282`), measured against `forgejo/main` @ `72bb0c1f`:

- footprint **5 files, 792 authored lines** — matches §4's 792, but the file list was wrong: three of the
  eight files the plan named (`scripts/flat_yaml.py`, `scripts/scrape_bindings.py`,
  `tests/observability/unknown-allowlist.yaml`) belong to PR-1c (`605572ff`).
- four of the five files are new; the only touched existing file (`docs/guides/labels-taxonomy.md`) is
  **byte-identical** between `main` and the slice's pre-state (`3dce4737~1`), so the cherry-picks should apply clean.
- `scripts/check-vmrules.sh` **does not exist on `main`** — it arrives with PR-1d (`4ca72192`). The gate
  "check-vmrules.sh PASS (inventory jobs covered)" was impossible. Corrected in the task block above.
- `main`'s `check-scrape-labels.sh` does **not** read `expected-targets.yaml` (measured: no match), so the
  inventory this slice adds is **inert until PR-1c** rewrites the checker. That is correct by design — the
  contract is written before its enforcement — but it means PR-1b proves nothing at runtime on its own, and
  its PR body must say so instead of claiming coverage.

### Recovery — re-cut PR-1a as a NEW branch, never rewrite the pushed one

The pushed branch is shared history: merge-only, never force-push (Rule 4). A new branch from the
current `main` is the only route that produces a real slice.

```
wt switch -c feat/observability-plane-restore-v2 --base forgejo/main   # human-only; agents never run wt
mise trust && mise install --locked
git cherry-pick 6ec4577f f56ca339 2795c35a 8282dd8e ae98eb95 158e0541 0806589c
```

Pre-flight measured in session 2, so the cherry-picks are expected to apply clean:

- all four manifests exist on `main`; `odd/tasks/victoriametrics-foundation.md` does not (added by `6ec4577f`);
- `main` vs the slice's pre-state differs in exactly one line and no commit of the slice touches it:
  `main` already carries the correct `secretKeyRef: victoriametrics-metrics`, so the cherry-pick
  preserves it instead of regressing to `vm-auth-credentials`;
- no commit of the slice touches `docs/conventions/llm-usage-tracking.md`, so #111 cannot conflict.

Then, on the new head, before opening the PR:

1. Re-run R3.3's greps (`requests.memory: 1Gi`, `limits.memory: 2048Mi`,
   `priorityClassName: infra-operations`, `remoteWrite.url` without `/api/v1/write`,
   `selectAllByDefault: false`, `disableSelfServiceScrape: true`).
2. Re-run R3.4's gates and paste each result.
3. Fill `/tmp/opencode/pr-body-1a.md` (written in session 2 with the five-file scope) and create the
   PR with `--description-file`.
4. #110 is **already closed** (2026-10-22 15:32, comment 501) with the measured reason and a pointer to
   this re-cut. Do not reopen it: it carries the whole feature branch and cannot be reduced without
   rewriting shared history.

Only after that merge lands does R5 become executable. The kubeconfig (`athanor`) was verified
available in session 2, so R5 is a merge away, not a tooling gap.

### Outcome (session 2) — the slice is PR #112

| Fact | Measured |
|---|---|
| Branch | `feat/observability-plane-restore-v2`, pushed to `forgejo`, upstream set |
| Commits | 7 on top of `forgejo/main` `788e5e0a` |
| Diff | **5 files, +870 / −11** (`changed_files: 5`, `mergeable: true`) |
| Conflicts | 2, both in the foundation doc, resolved to the picked commits' version; result byte-identical to `0806589c:odd/tasks/victoriametrics-foundation.md` |
| Gates | 4/4 PASS — `validate-changed.sh forgejo/main` (scoped L2+L3), `validate-secrets-contract.sh`, `check-base-integrity.sh --base forgejo/main --all`, `check-adr.sh --base forgejo/main` |
| PR | **#112** `fix(observability): restore the metrics plane with the reviewed sizing`, body from `--description-file` |
| CI (run 174) | **7/7 green, 0 failures**: Base integrity, Branch name, L2 render, L3 schema, ADR lint (all GATE) + Lint signal, Schema coverage (SIGNAL) |
| Merged | **`72bb0c1f`** on `main`, style `merge` (the repo's practice — #107, #109, #111 are all merge commits, not squashes) |

**Ancestry gotcha, measured:** the delivered commits carry **new SHAs** — `6289f4de 653d539c 82d80007
7202a4ac b1275211 3850368a 66b67b47` — because cherry-pick rewrites identity. The originals (`6ec4577f` …
`0806589c`) exist only on `feat/victoriametrics`, so `git merge-base --is-ancestor 6ec4577f forgejo/main`
returns **MISSING** on a perfectly successful merge. Check the new SHAs, never the originals.

R5 stays blocked until #112 merges: the live proof needs the branch on `main`.

### R5 outcome (session R5, 2026-10-22 — post-merge live proofs)

PR #112 merged as `72bb0c1f`; Flux reconciled `main@sha1:8a3a268e` (PR #113 landed in between). Every number
below is a pasted command result; the full transcript lives in
`victoriametrics-foundation.md` → Evidence (R5).

| Task | Result |
|---|---|
| R5.1 | revision `main@sha1:8a3a268e`; `flux-system` + `layer-01` + `layer-02` Applied. `layer-03` reports `False` on **`HelmRelease/blocky/blocky status: 'Failed'`** — PR #113 changed blocky's immutable `spec.selector`; unrelated to this plane, but it stalls layers 04–05 |
| R5.2 | all four components `2/2 Running`, `0` restarts (was 144/176/6/179), `priorityClassName: infra-operations` in the pod spec, VMSingle pod `requests.memory: 1Gi` / `limits.memory: 2Gi` |
| R5.3 | live `remoteWrite.url` is the base endpoint; `grep -c 'unsupported path requested'` over 15 min → **0** (was **20** over the prior 30 min) |
| R5.4 | **NOT EXECUTABLE** — `tests/observability/expected-targets.yaml` (T1.1 inventory) is added by `3dce4737` (PR-1b) and is not on `main`. Deferred to the PR-1b round; T3.8 stays unchecked |
| T0.4 | VMSingle Running; 0 restarts; `up{job=~"vmsingle.*"} == 1`; `vm_persistentqueue_bytes_pending` `sum=0` at t0 and t+10m |

T0.1–T0.4 are ticked in `victoriametrics-foundation.md` with the measured output (Evidence R5). T3.8 stays
unchecked: R5.5's original text demanded T0 **and** T3, and T3 cannot be proven before PR-1b.

**Delivery-strategy consequence, recorded:** the foundation doc on `main` is the pre-R2 copy that #112 carried —
its slice table still defines `PR-1a` as the range `6ec4577f~1..8282dd8e` (the S-1 shape). R2's re-cut table
(`93d4b65f`) lives only on `feat/victoriametrics`. A future executor reading `main` would rebuild S-1, so the
re-cut needs its own route to `main` before PR-1b starts.

**Ancestry gotcha, measured (R7/R5):** the delivered commits carry new SHAs — `6289f4de` … `66b67b47` — because
cherry-pick rewrites identity. The originals (`6ec4577f` … `0806589c`) exist only on `feat/victoriametrics`, so
`git merge-base --is-ancestor 6ec4577f forgejo/main` returns MISSING on a perfectly successful merge. Check the
new SHAs, never the originals.

**Out-of-scope regression found while proving R5.1:** PR #113 broke `blocky` — `helm upgrade failed …
spec.selector: Invalid value … field is immutable`. It blocks the layer cascade, so any post-reconcile proof
will read `layer-03..05` as not-ready until it is fixed. Not this chain's to fix, but it will be blamed on this
chain if left unnamed.

### Pre-PR-2 baseline for T3.8 (measured 2026-10-22, session R5 — read-only)

R5.4/T3.8 is **not** unblocked by the blocky fix. It needs two things that are still off `main`: the
inventory file (PR-1b, `3dce4737`) **and** the discovery repair (PR-2, T3.1–T3.7). Its acceptance is "zero
inventory jobs at `0/0`", so running it before PR-2 is a guaranteed FAIL. Measured anyway, as a baseline
for PR-2's own planning — the inventory was read from `feat/victoriametrics` read-only, and the live side
from `vmagent /api/v1/targets`:

```
inventory:        55 jobs, 52 targets
live /targets:    13 activeTargets, 9 distinct scrapePools, 11 up / 2 down
inventory targets ABSENT from /targets:  43 of 52
live pools NOT in the inventory:          0
```

The gap decomposes exactly into the defects PR-2 owns:

| Symptom | Count | Owner |
|---|---|---|
| inventory targets that do not exist at all in `/targets` | 43 | T3.1–T3.6 (port-name bindings, selector/label mismatches, the `cilium-agent` `VMPodScrape`, the dormant files, kube-state-metrics, probes) |
| targets present but **DOWN** — `longhorn-backend` (`unexpected status code` on `:9500`), `forgejo` (`unexpected status code` on `:3000`) | 2 | T3.7 ("the two wrong scrapes") |
| self-scrape targets present with **no `job` label** (`victoriametrics-self-scrape`, 4 series) | 4 | B2 — `9a52ae28` "one self-monitoring lane per component" |
| live pools not declared in the inventory | 0 | — (no undeclared scrapes; the plane scrapes nothing it should not) |

This is the number PR-2 has to move to zero, measured before it starts.

### D-9 — that baseline is circular: it measured PR-2's inventory, not PR-1b's

Caught while writing PR #117's body. `--check` reports the inventory this slice actually ships, and it is not
the one the baseline above read:

```
PR-1b inventory (tests/observability/expected-targets.yaml @ 3dce4737)   43 jobs, 43 targets
                          38 required, 5 not-required
feat/victoriametrics HEAD (same file)                                    55 jobs, 55 targets
```

The difference is PR-2's own commits editing the same file (`9a52ae28`, `f506965d`, `34cdf9f5` — +121/−25):
**19 jobs added, 7 removed** (`blackbox-blocky` … `openbao-transit` in; `blackbox-flux-control-plane`,
`cloudnative-pg`, `hubble`, `longhorn`, `openbao`, `prometheus-blackbox-exporter`, `blackbox-general-http-prober`
out). Net +12 = 55.

The baseline block above says "inventory: 55 jobs, 52 targets" and "43 of 52 absent". Three problems:

1. It read the inventory **from `feat/victoriametrics`**, whose working tree already contains PR-2's commits. So
   the list it measured against is the list PR-2 itself delivers — jobs that by construction cannot be absent
   *before* PR-2 runs.
2. 55 jobs but "52 targets" contradicts the file, which has 55 jobs and 55 targets, one each.
3. `longhorn-backend` — one of the two "present but DOWN" rows — is **not in PR-1b's inventory at all**: it is
   one of the 19 jobs PR-2 adds. The row is still true about the live cluster, but it is PR-2 grading its own
   addition, not a pre-existing inventory entry.

**Consequence for T3.8's acceptance:** the honest pre-PR-2 baseline is taken against the **43-job** inventory,
and the "43 absent" number is inflated by an unknown subset of PR-2's own 19 additions. Do not carry it into
PR-2's verdict. The correct procedure is already forced by the sequencing: the `/targets` diff needs the
inventory on `main`, so it can only be taken **after PR-1b merges**, against the 43-job list, and again after
PR-2 with the 55-job list. The number to move to zero is measured at those two points, never inferred from the
block above.

**What the block above still legitimately proves:** `live pools NOT in the inventory: 0` — that measurement is
about the live side and is unaffected. It is also the reason no undeclared scrape exists.

### PR-1b outcome (session 3, 2026-10-22 — cut and gated, NOT pushed)

Executed the R6 task block for PR-1b. `forgejo/main` had moved past `8a3a268e` (`72bb0c1f`) to **`28c2ed00`**
(#114 plan-shape gate, #115 runner ConfigMap), so the cut was re-measured against the new tip.

| Fact | Measured |
|---|---|
| Worktree / branch | `~/workspaces/homelab.feat-observability-inventory` — `feat/observability-inventory`, cut from `28c2ed00`, `0 behind / 0 ahead` before the picks |
| Cherry-picks | **4/4 clean**, no conflict: `3dce4737` `1e50bb7a` `b72f8827` `8b0a1282` |
| Delivered SHAs | **`4375a872`** `88f8436b` `ac30e194` `1d5a285a` (rewritten identity — check these, never the originals) |
| Footprint | **5 files, +789 / −1** = 790 authored lines (the plan's 792 counted the same files differently) |
| `validate-changed.sh forgejo/main` | **PASS** — "Changed manifests touch no kustomization scope" (no manifest in the slice, by design) |
| `check-base-integrity.sh --base forgejo/main --all` | **PASS** — ancestry `28c2ed00`, tree-drift clean, no file overlap with base moves |
| `check-adr.sh --base forgejo/main` | **PASS** — 89 ADR files, 88 INDEX rows, 7/7 checks |
| `check-scrape-labels.sh` | **FAIL — inherited from `main`, not introduced** (see D-7) |

No push and no PR: R4's user gate is untouched, so the branch is local and unpushed with no upstream.

### D-7 — `check-scrape-labels.sh` is RED on `main` itself, and it is wired into nothing

The task block above lists `check-scrape-labels.sh` PASS as a PR-1b gate. That gate cannot pass, and the
slice is not the reason. Proven differentially — same script, same tree, two checkouts:

```
base   (pure forgejo/main @ 28c2ed00, /tmp/base-check)   rc=1  FAIL: 1 problem(s)
branch (feat/observability-inventory @ 1d5a285a)         rc=1  FAIL: 1 problem(s)
  [4] victoriametrics-probe (.../probes/victoriametrics-self-probe.yaml):
      lane-key target (ns:victoriametrics) resolves zero in-repo service definitions
      (operator-generated, no lever)
```

The verdicts are identical after path normalization: the 15 `pre-lane target` entries are chart-convention
debt reported at level `[4]`, and the single hard failure is the operator-generated `victoriametrics-probe`,
which has no in-repo Service to bind to. **Owner: PR-1c** (`605572ff`) rewrites this checker and introduces the
UNKNOWN allowlist that is exactly the mechanism for "operator-generated, no lever". So the gate is red before
PR-1c by construction and green after it — a sequencing fact, not a defect of PR-1b.

Second measurement, because it decides whether this blocks the merge: `rg 'check-scrape-labels' .forgejo/`
returns **nothing** — the script is wired into no workflow and no git hook (`core.hooksPath` unset). It is a
local verifier only, so its red state blocks no CI job. The PR body must say this plainly instead of claiming
a green gate.

Corrected PR-1b gate list: `validate-changed.sh`, `check-base-integrity.sh --all`, `check-adr.sh` PASS;
`check-scrape-labels.sh` recorded as RED-ON-BASE with PR-1c as its owner; `check-vmrules.sh` absent until PR-1d.

### D-8 — the docs route to `main` is bigger than "one stale slice table", and the new shape gate catches it

Measured `forgejo/main` @ `28c2ed00` against this branch:

| Doc | On `main` | Reality on this branch |
|---|---|---|
| `odd/tasks/victoriametrics-round-fix.md` | **ABSENT** — the whole 719-line execution plan | 719 lines, 11 commits of trail |
| `odd/tasks/victoriametrics-foundation.md` | pre-R2 copy (the S-1 slice table) | +244 / −37 lines: re-cut table + T0 closure |

So this is not a one-table correction: the entire round-fix plan has no route to `main`, and PR-1b's evidence
above lives only on `feat/victoriametrics`, which has no upstream.

**New obstacle, measured:** `main` now ships `scripts/check-odd-plan.sh` (T2 of
`odd/tasks/agentic-harness-standard.md`), which asserts the harness's four-part shape: a header carrying a
`Branch <type>/<slug>` line, plus `## Specs`, `## Tasks` and `## Log`. Run with `main`'s copy:

```
FAIL odd/tasks/victoriametrics-round-fix.md
  - header: no branch line (expected 'Branch `<type>/<slug>`')
  - missing '## Specs' section / '## Tasks' section / '## Log' section
FAIL odd/tasks/victoriametrics-foundation.md   (same four)
check-odd-plan: PASS 0 | FAIL 2
```

It does **not** block anything today: `rg 'check-odd-plan' .forgejo/` finds nothing, and T12 (scoped
enforcement over changed plans, "zero NEW failures vs baseline") is still `[ ]` on `main`. But the moment T12
lands, a docs PR carrying these two files fails it. That is a human decision, not a defect: migrate the two
plans to the harness shape, or land them legacy-shape with the debt recorded like the other 92.

Suggested cut once it is decided (docs-only, independent of PR-1b):

```
wt switch -c docs/victoriametrics-plan-record --base forgejo/main   # human-only
```

One commit taking both files' final state from `feat/victoriametrics` (`eae33a27`), gates `check-adr.sh` +
`check-base-integrity.sh --all`, then the same R4 user gate as every other slice.
