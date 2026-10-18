# ODD: cilium-selector-standard — executable Cilium selector standards

**Route:** direct inline (subagent runtime unavailable — 6 model failures recorded; inline fallback).
**Authorized by:** user 2026-10-15 (supersede ADR-040 now+commit; README fix; new convention doc; labels: block verified read-only, NO prune without proof).
**Branch:** `fix/cluster-networking`, base `forgejo/main@6d61b52`.
**TDD:** n/a (docs). Verification = `scripts/check-adr.sh` green + readback.

## Tasks

- [ ] T1: ADR-081 Proposed superseding ADR-040 (matchLabels/matchExpressions gate + whitelist pre-check), flip 040 status, INDEX row + chain (atomic)
- [ ] T2: Rewrite cilium/README.md whitelist section to mirror live helm-release list + restart requirement (docs-only, zero risk)
- [ ] T3: Create docs/conventions/cilium-selector-standard.md (executable gates A/B/C + audit queue)
- [ ] T4: labels: block verdict — DOCUMENTED NO-CHANGE (redundancy unproven both directions; removal needs restart + risks silent cluster-wide breakage for zero functional gain)
- [ ] T5: check-adr.sh green + one docs commit (conventional, no attribution, no push)

## Recovery

Revert single commit. labels: block untouched by design — nothing to recover there.
