---
name: workload-decision-review
description: >
  Trigger: new workload decisions, storage class choice, priority class, scrape
  kind, secret vehicle ESO or SOPS, onboarding analysis, app decisions review.
  Combined WHAT (one decision-review flow: trust pasted Deployment Intent else
  full evidence chain, workload verdicts with options and tradeoffs, record) +
  split HOW (area skills own authoring, referenced not duplicated). Read-only
  census of repo standards per workload decision.
license: Apache-2.0
---

# Workload Decision Review

Scope: homelab repo only. No secret values anywhere (names only).
No push/PR/merge without an explicit order.

## Architecture: WHAT combined, HOW split (user decision, forgejo-ci L8)

This skill owns the **WHAT**: one combined decision-review flow for a NEW
workload (or new component) BEFORE manifests are authored — Q-1 intent
check → per-decision censuses with verdicts → recorded verdict table.
The **HOW stays split** per workload area: this skill never authors YAML;
each verdict names its owner skill, which owns the authoring conventions.
Feeds `design-cilium-policy`, `app-template-workload`, `namespace-contract`,
`internal-app-exposure` (internal-ONLY; public sites: `docs/conventions/website-exposure.md`).

## The flow (combined WHAT)

1. **Q-1 — Intent pasted?** If the session carries a
   `docs/conventions/deployment-intent.md` intent block: trust its
   stateless / data-source / canonical / exposure answers for Q0–Q2 and
   skip rediscovery; unknowns stay explicit, never assumed. If absent:
   run the full evidence chain below. (Contract: `deployment-intent.md` —
   that file's intent-block shape is authoritative, never restated here.)
2. **Census per decision** (table below): verdict + file:line or live
   evidence + owner skill + provenance (live vs cached).
3. **Record**: emit the verdict table; genuine unknowns go back to the
   parent as open questions — never assumed, never debated in loops.

## Hard rules

- **Read-only: zero edits.** Output is verdicts + evidence, never manifests.
- **Anti-rot: recount censuses live, never trust cached numbers.** Every
  count (`rg`/`fd` object totals, kind tallies, rot lists) is re-measured
  in-session; a number copied from a previous task, plan, or log is stale
  until re-run. Case study: forgejo-ci T0/L5 — the S9 claim of "22 VMProbes
  against nonexistent DNS" did NOT reproduce on recount (18 VMProbe files,
  all on `targets.kubernetes` service discovery, zero dead static targets);
  the claim was marked STALE and only the real rot (3 empty runner
  manifests) was acted on.
- **Live-first, cached-fallback-with-warning.** `kubectl get ccnp -o yaml`
  (summarized; expect `ccnp-global-dns-egress`,
  `ccnp-global-zero-trust-baseline`, `ccnp-coredns-server`) when kubeconfig
  exists. Else read the cached
  `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-*.yaml`
  and mark every live-dependent verdict PROVISIONAL (stale warning, never
  silent). Never run cluster reads blind in CI.
- **Never invent identifiers.** Class names only from
  `infrastructure/crds/system/storage-classes/storage-classes.yaml`
  (7 classes) and `priority-classes.yaml` (5 levels); secret paths only
  per ADR-048; label keys only from the `namespace-contract` guide.
- **No authoring (HOW split).** CNP → `design-cilium-policy`;
  values → `app-template-workload`; namespace → `namespace-contract`;
  scrape shape → `docs/conventions/vm-crd-standard.md`. This skill decides
  WHAT, those decide HOW.
- **Schemas over memory.** `schemas/` vendors the API authorities
  (`cilium.io`, `gateway.networking.k8s.io`, `external-secrets.io`,
  `operator.victoriametrics.com`, Flux toolkits). Disputed fields (e.g.
  whether `namespaceSelector` exists in a CNP) are settled by grep in
  JSON, never recalled.

## Decision gates (WHAT rows; HOW lives with the owner)

| Decision | Census | Default verdict | HOW owner |
|---|---|---|---|
| DNS egress block? | ADR-037 + `ccnp-global-dns-egress` present? | NEVER per-workload (inherited via CCNP) | `design-cilium-policy` |
| CNP peers + selector lanes? | Live/cached CCNP + ADR-040/061 | Peer list + short/long lane forms; authoring delegated | `design-cilium-policy` |
| Scrape kind? | Does the app expose Prometheus `/metrics`? (probe port, read upstream docs/config) | `VMServiceScrape` + `athanor.io/scrape-target: service`; `VMPodScrape` ONLY with no stable Service (`openbao-transit` precedent); no endpoint → NO scrape, recorded (Headplane negative precedent) | Shape: `docs/conventions/vm-crd-standard.md` (T4-owned; link, do not duplicate) |
| Metrics reachability (RED plane)? | Is the workload's namespace covered by the CCNP observability gate? (live `kubectl get ns -l athanor.io/metrics-scrape=true`, else cached namespace census + PROVISIONAL) | CCNP-covered-via-label → per-workload lane PROHIBITED (record CCNP owner + live-proof gate below); uncovered → namespace label preferred, interim per-workload lane ONLY with convergence follow-up | `design-cilium-policy` |
| Chart vehicle? | Vendor chart ships? else plain app class? | Vendor chart → native chartRef + pin; NO native chart → bjw-s app-template (shared OCI pin); raw ONLY CronJob/static class with reason in README | `helmrelease-baseline` + `app-template-workload` |
| Secret vehicle? | Who owns the secret? | Rotation/operator-owned → read-only mount, NEVER ESO (headscale api-key precedent); app-owned → ESO + OpenBao contract (`contracts/contract.yaml` declared first, `mise run bao:converge`, then `ExternalSecret`); SOPS NEVER for app secrets (bootstrap-layer only per ADR-032 — zero files under `apps/`) | `bao-operator` + `docs/conventions/external-secrets-contract.md` (ADR-088) |
| Internal PKI trust? | Does the workload speak HTTPS to Gateway-fronted endpoints? | Namespace label `trust.athanor.io/root-ca: "true"` (trust-manager `Bundle athanor-homelab-root-ca-bundle`, ADR-070) + mount at `/etc/trust-manager/bundles/athanor-homelab-root-ca` + env per runtime (`NODE_EXTRA_CA_CERTS` Node, `SSL_CERT_FILE`/`REQUESTS_CA_BUNDLE` Python/Go, `GIT_SSL_CAINFO` git); renovate precedent PR #281 | `namespace-contract` (label) + trust-manager Bundle base |
| StorageClass? | Is the data reconstructible? | Stateless → NO PVC; CNPG databases → `longhorn-strict-local` (ADR-145), like all stateful single-node data; media → `longhorn-media-*`; multi-writer → `longhorn-rwx-shared`; never bare names, never `local-path-delete` for primary data | `app-template-workload` |
| RustFS backup? | Canonical data (DB) vs session/cache? | DB/canonical → RustFS lane (ADR-047 4-bucket taxonomy, ADR-052 pattern); session/cache → Retain + Longhorn recurring snapshots; stateless → none. Ask, never assume | Every workload declares exactly one lane per `docs/conventions/backup-lanes.md` (R1): `barman` / `kopia-velero` / `snapshot-only` / `reconstructible`, never two lanes for one byte (R2), with its RPO/RTO class (R4). Exclusion is `velero.io/exclude-from-backup` at resource level — `backup.velero.io/backup-volumes-excludes` only reroutes a volume to snapshot |
| PriorityClass? | Stateful vs ephemeral pods? | Stateful data pods → `app-stateful`; stateless app pods → `app-ephemeral`; NEVER `infra-*` for apps | `helmrelease-baseline` (tier mapping) |
| Image pin? | Upstream tags/digests at decision time? | Tag pinned exact always (ADR-009 OCI-first, ADR-015 explicit pinning); digest too where the OCI source supports it; never `:latest`, never floating majors | `app-template-workload` |
| Probes? | Real listener endpoints on the workload? | Liveness + readiness on real endpoints always; headless daemons exempt ONLY with a documented `PROBE EXEMPTION` comment — never fake `httpGet` theater | `app-template-workload` |
| Boot dependencies? | What does the entrypoint/first request need (DNS names, DB, upstreams) — and does the process WAIT/RETRY or DIE without it? | Every network dependency at boot must degrade-and-retry, never fatal-exit: HAProxy `server` hostname → `resolvers` + `init-addr last,libc,none` ([TIL](../../../docs/til/2026-11-28-haproxy-dns-startup.md)); nginx `proxy_pass` hostname → `resolver` + variable (authelia-issuer precedent, PR #1101); apps → wait-for-DB initContainer or client retry loop (miniflux/ente `connection refused` → CrashLoop precedent). A boot that `panic`s/`emerg`s/`fatal`s on a missing dependency is a finding, not a style | Stack HOW per case (TIL + postmortem `../../../docs/research/postmortem-2026-11-28-haproxy-dns-crashloop.md` §6); proxies via `app-template-workload` |

## Storage + backup triage (Q0–Q2, always paired)

Decide class + backup lane together. Never emit storage without backup verdict.

- Q-1 Intent pasted? See flow step 1 above (`deployment-intent.md`
  contract). If absent: run the Q0 evidence chain.
- Q0 Stateless? Prove with ordered chain, stop at first hit:
  1. Chart truth: `helm show values` at pin for `persistence.*` (ADR-065 runtime lookup, never vendored snapshots).
  2. Upstream docs semantics: what the data dir means (cache vs canonical DB).
  3. Live + repo SSOT: read `infrastructure/crds/system/storage-classes/storage-classes.yaml` for the 7 allowed names (never invent); check live `kubectl get pvc,helmrelease -n <ns>` or cached `apps/<app>/base/storage/`; if cached-only mark PROVISIONAL. Contradiction (Q0 stateless but PVC Bound) STOPS and asks parent.
  4. If still ambiguous: ask parent, never assume. If no persistent state: emit NO PVC, NO backup, STOP. Skip Q1–Q2.
- Q1 CNPG-managed Postgres? If yes: force `longhorn-strict-local` for `storage` + `walStorage` (ADR-145) and `velero.io/exclude-from-backup: "true"` via `inheritedMetadata.labels`; force Barman `barmanObjectStore` to `s3://athanor-backups/<app>/` via cluster-local RustFS endpoint (ADR-047/052); set `athanor.io/requires-s3: "true"` with ns `s3-client`. Do NOT use Velero per-DB or VolumeSnapshot as primary. STOP, skip Q2.
- Q2 Native file/data? Classify with sub-gates, Navidrome is the reference case:
  - Q2a Ownership (producer vs consumer)? Consumer-only data gets NO PVC and NO backup in this scope; reference the owner's claim.
  - Q2b Reconstructible? Re-downloadable (pipelines, queues, cache): snapshots only, never S3. Canonical/irreplaceable: RustFS lane required. Apply the category test from `docs/research/storage-recoverability-taxonomy.md`: **is the volume a projection of declarative state (Git/SOPS/OpenBao)?** If yes it is reconstructible by re-apply, not canonical — and a volume can change category when the context changes (an acquisition window closing makes "re-downloadable" media canonical).
  - Q2c Shared mount? One layer writes, another reads RO: `longhorn-rwx-shared` or existingClaim with explicit `accessModes` + `readOnly` mount; never an owned RW PVC over producer data.
  - Q2e Single-volume constraint (hardlinks/atomic moves)? Sharing pipelines MUST share ONE volume/filesystem — but **`subPath` only for READERS**: the writing importer (download client, library manager) mounts the whole volume, because `subPath` is a separate filesystem view and `link(2)` across it returns `EXDEV`, turning a hardlink import into a 2x copy and orphaning the seed. Subpaths are for RO consumers (a player mounting `media/music`) and for backup scoping (high-churn `incomplete/` no backup, staging `complete/` snapshots only, library Retain).
  - Q2d Class + size: single-node canonical sqlite → `longhorn-strict-local`; owned irreplaceable media → `longhorn-media-retain`; reproducible media/queues → `longhorn-media-xfs`. Size from chart defaults plus growth headroom, recorded.
  - Vehicle: CNPG → Barman `ScheduledBackup`; owned canonical file → RustFS lane + Longhorn snapshots; re-downloadable → snapshots only, never S3.
  - NEVER `local-path-delete` for primary data; NEVER bare names.
- Backup lane rule: DB/canonical requires RustFS lane (ADR-047). If the backup engine is not ready, declare the lane PROVISIONAL with follow-up, never silent.
- Storage authoring HOW (sizing, CNPG-vs-sqlite, arbiter, VSC, migration, backup floor, lifecycle gates, decision tree): skill `storage` (`assets/` baselines); WHAT stays in `docs/guides/storage-management.md`.

## Observability triage (always paired with the workload verdict)

New workloads get four observability answers, or an explicit absence:

- Metrics: `/metrics` endpoint? → `VMServiceScrape` + label
  `athanor.io/scrape-target: service`; pod without Service → `VMPodScrape`
  (openbao-transit precedent); no endpoint → NO scrape, declared
  (Headplane negative precedent). Media apps usually have no `/metrics` →
  declare absence + README note.
- Logs: stdout only, zero sidecars; `app`/`namespace` attrs automatic.
- Traces: opt-in ONLY (needs app SDK); 10% head-sampling default, 100%
  override for low-traffic debug (`docs/guides/logging-tracing-convention.md` S3).
- Dashboard: author owns a dashboard OR records "no dashboard — reason"
  in the README; provisioning per the Dashboard-as-code decision in
  `docs/guides/new-workload-observability-standard.md`.
- Standard HOW: `docs/guides/new-workload-observability-standard.md`;
  log-format inventory SIGNAL: `scripts/check-log-format-inventory.sh`.

## Execution steps

1. Load the `namespace-contract` guide + ADR-061 first (labels constrain
   everything downstream).
2. Census in order: cluster (live or cached+warning) → metrics-endpoint
   probe → sibling-secret census → storage/priority SSOT read.
   Recount every number live (anti-rot rule above).
3. Per decision: verdict + evidence + owner skill. Genuine unknowns go
   back to the parent as open questions.
4. Emit the verdict table with provenance per row (live vs cached vs file).

## Output contract

Return: verdict table (decision / verdict / evidence / owner skill /
provenance), open questions for the parent, and the handoff list. State
what was cached-vs-live explicitly.

## RED vs discovery + live-proof gate

Two planes, never confused: `athanor.io/metrics-scrape` on namespaces is
the RED plane (Cilium reachability); `athanor.io/scrape-target` on scrape
objects is the discovery plane (VMAgent selection). `0/0` targets on
`/targets` = discovery gap; `Policy denied` in hubble + DOWN with
timeouts = RED gap.

Gotcha — fail-closed lanes look green statically (headscale `b502fa2`
case study: static gates green, network dead). Static gates NEVER prove
reachability.

Mandatory live-proof gate for every scrape verdict (user shell — sandbox
has no kubeconfig, never cluster-read blind):

```bash
curl -s http://localhost:8429/targets   # via vmagent port-forward; want state=up
hubble observe --verdict DROPPED --from-namespace victoriametrics \
  --from-label app.kubernetes.io/name=vmagent --since 1m   # want zero flows
```

Verdict `reachable` requires target UP *and* zero drops; record
provenance per row.

## Promotion

Experimental: 1st use = headplane follow-up decisions. Promote to stable
on the 3rd workload use; demote or merge if contradicted.

## References

- Intent-block contract (Q-1): `docs/conventions/deployment-intent.md`
- Scrape/object shape (HOW, T4-owned): `docs/conventions/vm-crd-standard.md`
- `schemas/` — vendored API authorities (see Hard Rules: schemas over memory).
- CCNP cached fallback: `infrastructure/controllers/core/networking/cilium/production/network-policies/`
- VMAgent selectors: `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml`
- ESO mold + store: `apps/atuin/base/security/external-secret.yaml`,
  `infrastructure/controllers/core/security/external-secrets/base/security/cluster-secret-store-openbao.yaml`
- Storage SSOT: `infrastructure/crds/system/storage-classes/storage-classes.yaml`,
  `infrastructure/crds/system/priority-classes.yaml`
- ADR-037 (DNS), ADR-040/061 (selectors), ADR-048 (secret paths),
  ADR-047/052 (buckets/backups), ADR-032 (SOPS boundary).
