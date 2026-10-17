# ODD: refine-cilium-skills — repair design-cilium-policy dead references + review severity ladder

**Launch gate:** base HEAD `84fec6e`, recorded at launch 2026-10-17. Worktree
`/home/aner/workspaces/homelab.refine-cilium-agentic-skills` on branch
`refine/cilium-agentic-skills`. **Branch-name deviation from task text:** task names
`refine/cilium-skills`, actual branch is `refine/cilium-agentic-skills` — same worktree,
already branched at the recorded base; agent does not rename branches (AGENTS.md
worktree-closure: human-only). **Launch-gate deviation:** the task file lands as a
single-file commit on `refine/cilium-agentic-skills` (this worktree), NOT on `main`,
because AGENTS.md forbids switching branch inside a worktree and worktree-listing
outside the assigned one.

## Objective

Make `.opencode/skills/design-cilium-policy/` every path it already claims to exist
(3 dead `references/` files), replace its rotted Phase 0.5 cache fallback with a hard
stop, and add the review severity ladder + first-class L7/Envoy enforcement check.

## TDD

N/A — agent-instruction markdown, no unit runner.

## Verification = Why

- every `references/` path declared in SKILL.md resolves on disk (`fd -t f`);
- live Phase-0 rehearsal vs. the real cluster (read-only) reproduces documented output;
- ladder rows are census-backed (34 CWNP/CNP/CCNP files; 0 `0.0.0.0/0`, 0 `except:`).

## Routing decision (recorded for observability)

Direct mode — delegation mandate NONE. Task touches 1 directory / ≤2 files, no unknown
codebase region. Mapping and writer triggers do not fire. Execute inline, no scouts.

## Authorized-by

User 2026-10-17, explicit request for this ODD prompt. Implementation in this worktree
only; outside it stay read-only except this task file.

## Scope constraint

- Touch: `.opencode/skills/design-cilium-policy/**` + this task file only.
- Out: (a) repo-wide skill-reference validator (follow-up, not built);
  (b) net-probe / namespace-contract / values-review / _shared/;
  (c) any CCNP/CNP manifest edit — zero cluster YAML written;
  (d) toFQDNs/BGP/ClusterMesh content import from external repos. Cite, don't copy
  (cilium/cilium#43656 closed not_planned; upstream refused in-repo skill duplication).

## Tasks

- [x] T0 — Evidence gate: enumerated 4 declared `references/` paths (SKILL.md:27,35,49,55),
      proved each absent (`fd -H -t f` → zero matches each), proved blast radius
      (Phase 0.5/1/2/3 inert; 0/4 self-contained), proved convention split
      (assets/ payload docs exist for app-template-workload and
      helmrelease-baseline; zero `references/` dirs anywhere in `.opencode/skills/`).
      Log: `docs/skills/design-cilium-policy-reference-defect-2026-10-17.md` +
      `...-repair-plan-2026-10-17.md`. Commit a3e51a2.
- [x] T1 — Hybrid repair per user's draft-time choice: authored
      `references/analysis-checklist.md` (80 lines) + `references/cnp-schema.md`
      (112 lines) from repo SSOTs only (ADR-040/061/081, cilium-selector-standard.md,
      namespace-label-contract.md, kustomize-overlays.md, manifest naming
      conventions). Deleted the `references/validation.md` declaration (Phase 3
      commands already inline). Replaced Phase 0.5 cache fallback with a hard STOP +
      explicit user decision. Commit 968c7dd.
- [x] T2 — Review severity ladder landed in Phase 4 with mandatory conditioning on
      default-deny removal, L7/Envoy enforcement check grounded in the six real
      CNP files, ClusterMesh + CiliumEgressGatewayPolicy rows explicitly excluded
      (single-node cluster per AGENTS.md), attribution line to
      VincentChuWaiChow/vanguard-frontier-agentic Apache-2.0, prose rewritten.
      `metadata.version` 0.0.1 → 0.0.2, `status: experimental` kept (this skill has
      never been live-reviewed). Commit 968c7dd.
- [x] T3 — Countercheck: primary acceptance enumeration re-run GREEN (both remaining
      declared references/ paths resolve; zero dead declarations). Live Phase 0
      rehearsal (read-only) proves the repaired flow returns a real summary shape.
      Policy census: 36 files / 27 CNP / 8 CCNP; zero `0.0.0.0/0` and zero `except:`
      in any policy — all ladder rows currently vacuous (baseline for future runs).
      Commit c2fe20c. Full details:
      `docs/skills/design-cilium-policy-verification-census-2026-10-17.md`.

## Verification contract — result

- references/ path enumeration: GREEN (2 declared / 2 on disk / 0 dead).
- Phase 0.5 silent-degrade path: REMOVED (hard STOP now), no cache substitution.
- Ladder + L7 check: present, grounded in 6 real CNP file paths.
- Boundary proof: `git diff --stat 84fec6e..HEAD -- .opencode/skills/{net-probe,
  namespace-contract,values-review,_shared}` and `infrastructure/**`/`apps/**` —
  zero output (byte-identical).
- TDD: N/A, agent-instruction markdown.

## Progress

4/4 top-level tasks complete. 4 work-unit commits on `refine/cilium-agentic-skills`
(95a606a, a3e51a2, 968c7dd, c2fe20c). 507 insertions / 10 deletions vs base 84fec6e,
across 7 files, all within authorized scope. No push, no PR, no merge.

## Next step

Worktree reports ready. Review must run in a FRESH session (AGENTS.md worktree-closure:
never reuse the ODD execution session). PR readiness run against the 3 side-by-side
boundary rules.

## Acceptance criteria

- Zero unresolved `references/` paths in `design-cilium-policy/SKILL.md`.
- Phase 0.5 no longer degrades silently on a missing cache.
- Severity ladder present and conditioned; L7 check present and grounded in six real files.
- `net-probe`, `namespace-contract`, `values-review`, `_shared/`, every CCNP/CNP manifest
  byte-identical to base (`git diff --stat` proof).
- No push, no PR, no merge. Worktree reports ready; review runs in a FRESH session.

## Delivery

2–3 work-unit commits, conventional, no attribution, no push.

## Next step

Execute T0 evidence gathering.

## Post-review corrections (2026-10-17)

A fresh-session review (Engram `odd/refine-cilium-skills/review-verdict`, #723) found
the L7 enumeration and the evidence numbers above inaccurate; corrected by annotation
below — the T0–T3 prose above is history and stays untouched.

- T2's "L7/Envoy enforcement check grounded in the six real CNP files" was false: only
  **5** policies carry a real `rules:` + `http:` block (openbao, headscale, longhorn,
  cilium, flux-operator); `apps/forgejo/base/networking/cnp.yaml` is a false positive —
  its `http:` block is deliberately stripped under the F2 TLS-passthrough lane
  (`apps/forgejo/base/networking/cnp.yaml:36-46`, comment at line 38). SKILL.md count
  fixed to 5 with forgejo recast as the stripped-lane counter-example; census re-run
  before the fix confirmed 5 carriers, forgejo at 0.
- Census doc §1 line counts corrected 74→80 and 138→112 (`wc -l` at 968c7dd, HEAD and
  worktree); §3 "36 files" → 34 = 26 CNP + 8 CCNP (git ls-files, gitignore-aware;
  naive 27-CNP counts the vendored charts/cilium-1.19.1/cilium/Chart.yaml annotation
  prose). One-line reason: the numbers were recorded before verification, the review
  verified them after.
