# refine/blackbox-lanes — ODD task (tiny, extended end-to-end 2026-10-16)

Objective: align blackbox pod identity across policies AND keep the atuin
deletion — one causal unit. Root cause (verified live): Helm chart sets pod
label `app.kubernetes.io/name=prometheus-blackbox-exporter`
(helm-release leaves pod.labels empty; kustomize labels never reach
Helm-rendered pods). Policies hand-wrote `blackbox-exporter`, matching
nothing (exact string match, silent deny). The atuin deletion (70bc61d) is
correct ONLY with the CCNP fixed — do NOT revert it.

Scope: `infrastructure/.../ccnp-infra-observability-baseline.yaml`
(egress :83 + ingress lane 2 :158) + `blackbox-exporter/.../cnp.yaml`
(endpointSelector :10) + `blackbox-exporter/.../observability/scrape-service.yaml`
(VMServiceScrape selector :12, same identity class — required for the
self-scrape green gate) + atuin deletion (done). Explicitly OUT:
Service DNS names, kustomize metadata, vmagent lanes follow-up,
cnpg probe DNS (separate service-naming plane).

Evidence: live pod label `prometheus-blackbox-exporter` vs corrected
selectors (exact strings); vmagent identity checked healthy live
(`vmagent==vmagent`); no ADR created — pure bugfix under ADR-042/051,
not a decision change.

Pre-fix live battery (RED as predicted, 2026-10-16): blackbox self-scrape
`serviceScrape/blackbox-exporter/blackbox-exporter-scrape (0/0 up)`
(discovery gap — live Service also carries the prometheus-* label, so the
scrape selector matches nothing; adjacent follow-up, untouched);
`blackbox-cnpg-controller-manager` probe 656/656 failed (DNS `no such
host` on the svc name — adjacent service-naming finding, untouched).
Hubble relay unreachable from here (`:4245` refused) — drop-flow battery
deferred to user shell. Post-push green gate: self-scrape >0/0 up after
layer-02 reconcile; no green probe = not done.

Prior atuin-deletion evidence (70bc61d, still valid): lane matched the live
pod label (redundant, not dead); atuin not adopted live (zero impact);
its manifest ns carries `metrics-scrape: true` (covered by construction
once the CCNP identity above is fixed).

Deviation recorded: worktree branched from main BEFORE this task file was
committed (Step 0 order inverted by human-driven flow). Task committed as
first work-unit on the branch instead; traceability preserved here.

Checks: `kubectl kustomize` build on both touched kustomizations +
kubeconform with repo flags (record Cilium-schema gap if it fires) +
pre/post live battery above (pre = RED recorded; post needs push +
layer-02 reconcile).

Acceptance: 4 identity values corrected, atuin rule 3 gone, `git diff`
shows only those hunks, commits
`fix(networking): align blackbox selectors with live Helm pod label` +
`fix(networking): align blackbox scrape selector with live pod label`,
no push/PR/merge (human decides).
