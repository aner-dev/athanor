# ODD: Cilium policy refining — CCNP rationalize + CNP debt + zero-trust smoke

**Route:** gentle-orchestrator in a dedicated worktree (branch `refine/cilium-policies`, base = current `main` HEAD at launch). Parallel-safe: owns ONLY `infrastructure/controllers/core/networking/cilium/production/network-policies/`, `apps/{atuin,linkding,ntfy}/base/networking/cnp.yaml`, `apps/{linkding,forgejo}/base/storage/database-postgres.yaml` (label-only), `infrastructure/controllers/extended/storage/rustfs/base/helm-release.yaml` (podLabels-only), `docs/guides/namespace-label-contract.md` + `docs/guides/labels-taxonomy.md` (close-out only), one new `tests/network/zero-trust-smoke.sh`. Zero overlap with `fix/openbao-transit` parked track.
**Authorized by:** user 2026-10-06 (namespaceSelector invalid + DNS duplication + CCNP audit request in main session).
**Launch gate:** L1→L4 green on touched kustomizations before any live apply; L6 never blind. `main` HEAD recorded at launch; task file committed single-file before worktree branches (ODD committed-base rule).
**TDD:** smoke-first for zero-trust touch. Verification = kubeconform + server dry-run + post-reconcile smoke matrix below, not unit tests.
**Delivery strategy:** 5 work-unit commits (A CNP debt, B.1 observability, B.2 infra + B.5 host + B.6 gateway, B.3 CNPG + B.4 rustfs, C smoke + docs). Conventional commits only, no attribution.
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (CCNP specs, CNP debt table, ADR verdicts), coordinator synthesizes. If no subagents available, execute inline in order and record the fallback.
**Scope constraint:** rationalize → dedup → prove, NOTHING else. Explicitly OUT: mTLS/SPIRE (deferred per ADR-061:39), WireGuard transit (separate task), Cilium version bump, Gateway redesign, touching probe.yaml/scrape namespaceSelector (Prometheus API, valid).
**Reference:** ADR-061 (WHEN short vs long, supersedes 025), ADR-040 (FORMAT prefix), skill `design-cilium-policy` Phase 0 (live `kubectl get ccnp -o yaml` mandatory, cached fallback must warn stale), docs `testing-and-validation.md` L1→L6, Cilium deny docs (deny since 1.9, `ingressDeny`/`egressDeny` + `enableDefaultDeny` in vendored schema `ciliumclusterwidenetworkpolicy_v2.json:1608,2519`).

## Step 0 — verify inputs (do NOT skip, all read-only)

1. `git log --oneline -3` on main; record HEAD. `rg -n "namespaceSelector" --glob "cnp.yaml" apps/ infrastructure/` must show exactly: `linkding:16` (1), `ntfy:16,28,39,51` (4), `atuin:16,28,39,51,64` (5). Any other hit = STOP, plan stale.
2. Live baseline: `kubectl get ccnp -o yaml` summarized (names must include `ccnp-global-zero-trust-baseline`, `ccnp-global-dns-egress`, `ccnp-coredns-server`). If cluster unreachable, use skill cached fallback WITH stale warning — never silently.
3. `kubectl -n kube-system get ds cilium` Running; `hubble observe --verdict DROPPED --since 5m` baseline sample saved.

If Step 0 mismatches, STOP and report instead of executing a stale plan.

## A — CNP debt: invalid selector + DNS duplication (mechanical, low risk)

1. Replace nested `namespaceSelector:` blocks per ADR-061 table:
   - Singleton platform peer (gateway envoy in kube-system) → SHORT `k8s:io.kubernetes.pod.namespace: kube-system` ANDed with workload `matchLabels` (live proof: `forgejo-server-app-cnp`).
   - Open zone set (observability scrapes) → LONG `io.cilium.k8s.namespace.labels.athanor.io/network-zone: observability`.
   - Files: `apps/linkding/base/networking/cnp.yaml:16`, `apps/observability/ntfy/base/networking/cnp.yaml:16,28,39,51`, `apps/atuin/base/networking/cnp.yaml:16,28,39,51,64`.
2. Delete DNS duplication: `atuin:48-50` + `ntfy:48-50` `toEndpoints: k8s-app kube-dns` blocks. Keep `linkding` pattern (no DNS block, comment "inherited via CCNP") as golden. Reason: `ccnp-global-dns-egress` (`ccnp-coredns.yaml:4-22`, `endpointSelector: {}` → `toServices kube-dns/kube-system:53`) already covers ALL endpoints.
3. Validate: `kubeconform` + `kubectl apply --dry-run=server` per CNP; `rg '(?<!k8s:)io\.kubernetes\.pod\.namespace' --glob '*.yaml' apps/ infrastructure/` must return zero outside ADR dir (ADR-061:37).
4. Commit: `refactor(cilium): replace invalid namespaceSelector per ADR-061 and drop DNS duplication`.

## B — CCNP rationalize (architectural, ordered by blast radius)

Decision record (confirmed 2026-10-06 against Cilium stable deny docs + vendored schema):
- `ccnp-coredns.yaml`: AGREE — `toServices kube-dns:53` global egress + `fromEndpoints: {}` server ingress is the canonical zero-trust companion. Bare :53 without `rules:dns` is sufficient for L3/L4 (proxy intercept only needed for `toFQDNs`); add `rules:dns matchPattern "*"` later IFF FQDN policies land. No change.
- `ccnp-global-zero-trust-baseline.yaml:12-18`: syntax VALID (`reserved:none` matches nothing = explicit deny; any selecting policy enters default-deny), intent CORRECT, but LEGACY and opaque. Modern = `ingressDeny`/`egressDeny` (since 1.9, precedence over allow) or `enableDefaultDeny: {ingress:true, egress:true}` (schema :1608). DO NOT migrate until smoke (C) is green — blast radius is the whole cluster. Migration is a separate commit with rollback noted.
- Coverage map (all 8 files): coredns + zero-trust above (no change / deferred); the other 6 have dedicated verdicts B.1–B.6 below. No drive-by edits outside the named subsection.
2. Commit: `refactor(cilium): rationalize CCNP baselines per ADR-061/040` (or fold into the B.1–B.6 commits; zero-trust migration stays its own commit regardless).

## B.1 — Observability contract sync (architectural verdict + mechanical fixes)

Intent: AGREE. CCNP+label contract for observability is the RIGHT pattern — same zero-drift property as S3 (`ccnp-rustfs-s3-access`): onboarding = adding a label, zero policy edits (ADR-042 exclusive-identity, ADR-051:47, ADR-063 plane split). RED plane (`metrics-scrape` on namespaces, network reachability) vs discovery plane (`scrape-target` on objects, VMAgent selection) stays split per taxonomy §4 — never merge them.

Implementation: NOT optimal. Proven sync gaps (verify live in Step 0 before fixing):
1. Non-canonical long form kills the namespace branch: `ccnp-metrics-target-ingress:71` + `blackbox cnp.yaml:31` use `io.kubernetes.pod.namespace.labels.athanor.io/metrics-scrape` — matches NEITHER canonical form (contract §7, taxonomy §8 follow-up). Canonical is `io.cilium.k8s.namespace.labels.*`. Effect: namespace-gated targets silently UNREACHABLE; only pod-labeled (`scrape-target: pod`) targets work. Normalize to cilium-prefixed.
2. Bare short-form debt: `ccnp-vmagent-egress:12,30,49` + `cnp-vmagent-scraper:26,58,124,133,142,158` use bare `io.kubernetes.pod.namespace` — must be `k8s:`-pinned per ADR-061:37 (works today via `any:` fallback, normalization debt).
3. `toEndpoints` selecting `scrape-target: service` (`ccnp-vmagent-egress:22-24`) never matches — Services are not endpoints. Either retarget to `toServices` or require the backing pods to carry the label. Prove with `hubble observe` which branch actually allows traffic today.
4. CNP/CCNP duplication: `cnp-vmagent-scraper` (CNP, namespaced) overlaps `ccnp-vmagent-egress` (CCNP) on host/blackbox/vmsingle/node-exporter — additive so harmless, but drift-prone. Decide single owner: CCNP for cross-ns lanes, CNP for intra-ns `vmsingle:8428` only; delete the loser lines. Also strip the `kube-dns:53` block (`cnp.yaml:100-116`) — already covered by global DNS CCNP.
5. Dead zone selector: no namespace declares `network-zone: observability` (contract §7, taxonomy §5) yet Grafana rule gates on it — matches nothing (safe, dead). Either label `victoriametrics`/`blackbox-exporter` namespaces or drop the expectation.
6. Docs close-out (REQUIRED, not optional): `namespace-label-contract.md §7` anomalies + `labels-taxonomy.md §8` follow-ups already NAME these exact bugs (non-canonical variant, dead zone). The worktree must close them: mark fixed or re-verify, never leave the anomaly list stale behind a fixed implementation. Verifier `scripts/check-namespaces.sh` spec (§6) must then REJECT the old variant.
3. Commit: `refactor(cilium): normalize observability selectors to canonical long/short forms`.

## B.2 — Infra-controllers baseline (architectural verdict)

Intent: AGREE — NECESSARY zero-trust companion. Without host/health ingress the kubelet probes die; without host/kube-apiserver egress the controllers can't reconcile. The NOTE (cilium/kube-system handled elsewhere) and trust-manager-in-cert-manager (helm-release deploys there, covered by `cert-manager` entry) check out; all 11 listed names match live `namespace.yaml` names.

Implementation: FUNCTIONAL but COARSE. Gaps to fix in-worktree (verify live first):
1. Bare short-form debt: `ccnp-infra-controllers.yaml:13` uses bare `io.kubernetes.pod.namespace In [...]` — must be `k8s:`-pinned (ADR-061:37, works via `any:` fallback today).
2. Enumeration drift: 11 namespaces hardcoded — every new infra controller = policy edit (violates zero-drift; cf. rustfs long-form golden). Long-term: categorize via long-form zone/capability; short-term: keep enumeration but document WHY (per-port heterogeneity below makes a single long-form rule WIDER, not narrower).
3. Coarse ingress is ACCEPTED RISK (decided 2026-10-06): one rule opens ALL 16 ports to ALL 11 namespaces. Splitting per-controller is deferred — single-node infra trust boundary is already privileged; over-segmentation risks breaking probes for no enemy. Hygiene only: drop dead ports, fix comments.
4. Port attribution UNVERIFIED: comments map ports to workloads but some look orphaned (`8080 spire-server` lives in commented-out `cilium-spire`; `8080/8181 coredns` lives in kube-system which this policy does NOT select). Prove each port live (`cilium-dbg`, `hubble`, `kubectl get pods` + serving ports) and drop or re-home the dead ones. Egress `:443` comment says "external/HTTPS APIs" but targets `host/kube-apiserver` — external is `world`, not `host`; fix comment or rule.
5. Docs: port→workload map lives ONLY in inline comments. Promote to `namespace-label-contract` or CCNP description so the next port addition has a home.
6. Redesign GATE (explicitly NOT this task): CCNP-probes-only + per-workload CNPs for ports. Re-enter IFF multi-node, multi-tenancy, or compliance requirement lands.
3. Commit: `refactor(cilium): narrow infra-controllers baseline and verify port attribution`.

## B.3 — CNPG contract (needs BIG update, not hygiene)

Intent: AGREE — global PostgreSQL contract is the RIGHT idea (same zero-drift as S3: label `db-engine` + onboard, zero policy edits). But current `ccnp-cnpg-instance-baseline` is an INCOMPLETE prototype, and the description LIES ("replication (5432)" — spec has NO 5432 rule).

Proven gaps (official CNPG docs: operator→:8000 status, pods↔pods :5432+:8000, operand :5432, instance-metrics :9187, operator :9443 webhook/:8080 metrics):
1. Selector dead for linkding: CCNP selects `athanor.io/db-engine: postgresql`, but `linkding-db Cluster inheritedMetadata` does NOT set it (uses rogue `networking.athanor.local/db-provider: true` instead) — only `forgejo-db` sets it. With zero-trust, linkding operator status checks FAIL (same `Instance Status Extraction Error` as upstream discussion #7051). Normalize: `db-engine` on EVERY Cluster; retire the rogue key.
2. Missing 5432 lanes: no replication/pod-to-pod ingress, no app ingress. Per CNPG Cilium guide the cluster needs operator→:8000 AND pod↔pod :8000+:5432; app→:5432 belongs per-app (forgejo `cnp.yaml:69` already references `db-engine` — keep that lane, don't global-open 5432).
3. Over-broad operator source: `fromEndpoints app: cloudnative-pg` with NO namespace pin — any ns with that label hits unauthenticated :8000 status. Pin `k8s:io.kubernetes.pod.namespace: cnpg-system` (SHORT, ADR-061).
4. Missing observability: instance-metrics `:9187` absent (both Clusters set `enablePodMonitor`/`scrape-target: pod`); operator `:9443/:8080` has no ingress anywhere (operator CNP is egress-only). Wire or document as accepted gap.
5. Docs: promote `db-engine` + companion `requires-db` (if introduced) to `namespace-label-contract`/`labels-taxonomy` as enforced-policy; kill the rogue `db-provider` key.
3. Commit: `refactor(cilium): complete CNPG global contract (selector, 5432 lanes,_metrics)`.

## B.4 — RustFS S3 contract (golden pattern, BROKEN implementation — fix forward, no redesign)

Intent: AGREE — this IS the golden dual identity×category contract (namespace `s3-client` + pod `requires-s3` on clients; `app: rustfs` + `role: storage` on server; both directions). Keep the pattern; fix the labels.

Proven dead on BOTH sides (verify live in Step 0 with `cilium-dbg endpoints list` + `hubble`):
1. Server side matches NOTHING: CCNP requires `athanor.io/role: storage` on rustfs pods, but `rustfs helm-release.yaml:28-29` sets only `podLabels: {gateway: internal}`; kustomization injects `role: app` on metadata (not pods); the sole `role: storage` setter is a VMProbe target selector (`probe.yaml:8`), not a pod label. Fix: add `athanor.io/role: storage` to `podLabels` (or drop the role conjunct if single-workload identity suffices).
2. Client side matches ONE pod cluster-wide: egress requires ns `s3-client` AND pod `requires-s3`, but the only `requires-s3` setter is `forgejo-db Cluster:39` — 14 other `s3-client` namespaces (linkding backups to `s3://athanor-backups/linkding`, velero, openbao, cnpg...) have ZERO `requires-s3` pods, so their S3 writes are DENIED under zero-trust. Fix: audit every S3 writer and add the pod label, OR relax to namespace-only egress if pod-level distinction buys nothing (document the tradeoff — namespace-only widens to any pod in client ns, acceptable inside ns trust boundary?).
3. Console gap is FINE: CCNP covers `:9000` S3; `:9001` console via gateway is covered by namespaced `rustfs-policy` CNP (`fromEntities: ingress`) — additive allow, no change. But note the CNP has NO client ingress lane, so S3 data path depends SOLELY on the (currently dead) CCNP ingress — double proof the fix is load-bearing.
4. Docs: onboarding checklist (`namespace-label-contract §5`) tells authors to declare `s3-client` but never mentions the pod-level `requires-s3` — the fail-closed tax is undocumented. Add it + close `labels-taxonomy` follow-ups.
3. Commit: `fix(cilium): repair RustFS S3 selectors (server role + client requires-s3 audit)`.

## B.5 — Host firewall (STAGED, not enforced — keep it that way for now)

Intent: AGREE long-term. Host policies (`nodeSelector` CCNP, host-namespace only incl. host-networking pods) bring the SAME eBPF policy model to nodes: SSH/API hardening with Hubble visibility. Correct promised land; user's mental model is right.

Implementation: INERT today, and that's the SAFE state. `helm-release.yaml` sets `devices: eth0` + `enablePolicy: default` but NEVER `hostFirewall.enabled=true` (docs requirement) — so this CCNP currently enforces NOTHING (false sense of security, not a lockout risk). If enabled blindly on single-node: locking out `:22/:6443` = TOTAL loss with no second node to recover from; docs mandate audit-mode first (`policyAuditMode`), `cilium-dbg status` device check, and emergency recovery plan. Egress omission is CORRECT (host apps need `world` unconstrained).
Work: (1) mark file STAGED-behind-helm-gate with audit-mode runbook + recovery note, never flip live without console access; (2) when enabling: `hostFirewall.enabled=true` + verify `Host firewall` devices via `cilium-dbg status` + audit-mode `monitor --related-to $HOST_EP_ID` before enforce; (3) keep egress deferred. No enforcement change in this task.
3. Commit: `docs(cilium): mark host firewall staged with helm gate and audit runbook`.

## B.6 — Gateway envoy (intent CORRECT, scope TOO WIDE — narrow ports, rename, normalize consumers)

Intent: AGREE. `reserved:ingress Exists` is the RIGHT selector (survives renames, better than `app: cilium-envoy` label); gateway MUST accept `world` and reach `cluster` — that's its job. Listeners are `:80/:443` on both Gateways (internal `All`, external `gateway: external` selector).

Fixes (verify live `cilium-dbg endpoints` carries `reserved:ingress` before touching):
1. Rename: file `ccnp-entity-ingress-gateway-envoy.yaml` vs `metadata.name: envoy-egress-httproutes` MISMATCH — rename one, add `description` (ingress world→gateway, egress gateway→backends).
2. Narrow ingress: `fromEntities: world` with NO `toPorts` opens ALL ports to the gateway. Pin `toPorts: 80,443/TCP` (the actual listeners).
3. Egress `toEntities: cluster` open-ports is ACCEPTED RISK (backends heterogeneous/churn; the choke point is backend ingress, not gateway egress) — document it, don't enumerate.
4. Normalize CONSUMERS to the longhorn pattern: backends should allow `fromEntities: ingress` (survives gateway moves, cf. `cnp-longhorn-ingress-gateway-envoy`, `rustfs-policy`) instead of `fromEndpoints app: cilium-envoy` + broken `namespaceSelector` (atuin/linkding/ntfy in task A). Fold into A.
3. Commit: `refactor(cilium): narrow gateway CCNP ports and normalize backend ingress`.

## C — Prove it: zero-trust smoke (post-reconcile, not L1-L4)

Rationale: L1→L4 proves manifests correct BEFORE Flux; smoke proves cluster behaves AFTER. Full `cilium connectivity-check.yaml` is DOCUMENTED to break with CCNP enabled — use a lightweight matrix instead (production practice: ephemeral `nicolaka/netshoot` + `hubble` verdicts).

1. New `tests/network/zero-trust-smoke.sh`: ephemeral `kubectl run --rm netshoot` in three namespaces (default deny-victim, labeled `s3-client`, victoriametrics); asserts: `nslookup kube-dns` ALLOWED everywhere (proves global DNS), cross-ns `curl` DENIED by default (proves zero-trust), `curl rustfs:9000` allowed ONLY from labeled client (proves long-form), `hubble observe --verdict DROPPED` sample attached on failure.
2. Runbook: pre-reconcile L2/L3 gate, Flux reconcile observe (don't push), post-reconcile smoke ×2 cycles.
3. Commit: `test(cilium): add zero-trust smoke matrix with netshoot`.

## Acceptance criteria

- `rg namespaceSelector --glob cnp.yaml` zero hits; DNS duplication zero; L2/L3 gates green; server dry-run clean.
- Smoke matrix green twice; hubble DROPPED sample shows ONLY expected denies (no DNS :53 drops); S3 `curl rustfs:9000` + DB `:8000` status checks proven live for a labeled client.
- Zero-trust migration (if taken) is its own commit with rollback (`kubectl rollout` + previous CCNP yaml hash) logged; otherwise recorded as deferred-with-smoke-gate.
- Host firewall stays STAGED (no live enforce); gateway ingress pinned 80/443; contract docs anomalies closed, not left stale.
- Diff owns ONLY the paths in Route; probes/scrapes untouched.

## Note 2026-10-15 — bare short-form debt CLOSED
Bare `io.kubernetes.pod.namespace` short-form debt (acceptance gate :27) CLOSED by `odd/tasks/cnp-prefix-normalization.md` — 27 lines / 11 files normalized to `k8s:` form, enforced by `scripts/check-namespaces.sh` check 5. Work-unit commit: `refactor(cilium): normalize short peer selectors to k8s: form` on `fix/cnp-prefix-normalization` (single commit, unpushed; exact hash in execution report).
