# ODD: design-cilium-policy — repair dead references + review severity ladder

**Route:** dedicated worktree (branch `refine/cilium-skills`). Base = the `main` commit that
adds THIS task file (record the SHA at launch — do not assume a SHA written here, since adding
this file moves `main`). Owns ONLY `.opencode/skills/design-cilium-policy/**`. No other skill,
no cluster manifest, no CCNP/CNP file is touched.
**Authorized by:** user 2026-10-17 (explicit request for this ODD prompt; hybrid repair shape
confirmed same day). Implementation authorized in this worktree only; outside it stay read-only
except this task file.
**Launch gate:** record `main` HEAD at launch. This task file committed single-file to `main`
BEFORE the worktree branches (ODD committed-base rule); commit hash mirrored to Engram topic
`odd/refine-cilium-skills/tasks`. BASE CAVEAT recorded at draft time: `main` is diverged from
`forgejo/main` (`ahead 15, behind 14`) and the tree is dirty (`M opencode.json` + 5 untracked
`odd/tasks/*.md`). Branch from the recorded HEAD; do NOT rebase or merge `main`. No push, no PR,
no merge without explicit user order.
**TDD:** not applicable (agent-instruction markdown; no unit runner in this area). Verification =
every `references/` path declared in `SKILL.md` resolves on disk, plus a read-only live rehearsal
of Phase 0 against the real cluster. No invented RED.
**Delivery strategy:** 3 work-unit commits (T0 evidence, T1 repair, T2 ladder), then T3
countercheck. Conventional commits only, no attribution, no push.
**Delegation mandate:** NONE — direct mode. Task touches 1 directory / ≤3 files, no unknown
codebase region, so neither the mapping trigger (4+ files) nor the writer trigger (2+ non-trivial
files) fires. Execute inline; do not spawn scouts. This routing decision is recorded here so
skipped delegation is observable rather than silent.
**Scope constraint:** make `design-cilium-policy` do what it already claims to do, plus add the
review severity ladder. NOTHING else. Explicitly OUT:
(a) a repo-wide skill-reference validator in `tests/`/`.forgejo/` — that is the root-cause cure
but it is its own deliverable and would make this branch mix two ideas; name it as a follow-up,
do not build it;
(b) any edit to `net-probe`, `namespace-contract`, `values-review`, `app-template-workload`,
`helmrelease-baseline`, or `_shared/`;
(c) any CCNP/CNP manifest edit — this branch writes zero cluster YAML and cannot break networking
by construction;
(d) importing external Cilium skill content (see Reference: upstream stance — cite, never copy).
**Reference:**
- Downstream evidence for this task: external skill survey 2026-10-17 (Engram obs 718,
  topic `skill-surface/agent-skills-evaluation`).
- Upstream stance: `cilium/cilium` issue **#43656**, CLOSED `not_planned` 2026-02-06. joestringer:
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

## T0 — Evidence (read-only, do NOT skip)

1. Confirm the defect independently. Enumerate every `references/` path declared in
   `.opencode/skills/design-cilium-policy/SKILL.md` and prove each is absent from the repo.
   Declarations to date (verify, do not trust this list):
   `SKILL.md:27` and `:28` → `references/ccnp-cached.yaml`; `:35` → `references/analysis-checklist.md`;
   `:49` → `references/cnp-schema.md`; `:55` → `references/validation.md`.
2. Prove the blast radius: Phases 0.5, 1, 2 and 3 are inert as written; Phases 0 and 4 are
   self-contained.
3. Prove the convention split: skills that need payload use `assets/` and those files EXIST
   (`app-template-workload/assets/app-template-baseline.json`,
   `helmrelease-baseline/assets/helmrelease-envelope.json`), while `references/` ships nothing
   anywhere in the repo. `references/` is declared in the template but is not a live convention.
4. Confirm the repair shape matches what the user confirmed (hybrid, see T1). If evidence
   contradicts the confirmed shape, STOP and report before editing anything.
5. Commit evidence log (no source edits): `docs(skills): record design-cilium-policy reference defect`.

## T1 — Repair the dead references (hybrid shape, user-confirmed 2026-10-17)

- `references/analysis-checklist.md` — AUTHOR. Phase 1 is MANDATORY and the checklist *is* the
  phase's substance; it earns separation.
- `references/cnp-schema.md` — AUTHOR. Phase 2's authoring surface is the largest block; the file
  keeps `SKILL.md` readable.
- `references/validation.md` — DROP the reference, KEEP the inline steps. `SKILL.md:55-59` already
  lists its three commands (`kubeconform`, `kubectl apply --dry-run=server`, CCNP-duplication
  check); the file is pure indirection.
- `references/ccnp-cached.yaml` — DROP the reference entirely. A committed snapshot of live cluster
  state rots silently and contradicts `net-probe`'s static-evidence prohibition. Replace Phase 0.5
  with a hard STOP: if `kubectl get ccnp -A -o yaml` fails, report the failure and the missing
  evidence and require an explicit user decision to proceed on unverified policy state. No cache,
  no silent degrade. If the user later insists on a cache, it must carry a generation timestamp and
  `SKILL.md` must refuse to use it past a stated age.

Constraint: content authored into the new references must come from repo SSOTs — ADR-040
namespace-prefixed matchLabels, the Kustomization label taxonomy, and `design-cilium-policy`'s own
Phase 1 bullets. Never from generic Cilium docs; never from an external repo.

Commit: `fix(skills): restore design-cilium-policy reference payload`.

## T2 — Review severity ladder + L7 enforcement check

1. Replace the qualitative gap list at `SKILL.md:71-73` with an explicit severity ladder. Port the
   taxonomy, write our own prose:
   - Removal of a default-deny policy in a namespace → CRITICAL, **conditioned on no other policy
     providing isolation**. The condition is mandatory: an intentional swap for an equivalent
     policy is not a finding, and without the condition the ladder cries wolf.
   - Egress `toCIDRSet: [{cidr: 0.0.0.0/0}]` with no `except:` for sensitive CIDRs → CRITICAL.
   - Duplicate `egressIP` across two policies → silent connection breakage.
2. Add the L7/Envoy check as a FIRST-CLASS check, not a footnote: a CNP carrying `rules: http:` only
   enforces if the L7 proxy is in the path. This is live, not theoretical — five files in the repo
   carry L7 rules (verified per-file, `http:` under `rules:`):
   - `infrastructure/controllers/core/security/openbao/base/networking/cnp.yaml:166`
   - `apps/headscale/base/networking/cnp.yaml:35`
   - `infrastructure/controllers/core/storage/longhorn/base/networking/cnp.yaml:84`
   - `infrastructure/controllers/core/networking/cilium/base/networking/cnp.yaml:173`
   - `infrastructure/controllers/core/system/flux-operator/base/networking/cnp.yaml:37`

   GOTCHA: verify by per-file grep for `kind: Cilium.*NetworkPolicy` AND `^\s+http:` in the SAME
   file. A two-step intersection (files containing `http:` × files containing `kind: Cilium`)
   produces false positives — e.g. `apps/forgejo/base/networking/cnp.yaml:38` only *mentions* the L7
   block in a comment. It is not an L7 file.
   State the check in the skill; do NOT edit any of those CNPs on this branch.
3. Applicability guard: record that the ladder's ClusterMesh and `CiliumEgressGatewayPolicy` rows
   from the source skill are DELIBERATELY EXCLUDED — single-node cluster (AGENTS.md), no ClusterMesh,
   no egress gateway. Dropping them is a decision, not an oversight.
4. `metadata.version` → `0.0.2`. Keep `status: experimental` — the promotion rule in `net-probe`
   gates promotion, and this skill has not been reheard since the repair.

Commit: `refine(skills): add review severity ladder and L7 enforcement check`.

## T3 — Countercheck (read-only, live where safe)

1. Re-run the T0 enumeration: every declared `references/` path now resolves. This is the primary
   acceptance test and must be green.
2. Rehearse Phase 0 read-only against the live cluster: `kubectl get ccnp -A -o yaml` returns the 8
   production CCNPs in `infrastructure/controllers/core/networking/cilium/production/network-policies/`.
   Confirm the repaired flow yields the documented summary shape.
3. Census the current policy state so the ladder's new rows are recorded as known-vacuous or
   known-hit: 34 files match `kind: Cilium*NetworkPolicy`; zero `0.0.0.0/0` and zero `except:` under
   `infrastructure/`. A clean census now is the baseline for future runs.
4. Commit: `docs(skills): verify reference repair and record policy census`.

## Acceptance criteria

- Zero unresolved `references/` paths in `design-cilium-policy/SKILL.md`; the T0 enumeration re-run
  is green. This is the gate that must not be waived.
- Phase 0.5 no longer degrades silently on a missing cache.
- Severity ladder present and conditioned; L7/Envoy check present and grounded in the five real
  files listed in T2.2.
- `net-probe`, `namespace-contract`, `values-review`, `app-template-workload`,
  `helmrelease-baseline`, `_shared/`, and every CCNP/CNP manifest are byte-identical to base — prove
  with `git diff --stat`.
- No push, no PR, no merge. Worktree reports ready; review runs in a FRESH session (AGENTS.md
  worktree-closure rule).

## Deliberately not done

- Repo-wide skill-reference validator (the root-cause cure) — named as a follow-up, not built.
- Any external-skill content import. Upstream closed that door; cite, do not copy.
- Any cluster-side policy change. This branch cannot break networking by construction.
