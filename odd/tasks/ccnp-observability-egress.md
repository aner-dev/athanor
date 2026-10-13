# ODD: CCNP observability egress for service scrapes + skill harvest

**Route:** direct-inline first (single area: `infrastructure/.../cilium/`), delegated-direct only if mapping exceeds 4 files. Writer trigger fires at 2+ non-trivial files → delegate ONE bounded writer for the YAML, coordinator verifies+commits.
**Authorized by:** user 2026-10-13 (review concluded 2026-10-13 in feat/headscale session: lane 1b fail-closed, zero live matches, service scrapes network-dead).
**Launch gate:** scoped-gate — touched overlays build green + zero NEW failures vs baseline (`git stash` rebuild comparison for kube-linter).
**TDD:** disabled (manifests). Verification = static builds + live proof in USER shell (no kubeconfig in sandbox — never run cluster reads blind).
**Delivery strategy:** 2 work-unit commits (A fix, C skill). Conventional commits, no attribution, no push.
**Scope constraint:** `.../cilium/production/network-policies/ccnp-infra-observability-baseline.yaml` + `.opencode/skills/workload-decision-review/SKILL.md` (+ task doc) ONLY. Explicitly OUT: workloads (convergence in feat/headscale AFTER proof), new ADR (ADR-063 still Proposed — supersession invalid per ADR-053; record as Related when design lands), Loki, Grafana dashboards, secret values.
**Reference:** review evidence — lane 1b `ccnp-infra-observability-baseline.yaml:21-29` (fail-closed, `No resources found`); ingress `...:86-108` (all-ports, vmagent+blackbox); owner wiring cilium production `kustomization.yaml:12`; two-plane doctrine ADR-063 (Proposed); dedup precedent (cnp-vmagent-scraper promoted 2026-10-06); selectors `vmagent-metrics-collector.yaml:26-33`.

## Step 0 — re-verify (main is NEWER than the review base; do NOT skip)

1. Re-read the CCNP file top to bottom — confirm lanes 1a/1b/ingress unchanged vs review.
2. `rg -rn "scrape-target" apps/ infrastructure/.../victoriametrics/ | head` — confirm still zero pod-carriers (except CNPG `pod`).
3. `rg -ln "metrics-scrape" apps/*/base/namespace.yaml infrastructure/.../base/namespace.yaml` — census of labeled namespaces.
4. Live (user shell, paste results back): `kubectl get vmservicescrape -A`, vmagent targets page (UP/DOWN per job), `hubble observe --verdict DROPPED` filtered vmagent→app pods.
If Step 0 contradicts the review (e.g. egress already fixed on main), STOP and report instead of duplicating.

## A — egress sibling lane for service scrapes (the fix)

1. Append to `ccnp-vmagent-egress`: `toEndpoints` with the canonical long key `io.cilium.k8s.namespace.labels.athanor.io/metrics-scrape: "true"` (NEVER the dead `io.kubernetes.pod...` variant — see namespace-contract anomalies), `toPorts` pinned to metrics ports (`9090` TCP; include `9187` only if a live consumer needs it — verify, don't speculate).
2. Keep lanes 1a/1b untouched (pod-gated paths stay valid for CNPG-style labeled pods).

## B — ingress port-pin decision (decide in-session, don't drift)

Weigh: current all-ports (simple, matches single-owner doctrine) vs pinned `:9090`-style (least-privilege, more churn per new exporter). Record verdict + reason in this doc. No change is an acceptable outcome — but it must be explicit, not omitted.

## C — skill harvest (after A is live-proven, never before)

Patch `.opencode/skills/workload-decision-review/SKILL.md`: new census row *"Metrics reachability (RED plane)?"* — CCNP-covered-via-label → lane per-workload PROHIBITED (record CCNP owner + live-proof gate); uncovered → namespace label preferred, interim lane only with convergence follow-up. Document RED (`metrics-scrape` ns = reachability) vs discovery (`scrape-target` objects = VMAgent selection) split + the 1b fail-closed gotcha (headscale `b502fa2` as case study: green static, dead network). Mandatory live-proof gate for scrape verdicts (target UP / no hubble drops) + provenance (live vs cached).

## D — verify + commit

1. Static: cilium overlays build green; kubeconform (missing-schema skips OK, zero invalid); kube-linter zero NEW vs stash-baseline; `check-namespaces.sh` + `check-scrape-labels.sh` PASS; `check-adr.sh` PASS.
2. Commit 1: `fix(cilium): open vmagent egress for namespace-gated service scrapes`. Commit 2: `docs(skills): encode RED-plane scrape census from CCNP egress fix`. No push.

## Acceptance criteria

- Lane 1b no longer the sole service-scrape path (evidence: file:line of new lane).
- Live: a previously-dead service scrape shows target UP (evidence: pasted output).
- Skill diff contains the census row + gotcha + gate (evidence: file:line).
- Follow-ups (NOT here): feat/headscale convergence (revert lane + ns label), Grafana dashboards, Loki.

## Progress

- [ ] Step 0 re-verified on main
- [ ] A implemented + static green
- [ ] B decided + recorded
- [ ] Live proof pasted (user shell)
- [ ] C skill patch + static green
- [ ] D two commits (ids recorded here)
