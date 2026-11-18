# Athanor Cluster: Label & Metadata Taxonomy (v4.4)

v4 closes the world: every label key observed in `apps/` + `infrastructure/` + `clusters/` has exactly one status row below (§3). No key without a row, no row without a verdict. If the verifier (`scripts/check-label-taxonomy.sh`) passes, this document is complete; if you add a key, you add a row.

```bash
bash scripts/check-label-taxonomy.sh   # closed world + consumers + retired + namespace zones
bash scripts/check-adr.sh              # still PASS 6/6
```

Companions: [namespace-label-contract.md](namespace-label-contract.md) (which labels may sit on a Namespace), ADR-061 (WHEN to use short vs long peer selectors), ADR-063 (scrape kind lanes + probe lane — not re-litigated here), [scrape-contract.md](../conventions/scrape-contract.md) (the INNER layer of a scrape: workload → Service → selector → port name, the chart-port-name-wins rule, and the OK/FAIL/UNKNOWN/N/A verdict vocabulary).

## 1. What changed since v3.3

| Change | Why |
|--------|-----|
| Status column added; 42 rows cover all 37 observed keys + 3 zero-hit retired verdicts + 2 value-scoped splits | Closed world: anything unlisted is a bug by definition |
| `metrics.athanor.local/agent`, `athanor.io/scrape`, `scrape-target: probe`, `athanor.io/domain` → retired | Phase A migrated the live rogues; zero setters remain (one allowlisted consumer, §3) |
| `athanor.io/criticality` → metadata-only (demoted, was §2 governance with alert-routing claims) | Write-only confirmed repo-wide: setters everywhere, zero selector readers |
| `athanor.io/metrics-scrape` → enforced-policy on the network plane | ~20 namespace setters + 2 Cilium consumers; distinct from VMAgent discovery (plane split, §4) |
| `athanor.io/db-engine` → enforced-policy (promoted — no scout verdict existed) | Peer-selected on the Cilium plane (`cloudnative-pg` CNP `toEndpoints`); stable, this track's territory |
| Zone enum corrected to `apps/infra/storage/observability` | Contract wins over v3.3's `edge/infra/observability/workloads` (§5) |
| `layer/tier/delivery-method/docs-reference` stay metadata-only (NOT retired) | Live sets exist with zero selectors; retirement is a follow-up migration, not today's verdict (§6) |
| `role`, `app.kubernetes.io/component/part-of/instance` stay metadata-only WITH recorded violations | Live selectors still read them; violations are named with owner tracks, not blessed (§6) |
| `scrape-port`, `telemetry-path` → reserved-pending | Zero references repo-wide; pending-consumer note, never wire ad-hoc |

## 2. Status vocabulary

| Status | Meaning | Verifier rule |
|--------|---------|---------------|
| `enforced-policy` | A selector consumes it; safe to rely on | FAILS if zero consumers found |
| `metadata-only` | Convention is metadata; MUST NOT be added as new selector input | No constraint (violations recorded as anomalies, never blessed) |
| `reserved-pending` | Decided-future system, zero readers today; MUST NOT be wired ad-hoc | No constraint (live setters allowed, readers forbidden) |
| `retired` | Must not appear | FAILS on any hit outside the explicit allowlist |

Scope rule: a "selector" here is Cilium/Gateway/VM discovery input (peer, target, or agent selectors). Kubernetes-native workload self-binding (`Deployment`/`Service` `spec.selector`, immutable and co-located with the setter) is out of scope — it binds identity by design and is never inventoried as consumption.

## 3. Closed-world key table

<!-- taxonomy-table:start -->

| Key | Status | Consumer / evidence | Notes |
|-----|--------|---------------------|-------|
| `athanor.io/scrape-target` | `enforced-policy` | VMAgent `serviceScrapeSelector` / `podScrapeSelector` / `nodeScrapeSelector` (`vmagent-metrics-collector.yaml:26,31,41`); blackbox CNP `matchExpressions` (`cnp.yaml:28-30`) | Values `service/pod/node` (ADR-063 kind lanes). Agent `probeSelector` still matches this key pre-flip — the flip is the sibling track's edit, not this doc's. |
| `athanor.io/probe` | `enforced-policy` | VMProbe target selectors (`blackbox-discovery-probe.yaml:22`, `global-probe.yaml:25`, `apps/forgejo/base/observability/probe.yaml:28`, `victoriametrics-self-probe.yaml:28`; atuin's `athanor.io/probe: blackbox` is served by the discovery probe — `apps/atuin/base/helm-release.yaml:92`, no app-local VMProbe) | Post-flip the agent `probeSelector` joins these consumers (sibling track, ADR-063 §2). Value `blackbox`. |
| `athanor.io/rule` | `enforced-policy` | VMAlert `ruleSelector` (`alerts-engine-vmalert.yaml:12`) | Value `"true"`. |
| `athanor.io/config` | `enforced-policy` | VMAlertmanager `configSelector` (`alerts-manager.yaml:17-19`) | Value `"true"`; only labelled configs merge (`selectAllByDefault: false`, ADR-091). |
| `athanor.io/s3-client` | `enforced-policy` | `ccnp-rustfs-s3-access` long form, both directions (`:12`, `:41`) | ANDed with `requires-s3`; onboarding = label, zero policy edits. |
| `athanor.io/requires-s3` | `enforced-policy` | `ccnp-rustfs-s3-access` ANDed (`:13`, `:42`) | Pod-level half of the AND. Egress side self-binds under `endpointSelector`, ingress side peer-selects under `fromEndpoints` — ≥1 peer consumer holds either way. |
| `athanor.io/gateway: external` | `enforced-policy` | `gateway-external` `allowedRoutes.namespaceSelector` (`gateway-external.yaml:27,38`) | Only value the Gateway selects. |
| `athanor.io/l2-announced` | `enforced-policy` | `l2-announcement-policy` `serviceSelector` (`:9`); `ip-pool-lan` `serviceSelector` (`:12`) | Setters live on the Services (`ntfy` / `forgejo` helm-releases). |
| `athanor.io/network-zone` | `enforced-policy` | CNP/CCNP long form (e.g. `ccnp-rustfs-s3-access`, victoriametrics Grafana rule per ADR-061) | MANDATORY on every `namespace.yaml`. Missing label fails closed and silent. |
| `athanor.io/metrics-scrape` | `enforced-policy` | Blackbox CNP (`cnp.yaml:31`); `ccnp-infra-observability-baseline` (`:71`) | Network-plane only — see §4. Normalized 2026-10-06 to the canonical `io.cilium.k8s.namespace.labels.*` long form (was non-canonical `io.kubernetes.pod.namespace.labels.*`, contract §7 CLOSED). |
| `athanor.io/db-engine` | `enforced-policy` | `cloudnative-pg` CNP `toEndpoints` peer selector (`cnp.yaml:14`); `endpointSelector` self-binding (`apps/forgejo/base/networking/cnp.yaml:69`, `ccnp-cloudnative-pg-operator-infrastructure.yaml:12`) | PROMOTED per evidence (no scout verdict existed): stable Cilium-plane category selection in ADR-061 AND-shape. Value `postgresql`. |
| `app.kubernetes.io/name` | `enforced-policy` | CNP peer selectors throughout (`openbao/cnp.yaml:14+`, `linkding/cnp.yaml:10+`, cilium `cnp.yaml:35+`) | Primary workload identifier; AND freely with category labels. |
| `athanor.io/owner` | `metadata-only` | Zero selector readers | Accountability attribute only. |
| `athanor.io/environment` | `metadata-only` | Zero selector readers | Envelope convention only. |
| `athanor.io/component` | `metadata-only` | Zero selector readers | NOTE the divergence: `app.kubernetes.io/component` (below) IS selected; this `athanor.io/` twin is not. Do not merge them ad-hoc. |
| `app.kubernetes.io/component` | `metadata-only` | VIOLATIONS (do not extend): CNP peers (`infrastructure/controllers/core/security/cert-manager/base/networking/cnp.yaml:17`, `infrastructure/controllers/core/security/external-secrets/base/networking/cnp.yaml:17`, `openbao/cnp.yaml:42,124`, `cnp-cilium-spire.yaml:27,76`); VM target selectors (`infrastructure/controllers/core/security/openbao/base/observability/scrape-pod.yaml:15`, `infrastructure/controllers/core/security/openbao/base/observability/probe.yaml:30`) | Convention is metadata. Cilium-peer uses are policy-track follow-up; VM-target uses are sibling-track follow-up. |
| `app.kubernetes.io/part-of` | `metadata-only` | VIOLATION (do not extend): VM target selector (`infrastructure/controllers/core/system/flux-operator/base/observability/scrape-service.yaml:12`) | Single-consumer; sibling-track owns the migration. Never add new selectors on it. |
| `app.kubernetes.io/instance` | `metadata-only` | VIOLATION (do not extend): VM target selector (`infrastructure/controllers/core/security/external-secrets/base/observability/scrape-service-core.yaml:12`) | Single-consumer; sibling-track owns the migration. |
| `app.kubernetes.io/managed-by` | `metadata-only` | Zero selector readers | GitOps inventory (`flux`). |
| `app.kubernetes.io/version` | `metadata-only` | Zero selector readers | Vendored CRD revisions only (`infrastructure/crds/*`). |
| `athanor.io/role` | `metadata-only` | VIOLATIONS (do not extend): Cilium peers (`ccnp-rustfs-s3-access.yaml:18`, cilium `cnp.yaml:113,169`); VM target selectors (`infrastructure/controllers/core/security/openbao/base/observability/scrape-pod.yaml:16`, `infrastructure/controllers/core/security/openbao/base/observability/probe.yaml:31`, `infrastructure/controllers/core/system/flux-operator/base/observability/scrape-service.yaml:13`) | Self-only identity by verdict, not by reality — yet. Removing the peer uses is policy follow-up; VM-target uses are sibling-track. No NEW selectors on `role`. |
| `athanor.io/criticality` | `metadata-only` | Write-only confirmed: setters in ~25 files, zero selector readers (`matchLabels\|matchExpressions\|allowedRoutes\|group_by` join) | DEMOTED per gap verdict: alert regrouping on this key is explicitly OUT (follow-up IF anyone promotes it; default it stays metadata). |
| `athanor.io/cert-scope` | `metadata-only` | 1 setter (`certificate-public.yaml:15`), zero readers | Unconsumed — verdict with evidence, not guessing. Reservation or wiring is a PKI-track decision. |
| `athanor.io/layer` | `metadata-only` | Live on Flux envelopes (`clusters/athanor/*.yaml`), zero readers | Scout suggested retired; live sets force honest metadata. Retirement = follow-up migration. |
| `athanor.io/tier` | `metadata-only` | Live on Flux envelopes + `ccnp-global-zero-trust-baseline` metadata, zero readers | Same as `layer`: not retired today, follow-up migration. |
| `athanor.io/delivery-method` | `metadata-only` | Setters in 9 kustomizations, zero readers | Same: live, unconsumed, follow-up. |
| `athanor.io/docs-reference` | `metadata-only` | Human pointer string on ~20 namespaces, zero readers | Never selector input by construction. |
| `athanor.io/description` | `metadata-only` | 1 setter (`01-crds.yaml:31`), zero readers | Free-text annotation. |
| `athanor.io/workload-type` | `metadata-only` | 1 setter (`apps/forgejo/base/storage/database-postgres.yaml:14`), zero readers | Unconsumed convention. |
| `athanor.io/storage-tier` | `metadata-only` | Zero live sets; referenced only in CNPG `INHERITED_LOGICAL_LABELS` config string (`infrastructure/controllers/extended/storage/cloudnative-pg/base/helm-release.yaml:84`) | Declared intent, never selector input. |
| `grafana_dashboard` | `metadata-only` | Grafana sidecar convention (`sidecarLabel` in `infrastructure/controllers/extended/storage/cloudnative-pg/base/helm-release.yaml:170`); no in-repo selector | Scopeless legacy key; do not mint new ones. |
| `athanor.io/backup-policy` | `reserved-pending` | 1 live setter (`apps/linkding/base/storage/database-postgres.yaml:21`), zero readers | Pending the standalone backup decision. Setting it elsewhere now would be cargo cult. |
| `athanor.io/velero-backup` | `reserved-pending` | Setters (`apps/forgejo/base/storage/database-postgres.yaml:16`), zero readers | Same: decided-future, do not wire ad-hoc. |
| `athanor.io/rustfs-backup` | `reserved-pending` | Setters (`apps/forgejo/base/storage/database-postgres.yaml:17`), zero readers | Same. |
| `athanor.io/backup-tier` | `reserved-pending` | Comment-only (`infrastructure/controllers/extended/storage/rustfs/base/helm-release.yaml:48`), zero live sets | Same. |
| `athanor.io/log-format` | `reserved-pending` | 1 label setter (`infrastructure/controllers/core/security/openbao/base/helm-release.yaml:47`), zero readers; pending Loki | `apps/observability/ntfy/base/server.yaml:59` `log-format:` is app config, not a label — out of scope. |
| `athanor.io/gateway: internal` | `reserved-pending` | Set (`gateway-internal.yaml`, several namespaces), selected by nothing (`cilium-internal` uses `All`) | The Gateway ignores this value today. |
| `athanor.io/scrape-port` | `reserved-pending` | Zero references repo-wide | Pending-consumer note: no reader, no setter — do not invent one without the consumer landing first. |
| `athanor.io/telemetry-path` | `reserved-pending` | Zero references repo-wide | Same pending-consumer note. |
| `athanor.io/scrape` | `retired` | Zero hits (kind-lane migration complete; selector now uses `app.kubernetes.io/part-of`) | Migrated to the kind lane in Phase A. Any new hit fails the verifier. |
| `athanor.io/scrape-target: probe` | `retired` | Zero hits (value retired per ADR-063 §1) | `probe` is its own lane (`athanor.io/probe`), never a `scrape-target` value. |
| `athanor.io/domain` | `retired` | Zero hits | Never introduced; kept listed so reintroduction fails loud. |
| `metrics.athanor.local/agent` | `retired` | Zero hits (ADR-016 §36 mandate dead per ADR-063 §3) | Phase A dropped the last setter. |
| `networking.athanor.local/db-provider` | `retired` | Zero hits (sole setter `apps/linkding/base/storage/database-postgres.yaml:22` migrated 2026-10-06 to `athanor.io/db-engine`) | Rogue key: never consumed by any selector; replaced by the enforced `db-engine` contract. Any new hit fails the verifier. |

<!-- taxonomy-table:end -->

## 4. Plane split: `metrics-scrape` (RED) vs `scrape-target` (discovery)

Two planes, two keys — never confused (ADR-063 §4):

- `athanor.io/scrape-target` on scrape objects drives **VMAgent discovery** (which objects get scraped). Consumers are VM selectors.

A namespace carrying `metrics-scrape: "true"` is reachable; an object carrying `scrape-target: service` is collected. Either without the other is a coherent, diagnosable state — not a contradiction.

## 5. Zone-enum reconciliation

The contract enum wins: `athanor.io/network-zone ∈ {apps, infra, storage, observability}`. v3.3's `edge/infra/observability/workloads` described an older intent; live `namespace.yaml` files declare `apps` (5), `infra` (15), `observability` (4), `storage` (1).

Known anomaly (CLOSED 2026-10-06, REOPENED and CLOSED AGAIN 2026-10-21): the
verdict "keep the Grafana label; infra-zone exporters
(`victoriametrics`/`blackbox-exporter`/`node-exporter`) are scraped via
`metrics-scrape` + `scrape-target`, not via zone - no relabeling" was
correct about the SCRAPING lane and wrong about the ZONE. The three
observability namespaces carried `network-zone: infra` while their pods
carried `observability`, so every Cilium rule that selects the
observability plane by NAMESPACE zone (`io.cilium.k8s.namespace.labels.
athanor.io/network-zone: "observability"`) matched nothing - the Grafana
ingress from vmagent, the linkding scrape lane, the headscale scrape lane.
[ADR-094](../adr/094-observability-namespace-topology.md) corrects the
zone: the three namespaces now declare `observability`, which is what those
rules were written for. The scraping lane is unchanged - `metrics-scrape` +
`scrape-target` still decide what is collected.

## 6. Where v4 overrules or nuances the scout verdicts

Evidence first, table second. Deviations, each with the proof:

1. **`db-engine` promoted to enforced-policy.** The scout table had no verdict (key unlisted). It is peer-selected on the Cilium plane today — promotion, never silent use.
2. **`layer` / `tier` / `delivery-method` / `docs-reference` NOT retired.** The scout table said retired, but all four have live setters and no consumers. Retired + live hits would fail the verifier by design, so v4 records them metadata-only; retirement needs a migration follow-up.
3. **`role` / `app.kubernetes.io/component` / `part-of` / `instance` metadata-only WITH violations.** The scout's "never selector input" does not describe today (violations listed per row). Status stays metadata-only to steer authors correctly AND to keep the sibling track free to migrate VM target selectors without tripping this verifier — but the violations are named, not hidden.
4. **`cert-scope` metadata-only with verdict.** Single setter, zero readers — documented as unconsumed rather than reserved, so a future PKI decision starts from evidence.

## 7. Out of scope (named, not governed)

- `networking.athanor.io/type` (1 hit, `certificate-internal.yaml:26`) — a distinct domain, outside this taxonomy's authority. The verifier's key pattern requires the key to start at a domain boundary, so dotted-prefix lookalikes never enter the closed world.
- Machinery / admission / automatic labels (`kustomize.toolkit.fluxcd.io/*`, `pod-security.kubernetes.io/*`, `reloader.stakater.com/auto`, `kubernetes.io/metadata.name`, `app.kubernetes.io/*` outside §3) — inventoried in the namespace contract §3, not here.
- Scopeless app config that merely shares a name (`ntfy` `log-format:`, Velero `values-velero.yaml` comment) — not labels.

## 8. Follow-ups (NOT this task)

- **Backup standardization** (standalone decision) — unblocks the four `reserved-pending` backup keys. Until then: set nothing new, wire nothing.
- **`criticality` stays metadata** unless someone promotes it with a consumer (alert regrouping explicitly out).
- **ADR-064 Headscale decisions** — this task only guarantees `headscale-system` carries the mandatory zone label (Phase B).
- **Violation cleanup**: Cilium-peer uses of `role` / `app.component` (policy track); VM-target uses of `role` / `component` / `part-of` / `instance` (sibling scrape-label track).
- **CLOSED 2026-10-06**: `networking.athanor.local/db-provider` rogue key (retired row §3;
  sole setter migrated to enforced `db-engine`); S3 fail-closed tax (`requires-s3`
  pod-level AND) now documented in the namespace-contract onboarding checklist §5.3
  with the pending-writers gap recorded in contract §7 (DENIED-under-zero-trust,
  namespace-only relaxation explicitly deferred for user decision).
- **CLOSED 2026-10-06**: `network-zone: observability` dead selector (verdict: keep Grafana label, scrape via planes — §5/contract §7); `metrics-scrape` non-canonical long-form variant (normalized to `io.cilium.k8s.*`, rejected by `check-namespaces.sh`).
- **REOPENED and CLOSED 2026-10-21**: the `observability` zone selector was
  not dead, it was mis-pointed — the observability namespaces sat in the
  `infra` zone. ADR-094 moves them; see §5.

## Checklist

- [ ] New key? Add exactly one row with exactly one status — verifier enforces it.
- [ ] New selector? It may read `enforced-policy` keys only. Anything else is a taxonomy change first.
- [ ] New namespace? `network-zone` from the §5 enum, conditionals per the namespace contract.
- [ ] Tempted by `backup-policy`, `scrape-port`, `log-format`, or `gateway: internal` routing? Stop — no readers exist. Land the consumer system first.
