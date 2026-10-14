# ODD: Headscale operator to dedicated namespace + own policy

**Route:** delegated-direct (writer trigger: HR edit + new CNP + README + task doc span 2 areas: `infrastructure/.../headscale-operator/`, `apps/headscale/` lane flip). Coordinator plans/verifies/owns live migration; bounded writer for YAML only.
**Route note 2026-10-14:** writer trigger fired for Step A but runtime denied subagent (`permission.rejected`) — proceeded inline as documented fallback; no parallel writers used.
**Authorized by:** user 2026-10-14 (status quo indefensible: every controller owns its namespace + policy; inherited flux-system privilege is convenience, not architecture).
**Launch gate:** scoped-gate — builds green + zero NEW failures vs baseline. Live migration steps run ONLY with user present (controller downtime window) — sandbox never touches live uninstall.
**TDD:** disabled (manifests). Verification = static + live step-by-step with rollback checkpoint before EACH mutating step.
**Delivery strategy:** 3 work-unit commits (CNP+ns labels, HR move+migration, scrape+docs). Conventional, no attribution, no push. NEVER `wt`/`merge` (rebase only per explicit 2026-10-14 fix-session order onto `forgejo/main@7605b79`).
**Scope constraint:** `infrastructure/.../headscale-operator/{base/namespace.yaml (labels), NEW base/networking/cnp.yaml, base/helm-release.yaml (targetNamespace), README.md (fill the empty one with the rationale)}` + `apps/headscale/base/networking/cnp.yaml` (:50443 ingress lane ns-pin flip flux-system→headscale-operator). This PR ships ONLY move + policy + lane. Explicitly OUT: chart version bump (stays 0.5.1), CRD policy changes, workload (Headscale CR) edits beyond nothing, secret values, controller metrics `:8443` (moved to `odd/tasks/headscale-operator-metrics.md`, upstream `infradohq/headscale-operator#133`).
**Reference:** live proof 2026-10-14 (controller-manager v0.6.1 Running in flux-system, HR Ready, 7 restarts reason Unknown/255 — diagnose memory/limits in Step 0); `flux-operator-cnp:8` (endpointSelector {} — the inherited privilege being vacated); `headscale-cnp` :50443 lane (SHORT ns pin MUST flip or reconcile breaks post-move); skill `workload-decision-review` (scrape-kind for the operator Deployment: stable Service? verify live — operator chart may expose metrics Service like it did `headscale-sample-metrics`); namespace-contract (controller ns labels + zone).

## Step 0 — verify inputs (do NOT skip)

1. Restarts diagnosis: `kubectl describe pod -n flux-system -l app.kubernetes.io/name=headscale-operator` (lastState + events) + memory working set vs limits (chart defaults?). Record: crash cause or inconclusive.
2. Read `headscale-operator/base/namespace.yaml` (currently label-free?) + namespace-contract guide → decide labels (zone + scrape gating).
3. Live inventory: `kubectl get hr -n flux-system headscale-operator -o yaml` (storage secret name for the helm release — needed for migration), `kubectl get crd | grep headscale` (exact versions), `headscale nodes list` (node count — rollback blast radius).
4. Confirm NO other flux-system rule the operator silently rides (grep flux-operator-cnp lanes vs operator's actual egress: API:6443, DNS, :50443, world:443, :8080 metrics?) — every inherited lane becomes an explicit lane in the new CNP. Miss one = self-inflicted outage.

## A — dedicated-namespace policy + labels (no move yet)

1. Label `headscale-operator` ns (zone per contract; `metrics-scrape` if operator metrics get scraped in C).
2. NEW `base/networking/cnp.yaml` for the operator: ingress minimal (what dials it? health probes? scrapers — verify, don't invent), egress: kube API:6443 + DNS (inherited CCNP, don't duplicate) + headscale-system:50443 + metrics/scrape lanes per C. Wire into kustomization. Static green.

## B — the move (live, checkpointed, user present)

1. Checkpoint: `kubectl get headscale,headscaleuser -A -o yaml > /tmp/pre-move-backup.yaml` (CR instances, NOT secrets).
2. Verify CRD preservation strategy: confirm uninstall keeps CRDs (helm3 default) AND Flux won't prune the CRs (check HR/KS prune settings) — abort to report if either is destructive.
3. Flip `targetNamespace: headscale-operator` → Flux reinstalls chart there (controller downtime window: reconcile paused, data plane unaffected — sts keeps running, tailnet stays up).
4. Verify adoption: new controller-manager Running in headscale-operator ns; CRs show Ready; `HeadscaleUser` reconciles (watch logs 5 min, zero `dial ... i/o timeout`); old flux-system deployment gone.
5. Rollback (if adoption fails): revert targetNamespace → Flux reinstalls back; CRs re-adopted (same group/version). Document outcome either way.

## C — flip the headscale ingress lane + operator scrape + docs

1. `apps/headscale/base/networking/cnp.yaml`: :50443 lane `k8s:io.kubernetes.pod.namespace` flux-system → headscale-operator. (Touches feat/headscale-owned file — if that branch is unmerged, coordinate order: this lane flip ships WITH the move, never before.)
2. Operator scrape object (skill verdict at execution: stable Service → ServiceScrape else PodScrape) + CNP lane for it.
3. Fill operator README (the rationale that was missing: why dedicated, what it owns) + delete nothing else.
4. Commits: `feat(headscale-operator): own namespace with dedicated policy`, `feat(headscale-operator): migrate controller across namespaces`, `feat(headscale-operator): scrape controller metrics`.

## Acceptance criteria

- Controller Running ONLY in headscale-operator ns; flux-system copy gone; zero flux-system privilege relied upon (evidence: `hubble observe` or policy verdict walk for :50443 path).
- Reconcile healthy 15 min post-move (evidence: log tail).
- Static gates green; `check-adr.sh` PASS.
- Follow-ups (NOT here): chart bump (tested-pair doctrine), resource tuning from Step 0 findings, Grafana dashboard for operator metrics.

## Progress

- [x] Step 0 restarts cause + labels + inventory (2026-10-14 live: pod controller-manager-f5bd657d799lw Running, 7 restarts lastState Terminated Reason Unknown/255 — NOT OOMKilled, Events none → inconclusive, no memory-pressure evidence; limits 500m/128Mi req 10m/64Mi; probes :8081 /healthz+readyz, metrics :8443; HR storageNamespace flux-system v1; 4 CRDs headscale.infrado.cloud; CRs: 1 Headscale headscale-sample + 1 HeadscaleUser platform-owner — blast radius mínimo; scoped builds PASS, global FAILs pre-existing)
- [x] A static green (2026-10-14: new base/networking/cnp.yaml sole :50443 egress lane; ns s3-client removed; ccnp-infra-controllers In-list +headscale-operator per authorized scope expansion; scoped builds + check-namespaces + kubeconform PASS)
- [ ] B moved (static done, ADOPTION PENDING live post-merge: checkpoint /tmp/pre-move-backup.yaml 4.8K 2026-10-14 11:40; flip authorized by user; HR targetNamespace→headscale-operator committed — Flux reconcile, new controller-manager Running in headscale-operator ns, CRs Ready, 5-min log watch, old flux-system deployment gone, all still to prove live post-merge)
- [ ] C lane flip + docs (static done, ADOPTION PENDING live post-merge: :50443 lane ns-pin→headscale-operator committed; metrics server NOT in this PR — split to odd/tasks/headscale-operator-metrics.md; VMServiceScrape only after live :8443 proof post-merge; README rationale filled; scoped builds + check-namespaces PASS)
- [x] Fix session 2026-10-14 (post-review NOT READY): source renamed `repository-helm.yaml` → `repository-oci.yaml` (R100, kustomization updated, base build PASS); rebased onto `forgejo/main@7605b79` (PR #17 merged — `apps/headscale/base/networking/cnp.yaml` resolved keeping BOTH `:9090` observability stanza from main + `:50443` pin flipped to `headscale-operator`); metrics `:8443` `values.args` removed from this PR to `odd/tasks/headscale-operator-metrics.md` (upstream `infradohq/headscale-operator#133`); B/C returned to `[ ]` as ADOPTION PENDING live post-merge. Historia lineal: el commit intermedio que activaba métricas en este PR se dropeó (rama privada sin push) — el árbol es el que vale.

## Step 0 findings (live 2026-10-14)

- Crash cause: inconclusive (no OOMKilled, no Events; patrón ~24h + exit 255 sugiere causa node-level, no evidencia para tuning aquí — follow-up fuera de scope).
- Labels: zone infra KEEP, metrics-scrape true KEEP (canonical, funcional), s3-client true REMOVE (huérfano).
- Gap: ccnp-infra-controllers In-list sin headscale-operator → pendiente decisión de scope.
