# ODD: CCNP observability egress for service scrapes + skill harvest

**Route:** direct-inline first (single area: `infrastructure/.../cilium/`), delegated-direct only if mapping exceeds 4 files. Writer trigger fires at 2+ non-trivial files → delegate ONE bounded writer for the YAML, coordinator verifies+commits.
**Authorized by:** user 2026-10-13 (review concluded 2026-10-13 in feat/headscale session: lane 1b fail-closed, zero live matches, service scrapes network-dead).
**Launch gate:** scoped-gate — touched overlays build green + zero NEW failures vs baseline (`git stash` rebuild comparison for kube-linter).
**TDD:** disabled (manifests). Verification = static builds + live proof in USER shell (no kubeconfig in sandbox — never run cluster reads blind).
**Delivery strategy:** 2 work-unit commits (A fix, C skill). Conventional commits, no attribution, no push.
**Scope constraint:** `.../cilium/production/network-policies/ccnp-infra-observability-baseline.yaml` + `.opencode/skills/workload-decision-review/SKILL.md` (+ task doc) + **amendment 2026-10-14 (user-authorized):** deletion of orphaned `.../local-path/base/observability/scrape-service.yaml` (+ its kustomization ref). Explicitly OUT: workloads (convergence in feat/headscale AFTER proof), KSM evaluation (own session with census), new ADR (ADR-063 still Proposed — supersession invalid per ADR-053; record as Related when design lands), Loki, Grafana dashboards, secret values.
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

**Verdict (2026-10-14, in-session): KEEP all-ports ingress — no change.**
Reason: (1) live exporters listen on heterogeneous ports (`9090` app default, `9402` trust-manager/cert-manager, `9115` blackbox, `9100` node) — a `:9090` pin would keep `:9402` targets network-dead and create churn per new exporter; (2) source identity is already pinned (vmagent/blackbox pods) and the target set is label-gated, so the marginal least-privilege gain doesn't pay the churn; (3) symmetric with egress lanes 1a/1b/1c, all port-open — pinning one side while the other stays open is theater. Revisit only if a new exporter introduces a sensitive non-metrics port on a scraped pod.
**Revision (2026-10-14, post-live-proof):** the port verdict stands, but its premise (ingress selection works) was FALSIFIED live — hubble showed Policy-denied drops to `:8080`/`:9500` AFTER lane 1c went live. Root cause: ingress `endpointSelector` ANDed pod-label + ns-label (comments promised OR), selecting exactly one pod cluster-wide. User-authorized fix in-session: selector reduced to ns-label-only, symmetric with egress 1c. No second label — three gates already bind blast radius (source identity + egress port pins + ns opt-in); a 4th label on the same pods adds friction, zero security.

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

- [x] Step 0 re-verified on main
- [x] A implemented + static green
- [x] B decided + recorded (ports: keep all-ports; selector premise falsified live → ns-only fix)
- [x] Live proof pasted (user shell)
- [x] C skill patch + static green
- [x] D commits (ids recorded here)

## Commits (no push, no attribution)

- `ac7341b` fix(cilium): open vmagent egress for namespace-gated service scrapes (+ ingress ns-only fix, + `:8429` from live miss)
- `2b4fb49` fix(observability): remove orphaned local-path service scrape
- `0dabcf0` docs(skills): encode RED-plane scrape census from CCNP egress fix
- `4e2f508` feat(tests): standardize netshoot probing with observability matrix
- `ba8683f` feat(security): draft read-only observer identity for agents (ADR-080, renumbered — 075/076-079 taken) — travels in THIS PR; Flux reconcile wiring is an explicit follow-up (base intentionally unwired, see rbac.yaml:5-6)
- `0aefa04` docs(odd): record known issues for review
- `2378319` fix(security): correct stale ADR-075 refs to 080
- `1d564ac` fix(cilium): add 8428 vmsingle scrape port to lane 1c
- `58553f6` fix(cilium): disambiguate 8428/8429 lane 1c comments (review nit — both lines claimed self-scrape `http`)
- DROPPED from this branch by rebase 2026-10-14: `4ab823d` docs(conventions) versioning.md → cherry-picked as `c77730e` on branch `docs/cluster-versioning` (no push, PR propia). Rebase: `git rebase --onto 4e2f508 4ab823d` — no new commit, SHAs above are post-rebase.

## Evidence (2026-10-14)

- Step 0: CCNP lanes 1a/1b/ingress unchanged vs review (`ccnp-infra-observability-baseline.yaml:16-29,97-108` pre-edit); `scrape-target` only on VMScrape objects + CNPG `pod` carrier (`apps/forgejo/base/storage/database-postgres.yaml:37`); `metrics-scrape` ns census = 20+ labeled namespaces (linkding, blocky, blocky-ui, longhorn, forgejo, forgejo-runner, velero, headscale-operator, openbao, cloudnative-pg, rustfs, cert-manager, blackbox-exporter, external-secrets, flux-operator, keda, node-exporter, atlas, atuin, victoriametrics, ntfy, kube-system); headscale-system NOT labeled (convergence follow-up, out of scope).
- A: new lane 1c at `ccnp-infra-observability-baseline.yaml:31-54` (post-edit). Port scope per user steer 2026-10-14 (granular, KEDA excluded): pinned toPorts `3000, 4000, 8080, 8200, 8888, 9000, 9090, 9402, 9500` — each resolved scrape-port-name → numeric: blocky `http`→4000 (helm-release.yaml:92-93), rustfs `s3-api`→9000 (cnp.yaml:17), openbao `http`→8200 (helm-release.yaml:101-102), external-secrets `metrics`→8080 (helm-release.yaml:114-117), ntfy `http`→8080, atuin `http`→8888, linkding `http`→9090, stakater `http-metrics`→9090 (service.port), trust-manager `metrics`→9402 (scrape comment), forgejo/blocky-ui `http`→3000; upstream-default tier: cert-manager→9402, cnpg→8080, longhorn `manager`→9500 (README range 9500-9600, single-port pin). EXCLUDED: 9187 (no VMServiceScrape consumer — CNPG rides pod lane 1a), flux-operator `http` numeric + local-path `metrics` existence (unresolved, need live discovery; no lane opened for them).
- Static: cilium production overlay builds green; kubeconform strict exit 0; kube-linter zero errors new AND baseline (zero NEW); `check-namespaces.sh` exit 0 (23 namespaces); `check-scrape-labels.sh` exit 1 BOTH new and baseline with identical 18 pre-existing probe-lane findings (order-only diff); `check-adr.sh` exit 1 byte-identical to baseline (3 pre-existing problems).
- B: keep all-ports ingress (reason above).
- E (scope amendment, user-authorized 2026-10-14): deleted orphaned `local-path-provisioner-scrape` VMServiceScrape (selected Service/port `metrics` exists nowhere — not in repo, not in Rancher upstream; provisioner exposes no `/metrics`). Local-path strategy: kubelet `:10250` resources (live, lane 3b) + PVC events via kubectl; KSM object-metrics gap accepted (single legacy consumer: ntfy `local-path-retain`). KSM standalone evaluation deferred to own session (NOT a prerequisite). Static: local-path observability + base overlays build green; scrape-labels findings unchanged at 18 pre-existing (deleted object contributed zero).
- Live 2026-10-14 (user shell, pre-apply — Flux tracks `main`, fix NOT live yet): `vmservicescrape -A` all operational except `forgejo-scrape` failed (missing secret `forgejo-metrics-token` — separate issue, untouched) and `local-path-provisioner-scrape` still present (deletion rides this branch, reconciles on merge). Hubble DROPPED from vmagent: →`longhorn-manager:9500` Policy-denied (longhorn-system IS ns-labeled — drop proves fix-not-live, and validates 9500 pin choice), →`vmalert:8080` (victoriametrics ns-labeled, 8080 in pin set), →`vmsingle:8429` verdict-none/DENIED — CAUGHT A MISS: self-scrape port `http` = 8429, absent from pin set → added `8429` to lane 1c (commit amended). Post-apply proof still pending: target UP page + zero drops.
- Live 2026-10-14 10:45 (user shell, POST both-fixes apply): `hubble observe --verdict DROPPED --from-namespace victoriametrics --from-label app.kubernetes.io/name=vmagent -f` clean for ~2 minutes, zero flows. Egress 1c + ingress ns-only gate VERIFIED live (negative proof). Positive proof (vmagent `/targets` UP per job) still pending user paste.
- Live 2026-10-14 10:49 (user shell, `curl localhost:8429/targets`): **vmalert:8080 UP** (979 samples after 278 historic fails) — previously-dead service scrape PROVEN UP, acceptance criterion met. vmsingle:8429 DOWN `connection refused` = L4 reachable, nothing listening (chart/Service port mismatch, NOT policy — workload layer, out of scope; 8429 pin stays for vmagent self UP). longhorn:9500 DOWN `404` = L4 reachable, wrong path `/v1/metrics` (scrape object fix, out of scope). cnpg probe DOWN DNS (`blackbox-exporter...svc` NXDOMAIN — separate issue). Multiple `0/0` jobs (cert-manager, external-secrets, rustfs, flux-operator, cilium, hubble, reloader, openbao-transit, blackbox) = discovery-plane gaps (selector matches nothing), pre-existing, out of scope. Verdict: POLICY LAYER TRANSPARENT — all remaining DOWNs are workload/discovery, none are drops.
- F (scope amendment, user-authorized 2026-10-14): net-probe standard — `docs/conventions/netshoot-probe-standard.md` (identity rule, naming, lifecycle, signals, prohibitions) + `.opencode/skills/net-probe/SKILL.md` v0.1.0 + smoke matrix section D (vmagent-identity ALLOWs `:8080`/`:9500`/`:8428`, outsider DENY). Static: `bash -n` OK; shellcheck unavailable in sandbox (mise/sops env gap, unrelated). Matrix live run pending user shell (post-merge; asserts require reconciled lanes).
- G (2026-10-14, 8428/8429 verdict, in-session): lane 1c lacked :8428 while smoke D probes vmsingle :8428/metrics. Repo disambiguates: :8428 = vmsingle http (remoteWrite/datasource/metrics), :8429 = vmagent http (targets page) + vmsingle snapshot admin. Fix: added :8428 to lane 1c with justification comment; smoke untouched (correct). Lane 4 (:8428 remote-write) stays; this lane covers scrapes.
- H (2026-10-14, FIX session re-verification, post-rebase): gates re-run green — cilium production+base overlays build green (validate-kustomize PASS 6/0/0); kubeconform exit 0 (69 valid, 0 invalid, 11 expected skips); kube-linter zero NEW vs main baseline (18 pre-existing vendored-chart findings both sides, byte-identical modulo path prefix); check-namespaces exit 0 (23 ns); check-scrape-labels exit 1 both sides, 18 lines sorted-identical (order-only diff); check-adr exit 1 both sides, 3 pre-existing problems byte-identical (header count delta 77/76 vs 76/75 = ADR-080 itself, zero new problems); smoke `bash -n` PASS. PENDING human confirmation: re-apply manual del CCNP es byte-idéntico al commiteado (Flux reconcilia al mergear).
- I (2026-10-14 ~11:36-14:58, Flux-revert gotcha, user shell): live state REGRESSED vs the 10:49 proof — vmalert:8080 UP→DOWN(timeout), vmsingle:8429 refused→timeout, longhorn:9500 404→timeout. Root cause CONFIRMED: Flux reconciled the CCNP from `main` and wiped the manual apply (`grep -c 8429` = 0 live; ingress back to ANDed `scrape-target: pod`; hubble Policy-denied DROPPED on :8080/:9500/:8429). Lesson: manual pre-merge applies have a shelf life of one Flux interval — live proofs must be re-taken right before merge, not trusted from hours earlier. Fix: user re-applied the 11-port committed version (`k apply -f ccnp-infra-observability-baseline.yaml`, 14:58) → hubble DROPPED follow went clean (zero flows, two consecutive follows). Positive proof (`/targets` vmalert UP) re-take pending — one curl before merge.
- J (2026-10-14 14:59, user shell): positive proof RE-TAKEN on the 11-port lane — `vmalert:8080 state=up` (949 samples, 3ms scrape; 25/27 historic fails from the revert window healing). Negative proof (zero hubble DROPPED) + positive proof (vmalert UP) both green on the committed version. Branch is merge-ready: push → PR → merge → verify Flux reconciles without flap.
- Known issues for review (pre-existing, untouched, NOT regressions): `forgejo-scrape` failed 36d (missing Secret `forgejo-metrics-token` — needs own ESO ceremony, separate workstream); cnpg probe DOWN DNS (`blackbox-exporter...svc` NXDOMAIN); vmsingle:8429 refused (chart port mismatch); longhorn:9500 404 (wrong scrape path); multiple `0/0` discovery gaps; `local-path-provisioner-scrape` still live in cluster until merge reconciles its deletion.
- DEBT for a future networking worktree (recorded 2026-10-14, NOT this PR): cross-namespace Gateway routes without ReferenceGrant. 7+ routes attach to `internal-gateway` (kube-system) from app namespaces — forgejo×3 (`apps/forgejo/base/networking/route-*.yaml`), ntfy, grafana, headscale, atuin, linkding — with zero valid ReferenceGrants in `kube-system` (sole precedent `apps/linkding/base/networking/reference-grant.yaml` lives in the wrong namespace AND cites `from: kind Gateway`, doubly suspect). Everything works only because Cilium doesn't enforce ReferenceGrant; a migration to a conformant Gateway implementation (Envoy Gateway, Istio) breaks all of them at once. Work: audit each x-ns route, author proper grants (one per Gateway-namespace pair), verify with a conformance eye, keep Cilium behavior as baseline.
