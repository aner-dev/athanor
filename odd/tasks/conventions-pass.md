# Feature: Conventions heterogeneity pass

**Route:** direct inline (sequential; user approved "si").
**Authorized by:** user 2026-10-03.
**TDD:** disabled (docs). Checks: link refs grep (done — zero), `git status`.
**Delivery strategy:** `single-pr` — 2 commits (renames, content fixes).
**Scope constraint:** sequential inline. No content rewrites beyond §2 paths + README + honest rename. AGENTS.md/opencode.json untouched.

## Checklist

- [ ] C1 — Renames (zero refs verified): naming-conventions.md → naming-decisions-log.md; CiliumClusterWideNetworkPolicy-manifest.md → cilium-clusterwide-network-policy-manifest.md; CiliumNetworkPolicy-manifests.md → cilium-network-policy-manifests.md.
- [ ] C2 — Content: file-naming §2 paths (clusters/athanor/sources, controllers/core+extended); kinds/README scope + index (2 files + cross-links to CNP docs where they live).
