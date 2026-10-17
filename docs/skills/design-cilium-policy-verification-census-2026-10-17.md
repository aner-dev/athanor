# Verification + policy census — design-cilium-policy repair (T3)

Date: 2026-10-17 · Worktree `homelab.refine-cilium-agentic-skills` (`refine/cilium-agentic-skills` @ `968c7dd`)

## 1. Acceptance enumeration — GREEN

Both `references/` paths declared in `design-cilium-policy/SKILL.md` resolve on disk:

| Declared path                        | On disk |
| ------------------------------------ | ------- |
| `references/analysis-checklist.md`   | ✅ 80 lines |
| `references/cnp-schema.md`           | ✅ 112 lines |

Zero dead declarations remain. `references/ccnp-cached.yaml` and
`references/validation.md` no longer appear anywhere in SKILL.md — Phase 0.5 is now a
hard STOP on missing baseline, and Phase 3's three validation commands stay inline at
their existing lines.

## 2. Live Phase-0 rehearsal (read-only; cluster reachable)

`kubectl get ccnp -A` returned **12 live CCNPs** (rows `ccnp-cnpg-instance-baseline` …
`ccnp-vmagent-egress`, all `True`). The task forecast 8; the honest number is 12 live
objects against 11 policy documents declared across 8 files in
`infrastructure/controllers/core/networking/cilium/production/network-policies/`
(per-doc breakdown: coredns 2, infra-observability 2, rustfs-s3-access 2, the rest 1).
The 12-vs-11 gap means one live CCNP has no declarative source in that folder — a
real finding, not a rehearsal artifact. It does NOT belong to this ODD task's scope
(skill repair only); flagged as follow-up evidence, not acted on.

The repaired Phase 0 → Phase 1 → Phase 2 flow produces the documented summary shape:
live CCNP names first, then per-namespace summary, then the
`## Proposed CNP/CCNP analysis` present-back block from `references/analysis-checklist.md`.

## 3. Policy census (baseline for future runs)

| Metric | Value |
| ------ | ----- |
| Policy files (CNP+CCNP) | **34** (26 CNP + 8 CCNP, gitignore-aware) |
| `k8s/CiliumNetworkPolicy` manifest files | **26** (a naive 27-CNP count only appears if the vendored `infrastructure/controllers/core/networking/cilium/base/charts/cilium-1.19.1/cilium/Chart.yaml` is counted — its `kind:` lines are prose inside an annotation string, not manifest declarations) |
| `k8s/CiliumClusterwideNetworkPolicy` files | **8** (ccnp-cloudnative-pg-operator-infrastructure, coredns ×2, entity-ingress-gateway-envoy, global-zero-trust-baseline, host-baseline-firewall, infra-controllers, infra-observability-baseline ×2, rustfs-s3-access ×2) |
| `toCIDRSet: 0.0.0.0/0` in a policy | **0** in `infrastructure/` + `apps/` YAML (the single `0.0.0.0/0` hit is PROSE in `apps/headscale/README.md:140`, an exit-node discussion, not a policy) |
| `except:` under CIDR selectors | **0** hits anywhere |

Ladder implication: all three ladder rows (default-deny removal, broad toCIDRSet,
except-carve-out absence) are currently **known-vacuous** across the tree — nothing
matches them in this tree today. This is the clean-slate baseline; any future run
whose census moves off zero is a genuine finding worth investigating.

## 4. Content attribution (T2)

Severity-ladder taxonomy ported from `VincentChuWaiChow/vanguard-frontier-agentic`
@ `master`, `skills/cilium/cilium-network-policy-review/SKILL.md` (Apache-2.0,
attributed inline in SKILL.md Phase 4). Prose rewritten. ClusterMesh + egress-gateway
rows deliberately excluded — single-node cluster.
No external Cilium skill content (`toFQDNs`/BGP/ClusterMesh) imported; the skill
cites cilium docs and cilium/cilium issue #43656, not copies.

## 5. Not done (follow-ups, recorded only)

- Repo-wide skill-reference validator (root-cause cure) — own deliverable, named not built.
- The 12-live-vs-11-declared CCNP drift — real cluster finding, out of this branch's scope.

## 6. Post-review corrections (2026-10-17)

A fresh-session review (2026-10-17) found this census misreported numbers, corrected
in place above. Annotation, not history rewrite: the original T0–T3 prose keeps its
recorded (wrong) figures; this section is the authoritative correction.

- §1 reference line counts: "74 lines" / "138 lines" were wrong. Verified actuals at
  `968c7dd`, at HEAD and in the worktree (`wc -l`): `references/analysis-checklist.md`
  = 80 lines, `references/cnp-schema.md` = 112 lines.
- §3 policy census: "36 files" was not reproducible. Verified actual
  (git ls-files, grep `^kind:`, vendored `charts/` excluded): **34 = 26 CNP + 8 CCNP**.
  A naive 27-CNP count includes the vendored
  `infrastructure/controllers/core/networking/cilium/base/charts/cilium-1.19.1/cilium/Chart.yaml`,
  whose `kind: CiliumNetworkPolicy` occurrences are prose inside an annotation string,
  not manifest declarations.
