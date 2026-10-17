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

- [ ] T0 — Evidence gate: enumerate declared references/, prove absence (file:line),
      prove blast radius (phases 0.5/1/2/3 inert, 0/4 self-contained), prove
      convention split (assets/ convention: real payload files exist; nothing in
      references/). Commit: `docs(skills): record design-cilium-policy reference defect`.
- [ ] T1 — Repair shape (hybrid chosen at draft): author `references/analysis-checklist.md`
      + `references/cnp-schema.md`; DELETE validation.md reference (inline steps already
      at SKILL.md:55-59); DROP `references/ccnp-cached.yaml` → Phase 0.5 becomes a hard
      STOP on cache-miss, no silent degrade. Commit:
      `fix(skills): restore design-cilium-policy reference payload`.
- [ ] T2 — Severity ladder (Phase 4) with conditioning (default-deny removal ≠ finding
      unless no other policy provides isolation); L7/Envoy first-class check grounded in
      the six real CNP files; ClusterMesh + egress-gateway rows deliberately excluded
      (single-node cluster); `metadata.version` → 0.0.2, keep `status: experimental`.
      Commit: `refine(skills): add review severity ladder and L7 enforcement check`.
- [ ] T3 — Countercheck: re-run enumeration (green gate); live Phase-0 rehearsal
      (8 production CCNPs); census 34 policy files / 0 `0.0.0.0/0` / 0 `except:`.
      Commit: `docs(skills): verify reference repair and record policy census`.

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
