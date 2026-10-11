# ODD Follow-up: Grafana VMUser token wiring + stale doc paths

**Route:** inline only (small, understood). No subagents.
**Authorized by:** user 2026-10-10 (from PR #4 READY-WITH-NOTES review).
**Launch gate:** PR #4 merged.
**TDD:** disabled (manifests). Verification = live checks below.
**Delivery strategy:** single work-unit commit. Conventional commits only, no attribution, no push.
**Scope constraint:** VMUser token ESO creator + stale doc path sync only. Explicitly OUT: new dashboards, L6.

## Problem

PR #4 wires `metrics-db-vmuser-grafana.yaml:10` with `tokenRef:
grafana-auth-token`, but no ESO creator and no VMAuth exist in-repo — the
object sits degraded. Separately, `docs/adr/062` and
`docs/guides/observability-stack.md` still point at the deleted
`infrastructure/configs/observability/grafana/` stub path.

## Actionable Checklist

- [ ] G1 create the ESO ExternalSecret (or equivalent) producing `grafana-auth-token` with the VMUser credential, verify the object leaves degraded state
- [ ] G2 update the two stale doc paths to `apps/observability/grafana/`

## Acceptance Criteria

- VMUser/ServiceScrape green against the token-backed endpoint (or honest red on merit).
- `rg infrastructure/configs/observability/grafana/` returns zero hits (excluding history/TILs).

## Applicable Checks

- `kustomize build` + `validate-kubeconform.sh` on touched overlays.
- Live object status check (needs kubeconfig, never blind).
