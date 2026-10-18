# ODD: refine-cilium-skills — design-cilium-policy dead-reference repair + review severity ladder

**Route:** dedicated worktree `/home/aner/workspaces/homelab.refine-cilium-agentic-skills`,
branch `refine/cilium-agentic-skills`, base `84fec6e`, launched 2026-10-17. Owns ONLY
`.opencode/skills/design-cilium-policy/**`, this task file, and the `docs/skills/*` evidence
logs. No other skill, no cluster manifest, no CCNP/CNP file is touched.

**Authorized by:** user 2026-10-17 (explicit request for this ODD prompt; hybrid repair shape
confirmed same day; later same day, explicit order to resolve the `main` integration conflict and
leave the branch merge-clean). Implementation authorized in this worktree only; outside it stay
read-only except this task file.

**Launch gate:** base HEAD `84fec6e`, recorded at launch. Two launch deviations, recorded at the
time: (a) **branch name** — the plan names `refine/cilium-skills`, the worktree was already
branched as `refine/cilium-agentic-skills`; the agent does not rename branches (AGENTS.md:
worktrees are human-only); (b) **task-file location** — the plan requires this file committed
single-file to `main` BEFORE the worktree branches, but it landed on the branch instead. Deviation
(b) is what later produced the `main` add/add conflict recorded under "Post-review corrections".

**TDD:** not applicable — agent-instruction markdown, no unit runner in this area. No invented
RED. Verification = every `references/` path declared in `SKILL.md` resolves on disk, plus a
read-only live rehearsal of Phase 0 against the real cluster.

**Delivery strategy:** work-unit commits on the feature branch (T0 evidence, T1 repair, T2
ladder, T3 countercheck), then the review-driven correction, then the `main` integration merge.
Conventional commits only, no attribution, no push.

**Delegation mandate:** NONE — direct mode. Task touches 1 directory / ≤3 files, no unknown
codebase region, so neither the mapping trigger (4+ files) nor the writer trigger (2+ non-trivial
files) fires. Execute inline; do not spawn scouts. Recorded here so skipped delegation is
observable rather than silent.

**Scope constraint:** make `design-cilium-policy` do what it already claims to do, plus add the
review severity ladder. NOTHING else. Explicitly OUT:
(a) a repo-wide skill-reference validator in `tests/`/`.forgejo/` — that is the root-cause cure,
but it is its own deliverable and would make this branch mix two ideas; name it as a follow-up,
do not build it;
(b) any edit to `net-probe`, `namespace-contract`, `values-review`, `app-template-workload`,
`helmrelease-baseline`, or `_shared/`;
(c) any CCNP/CNP manifest edit — this branch writes zero cluster YAML and cannot break networking
by construction;
(d) importing external Cilium skill content (see Reference) — cite, never copy.

**Reference:**
- Downstream evidence for this task: external skill survey 2026-10-17 (Engram
  `skill-surface/agent-skills-evaluation`).
- Upstream stance: `cilium/cilium` issue #43656, CLOSED `not_planned` 2026-02-06. joestringer:
  the proposed skill was *"a trimmed down version of the information available in
  `Documentation/`"*; lizrice proposed pointing at existing docs *"rather than duplicating the
  content"*. There is no official upstream Cilium skill and the maintainer stance is explicitly
  anti-duplication.
- Ladder source (port the taxonomy, write our own prose): `VincentChuWaiChow/vanguard-frontier-agentic`
  @ `master`, `skills/cilium/cilium-network-policy-review/SKILL.md`. Apache-2.0 — attribute.
- Repo doctrine: `.opencode/skills/net-probe/SKILL.md:26-29` (static evidence never concludes a
  verdict) and `docs/conventions/netshoot-probe-standard.md`.
- Template that invited the defect: `_shared/SKILL_TEMPLATE.md:28` — `references/<file>.md`.
- Cilium pin: `infrastructure/controllers/core/networking/cilium/base/repository-oci.yaml:10`
  = `tag: "1.20.2"`. Any version claim written into the skill must match this line.

## Objective

Make `.opencode/skills/design-cilium-policy/` do what it already claims: every `references/` path
it declares must exist on disk (3 were dead), the rotted Phase 0.5 cache fallback must become a
hard stop, and Phase 4 must gain the review severity ladder plus the first-class L7/Envoy
enforcement check.

## Tasks

- [x] **T0 — Evidence (read-only, do NOT skip).**
      1. Enumerate every `references/` path declared in `.opencode/skills/design-cilium-policy/SKILL.md`
         and prove each is absent from the repo. Declarations to date (verify, do not trust this
         list): `:27`+`:28` → `references/ccnp-cached.yaml`; `:35` → `references/analysis-checklist.md`;
         `:49` → `references/cnp-schema.md`; `:55` → `references/validation.md`.
      2. Prove the blast radius: Phases 0.5, 1, 2 and 3 are inert as written; Phases 0 and 4 are
         self-contained.
      3. Prove the convention split: skills that need payload use `assets/` and those files EXIST
         (`app-template-workload/assets/app-template-baseline.json`,
         `helmrelease-baseline/assets/helmrelease-envelope.json`), while `references/` ships nothing
         anywhere in the repo. `references/` is declared in the template but is not a live convention.
      4. Confirm the repair shape matches what the user confirmed (hybrid, see T1). If evidence
         contradicts the confirmed shape, STOP and report before editing anything.
      5. Commit the evidence log (no source edits).
      **Result:** all 4 declarations proved absent (`fd -H -t f` → zero matches each); blast radius
      confirmed (0/4 phases self-contained); convention split proven. Logs:
      `docs/skills/design-cilium-policy-reference-defect-2026-10-17.md` +
      `docs/skills/design-cilium-policy-repair-plan-2026-10-17.md`. Commit `a3e51a2`.

- [x] **T1 — Repair the dead references (hybrid shape, user-confirmed 2026-10-17).**
      - `references/analysis-checklist.md` — AUTHOR. Phase 1 is MANDATORY and the checklist *is* the
        phase's substance; it earns separation.
      - `references/cnp-schema.md` — AUTHOR. Phase 2's authoring surface is the largest block; the
        file keeps `SKILL.md` readable.
      - `references/validation.md` — DROP the reference, KEEP the inline steps. `SKILL.md:55-59`
        already lists its three commands (`kubeconform`, `kubectl apply --dry-run=server`,
        CCNP-duplication check); the file is pure indirection.
      - `references/ccnp-cached.yaml` — DROP the reference entirely. A committed snapshot of live
        cluster state rots silently and contradicts `net-probe`'s static-evidence prohibition.
        Replace Phase 0.5 with a hard STOP: if `kubectl get ccnp -A -o yaml` fails, report the
        failure and the missing evidence and require an explicit user decision to proceed on
        unverified policy state. No cache, no silent degrade. If the user later insists on a cache,
        it must carry a generation timestamp and `SKILL.md` must refuse to use it past a stated age.
      Constraint: content authored into the new references must come from repo SSOTs — ADR-040
      namespace-prefixed matchLabels, the Kustomization label taxonomy, and `design-cilium-policy`'s
      own Phase 1 bullets. Never from generic Cilium docs; never from an external repo.
      **Result:** `references/analysis-checklist.md` (80 lines) + `references/cnp-schema.md`
      (112 lines) authored from repo SSOTs only (ADR-040/061/081,
      `docs/conventions/cilium-selector-standard.md`, `docs/guides/namespace-label-contract.md`,
      `docs/conventions/kustomize-overlays.md`, manifest-naming conventions). `validation.md`
      declaration deleted; Phase 0.5 rewritten as the hard STOP above. Commit `968c7dd`.

- [x] **T2 — Review severity ladder + L7 enforcement check.**
      1. Replace the qualitative gap list at `SKILL.md:71-73` with an explicit severity ladder. Port
         the taxonomy, write our own prose:
         - Removal of a default-deny policy in a namespace → CRITICAL, **conditioned on no other
           policy providing isolation**. The condition is mandatory: an intentional swap for an
           equivalent policy is not a finding, and without the condition the ladder cries wolf.
         - Egress `toCIDRSet: [{cidr: 0.0.0.0/0}]` with no `except:` for sensitive CIDRs → CRITICAL.
         - Duplicate `egressIP` across two policies → silent connection breakage.
      2. Add the L7/Envoy check as a FIRST-CLASS check, not a footnote. Five files in the repo carry
         L7 rules (verified per-file, `http:` under `rules:`):
         - `infrastructure/controllers/core/security/openbao/base/networking/cnp.yaml:166`
         - `apps/headscale/base/networking/cnp.yaml:35`
         - `infrastructure/controllers/core/storage/longhorn/base/networking/cnp.yaml:84`
         - `infrastructure/controllers/core/networking/cilium/base/networking/cnp.yaml:173`
         - `infrastructure/controllers/core/system/flux-operator/base/networking/cnp.yaml:37`

         GOTCHA (keep this method): verify per-file — the file must match
         `kind: Cilium.*NetworkPolicy` AND carry `http:` immediately under `rules:`. A two-step
         intersection (files containing `http:` × files containing `kind: Cilium`) produces false
         positives — e.g. `apps/forgejo/base/networking/cnp.yaml:38` only *mentions* the L7 block in
         a comment, because its L7 block is deliberately stripped under the F2 TLS-passthrough lane.
         It is not an L7 file.
         State the check in the skill; do NOT edit any of those CNPs on this branch.
      3. Applicability guard: record that the ladder's ClusterMesh and `CiliumEgressGatewayPolicy`
         rows from the source skill are DELIBERATELY EXCLUDED — single-node cluster (AGENTS.md), no
         ClusterMesh, no egress gateway. Dropping them is a decision, not an oversight.
      4. `metadata.version` → `0.0.2`. Keep `status: experimental` — the promotion rule in
         `net-probe` gates promotion, and this skill has not been reheard since the repair.
      **Result:** ladder landed with mandatory conditioning; L7 check first-class; exclusion row
      recorded; attribution to `VincentChuWaiChow/vanguard-frontier-agentic` (Apache-2.0) with prose
      rewritten. Commit `968c7dd`.
      **Drift caught in review:** the shipped text said ">=6 policies" and listed
      `apps/forgejo/base/networking/cnp.yaml` — the execution drifted from this task's own GOTCHA
      and from the five-file list above. Corrected in `d90e1a9`; see Post-review corrections.

- [x] **T3 — Countercheck (read-only, live where safe).**
      1. Re-run the T0 enumeration: every declared `references/` path now resolves. This is the
         primary acceptance test and must be green.
      2. Rehearse Phase 0 read-only against the live cluster: `kubectl get ccnp -A -o yaml` returns
         the production CCNPs in
         `infrastructure/controllers/core/networking/cilium/production/network-policies/`. Confirm
         the repaired flow yields the documented summary shape.
      3. Census the current policy state so the ladder's new rows are recorded as known-vacuous or
         known-hit: 34 files match `kind: Cilium*NetworkPolicy`; zero `0.0.0.0/0` and zero `except:`
         under `infrastructure/`+`apps/`. A clean census now is the baseline for future runs.
      4. Commit the census.
      **Result:** enumeration GREEN (2 declared / 2 on disk / 0 dead); live Phase 0 rehearsal
      returned **12** live CCNPs (8 files / 11 documents declared in the repo tree) and the
      documented summary shape; census **34 files = 26 CNP + 8 CCNP**, zero `0.0.0.0/0`, zero
      `except:`. Commit `c2fe20c`. Details:
      `docs/skills/design-cilium-policy-verification-census-2026-10-17.md` (§§1-6).
      **Drift caught in review:** the first census write-up recorded 36/27/8 and an unverified
      "8 live CCNPs"; corrected in `d90e1a9` and in that doc's §6.

## Verification contract — result

- `references/` path enumeration: GREEN — 2 declared / 2 on disk / 0 dead.
- Phase 0.5 silent-degrade path: REMOVED (hard STOP), no cache substitution.
- Ladder + L7 check: present, conditioned, and grounded in the 5 real CNP carriers (shipped as 6
  — see Post-review corrections).
- Boundary proof: everything outside the authorized scope is byte-identical to base —
  `git diff --stat 84fec6e..HEAD -- .opencode/skills/net-probe .opencode/skills/namespace-contract
  .opencode/skills/values-review .opencode/skills/_shared infrastructure apps tests` → zero output.
  `apps/` is untouched, so no CCNP/CNP edit exists on this branch.
- TDD: N/A, agent-instruction markdown.

## Progress

4/4 top-level tasks complete, plus the review-driven correction and the `main` integration merge.
Work-unit commits on `refine/cilium-agentic-skills`: `95a606a` (tracker launch), `a3e51a2` (T0),
`968c7dd` (T1+T2), `c2fe20c` (T3), `83239c5` (tracker close), `d90e1a9` (post-review correction),
and the `main` integration merge recorded under Post-review corrections. 7 files changed versus
base `84fec6e`, all within authorized scope. No push, no PR.

## Acceptance criteria

- Zero unresolved `references/` paths in `design-cilium-policy/SKILL.md`; the T0 enumeration re-run
  is green. This is the gate that must not be waived.
- Phase 0.5 no longer degrades silently on a missing cache.
- Severity ladder present and conditioned; L7/Envoy check present and grounded in the five real
  files listed in T2.2.
- `net-probe`, `namespace-contract`, `values-review`, `app-template-workload`,
  `helmrelease-baseline`, `_shared/`, and every CCNP/CNP manifest are byte-identical to base — prove
  with `git diff --stat`.
- No push, no PR, and no feature→`main` merge without explicit user order. (The `main`→feature
  integration merge recorded below was explicitly ordered by the user on 2026-10-17.) The
  worktree reports ready; review runs in a FRESH session (AGENTS.md worktree-closure rule).

## Deliberately not done

- Repo-wide skill-reference validator (the root-cause cure) — named as a follow-up, not built.
- Any external-skill content import. Upstream closed that door; cite, do not copy.
- Any cluster-side policy change. This branch cannot break networking by construction.
- The live CCNP drift, 2 axes — named follow-up, not fixed here:
  `ccnp-cnpg-operator-egress` (live, no declarative source anywhere in the repo) and
  `ccnp-host-baseline-firewall` (file on disk, referenced by no kustomization).

## Next step

Local ground is merge-clean. Remaining, in order: (1) a FRESH-session review of the integration
merge commit (the merge moved HEAD, so the previous reviews no longer cover it); (2) push to
`forgejo` and open a `tea` PR — `forgejo` is canonical, `github`/`github-backup`/`origin` are
mirrors and never receive feature work; (3) merge from the PR, never with a local worktree merge.

## Post-review corrections (2026-10-17)

Two fresh-session reviews ran against this branch. Engram **topics** are cited rather than
observation IDs, which are unstable under upsert — the first review's record was overwritten by the
fix record, so read `odd/refine-cilium-skills/review-verdict-closure` for the surviving verdict and
`odd/refine-cilium-skills/pr-integration` for the integration finding.

- **L7 enumeration.** The first review found T2's "six real CNP files" false: only **5** policies
  carry a real `rules:` + `http:` block, and `apps/forgejo/base/networking/cnp.yaml` is a false
  positive (stripped L7 block, `:36-46`, comment at `:38`) — precisely the failure mode this task's
  own T2.2 GOTCHA warned against. Corrected in `d90e1a9`: the count fixed to 5, forgejo recast as
  the stripped-lane counter-example, `metadata.version` → `0.0.3`.
- **Evidence numbers.** The census write-up's §1 reference line counts (74/138) and its §3
  "36 files" were not reproducible. Verified actuals: 80/112 lines, and 34 files = 26 CNP + 8 CCNP.
  A naive 27-CNP count only appears if the vendored
  `infrastructure/controllers/core/networking/cilium/base/charts/cilium-1.19.1/cilium/Chart.yaml`
  is counted — its `kind:` lines are prose inside an `artifacthub.io/crds` annotation string, not
  manifest declarations. Corrected in `d90e1a9`; the census doc's §6 holds the authoritative
  figures.
- **`main` integration merge (this commit).** Launch deviation (b) above meant `main` added this
  same path after the base (`33c828f`, "docs(tasks): add refine-cilium-skills ODD plan"), so the
  branch carried a second, narrower version of the same document → a guaranteed add/add conflict.
  Resolution: the two texts were unified into this single feature document — the plan as the
  skeleton (tasks, routing mandate, scope, references, acceptance criteria, deliberate exclusions)
  with the execution results and the review corrections folded in. The plan's draft-time "do NOT
  rebase or merge `main`" was conditioned on a linear base; that condition was voided by deviation
  (b), and the AGENTS.md git integration gate governs instead (the branch was **private**:
  `git rev-parse --abbrev-ref '@{u}'` → no upstream). One resolution point (a merge) was preferred
  over replaying up to three conflicting commits via rebase. The merge moved HEAD, so the boundary
  the two reviews certified no longer covers HEAD: a fresh-session review of this commit is
  required before the PR.
