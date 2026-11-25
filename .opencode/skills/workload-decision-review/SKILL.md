---
name: workload-decision-review
description: "Trigger: new workload decisions, storage class choice, priority class, scrape kind, secret vehicle ESO or SOPS, onboarding analysis, app decisions review. Read-only census of repo standards per workload decision, returning verdicts for authoring skills."
license: Apache-2.0
metadata:
  author: "aner"
  version: "0.3.0"
  status: experimental
  tags: "onboarding,census,storage,secrets,observability,cilium,read-only"
---

# Workload Decision Review

## Activation Contract

Read-only analysis for a NEW workload (or new component) BEFORE manifests are
authored. Runs the standard censuses (cluster policy, metrics, secrets, storage,
priority) and returns one verdict per decision with file:line or live evidence.
Feeds `design-cilium-policy`, `app-template-workload`, `namespace-contract`,
`internal-app-exposure`. Never authors YAML here.

## Hard Rules

- **Read-only: zero edits.** Output is verdicts + evidence, never manifests.
- **Live-first, cached-fallback-with-warning.** `kubectl get ccnp -o yaml`
  (summarized; expect `ccnp-global-dns-egress`, `ccnp-global-zero-trust-baseline`,
  `ccnp-coredns-server`) when kubeconfig exists. Else read the 8 cached
  `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-*.yaml`
  and mark every live-dependent verdict PROVISIONAL (stale warning, never silent).
  Never run cluster reads blind in CI.
- **Never invent identifiers.** Class names only from
  `infrastructure/crds/system/storage-classes/storage-classes.yaml` (7 classes)
  and `priority-classes.yaml` (5 levels); secret paths only per ADR-048; label
  keys only from the `namespace-contract` guide.
- **No authoring.** CNP → `design-cilium-policy`; values → `app-template-workload`;
  namespace → `namespace-contract`. This skill decides WHAT, those decide HOW.
- **Schemas over memory.** `schemas/` vendors the API authorities (`cilium.io`,
  `gateway.networking.k8s.io`, `external-secrets.io`,
  `operator.victoriametrics.com`, Flux toolkits). Disputed fields (e.g. whether
  `namespaceSelector` exists in a CNP) are settled by grep in JSON, never recalled.

## Decision Gates

| Decision | Census | Default verdict |
|---|---|---|
| DNS egress block? | ADR-037 + `ccnp-global-dns-egress` present? | NEVER per-workload (inherited via CCNP) |
| CNP peers + selector lanes? | Live/cached CCNP + ADR-040/061 | Peer list + short/long lane forms; authoring delegated |
| Scrape kind? | Does the app expose Prometheus `/metrics`? (probe port, read upstream docs/config) | `VMServiceScrape` + `athanor.io/scrape-target: service` (VMAgent `serviceScrapeSelector`, `vmagent-metrics-collector.yaml:26-33`); `VMPodScrape` ONLY with no stable Service (`openbao-transit` precedent); no endpoint → NO scrape, recorded (Headplane negative precedent) |
| Metrics reachability (RED plane)? | Is the workload's namespace covered by the CCNP observability gate? (live `kubectl get ns -l athanor.io/metrics-scrape=true`, else cached namespace census + PROVISIONAL) | CCNP-covered-via-label → per-workload lane PROHIBITED (record CCNP owner `ccnp-vmagent-egress`/`ccnp-metrics-target-ingress` + live-proof gate below); uncovered → namespace label preferred, interim per-workload lane ONLY with convergence follow-up (remove lane + add label) |
| Secret vehicle? | Who owns the secret? | Rotation/operator-owned → read-only mount, NEVER ESO (headscale api-key precedent); app-owned → ESO + OpenBao (`openbao-store`, `cluster-secret-store-openbao.yaml`, atuin mold, Vault ceremony BEFORE manifests); SOPS NEVER for app secrets (bootstrap-layer only per ADR-032 — zero files under `apps/`) |
| StorageClass? | Is the data reconstructible? | Stateless → NO PVC; CNPG databases → `longhorn-strict-local` (ADR-145: zero network overhead, revision counter off, Retain safety), like all stateful single-node data; media → `longhorn-media-*`; multi-writer → `longhorn-rwx-shared`; never bare names, never `local-path-delete` for primary data |
| RustFS backup? | Canonical data (DB) vs session/cache? | DB/canonical → RustFS lane (ADR-047 4-bucket taxonomy, ADR-052 pattern); session/cache → Retain + Longhorn recurring snapshots; stateless → none. Ask, never assume |
| PriorityClass? | Stateful vs ephemeral pods? | Stateful data pods → `app-stateful`; stateless app pods → `app-ephemeral` (tier-mapping lives in `helmrelease-baseline`); NEVER `infra-*` for apps |
| Image pin? | Upstream tags/digests at decision time? | Tag pinned exact always (ADR-009 OCI-first, ADR-015 explicit pinning); digest too where the OCI source supports it (deSEC precedent); never `:latest`, never floating majors |
| Probes? | Real listener endpoints on the workload? | Liveness + readiness on real endpoints always (`app-template-workload` rule); headless daemons exempt ONLY with a documented `PROBE EXEMPTION` comment — never fake `httpGet` theater |
| Inventory registration? | Is the workload's job in `tests/observability/expected-targets.yaml`? | **Every new workload registers its job in the inventory** (ADR-091 §3, B4). A scrape that is not in the inventory is a contract violation, and a listed job that does not exist is one too. Add the entry (job, target, kind, namespace, source, tier, `required`, notes) in the same change that adds the scrape; `scripts/check-vmrules.sh` fails on a required job with no down rule |

## Storage + Backup Triage (Q0-Q2, always paired)

Decide class + backup lane together. Never emit storage without backup verdict.

- Q-1 Intent pasted? If a `docs/conventions/deployment-intent.md` block is present: trust its stateless/data-source/canonical/exposure answers for Q0-Q2 and skip rediscovery; unknowns stay explicit. If absent: run the Q0 evidence chain.
- Q0 Stateless? Prove with ordered chain, stop at first hit:
  1. Chart truth: `helm show values` at pin for `persistence.*` (ADR-065 runtime lookup, never vendored snapshots).
  2. Upstream docs semantics: what the data dir means (cache vs canonical DB).
  3. Live + repo SSOT: read `infrastructure/crds/system/storage-classes/storage-classes.yaml` for the 7 allowed names (never invent); check live `kubectl get pvc,helmrelease -n <ns>` or cached `apps/<app>/base/storage/`; if cached-only mark PROVISIONAL. Contradiction (Q0 stateless but PVC Bound) STOPS and asks parent.
  4. If still ambiguous: ask parent, never assume. If no persistent state: emit NO PVC, NO backup, STOP. Skip Q1-Q2.
- Q1 CNPG-managed Postgres? If yes: force `longhorn-strict-local` for `storage` + `walStorage` (ADR-145; `apps/linkding/base/storage/database-postgres.yaml:38-44` shape precedent, class name updated) and `velero.io/exclude-from-backup: "true"` via `inheritedMetadata.labels`; force Barman `barmanObjectStore` to `s3://athanor-backups/<app>/` via cluster-local RustFS endpoint (ADR-047/052); set `athanor.io/requires-s3: "true"` with ns `s3-client`. Do NOT use Velero per-DB or VolumeSnapshot as primary. STOP, skip Q2.
- Q2 Native file/data? Classify with sub-gates, Navidrome is the reference case:
  - Q2a Ownership (producer vs consumer)? If the workload only consumes data owned by another layer, emit NO PVC and NO backup in this scope and reference the owner's claim. Example: Navidrome `/music` RO is produced by the arr stack, so music gets no verdict here; only Navidrome `/data` sqlite is owned and canonical.
  - Q2b Reconstructible? If re-downloadable (arr/torrent pipelines, queues, cache): NO RustFS S3 lane per ADR-047 (privilege + offsite bandwidth); snapshots only. If canonical/irreplaceable: RustFS lane required.
  - Q2c Shared mount? If one layer writes and another reads (arr writes, Navidrome reads RO): `longhorn-rwx-shared` or existingClaim with explicit `accessModes` + `readOnly` mount; never give the consumer an owned RW PVC over producer data.
  - Q2e Arr-stack single volume (hardlink constraint)? Downloader + arrs (prowlarr, radarr, qbittorrent) MUST share the SAME volume/filesystem for hardlinks and atomic moves; separate PVCs double space and break seeding. One shared claim with `subPath` per role: `incomplete/` (high churn, no backup, no snapshots), `complete/` (staging, snapshots only), `media/` (library, Retain). Reference workloads: prowlarr/radarr config sqlite owned per app → `longhorn-strict-local` + RustFS lane; download area → `longhorn-media-xfs`, never S3.
  - Q2f Audiobookshelf vs Navidrome? Unlike Navidrome RO `/music`, Audiobookshelf WRITES metadata/progress into the library, so its library mount is owned RW (`longhorn-media-retain` + RustFS lane for irreplaceable audiobooks); transcode/processing tmp → `emptyDir`, no backup.
  - Q2d Class + size: single-node canonical sqlite `/data` → `longhorn-strict-local` (Retain, strict-local, revision counter off); irreplaceable media owned here → `longhorn-media-retain` (xfs, Retain); reproducible media/queues → `longhorn-media-xfs`; size deliberately from chart defaults plus growth headroom, recorded. Engine precedent: linkding + atuin stay on CNPG (working PITR beats churn); future single-user low-write apps default sqlite here per ADR-079.
  - Vehicle: CNPG → Barman `ScheduledBackup` (`backup-pg.yaml` pattern); owned canonical file → RustFS lane + Longhorn snapshots (`volume-snapshot.yaml` pattern); re-downloadable → snapshots only, never S3.
  - NEVER `local-path-delete` for primary data (default class deletes host path on PVC removal); NEVER bare names.
- Backup lane rule: DB/canonical requires RustFS lane (ADR-047 4-bucket taxonomy). If Velero+kopia not ready, declare lane PROVISIONAL with follow-up, never silent.
- Velero file-level (engine RESOLVED, 2026-11-25)? Every workload's bytes have exactly one lane — declare it and cite the standard, never re-derive it: `docs/conventions/backup-lanes.md` (R1 verdict, R2 no-byte-twice, R4 RPO/RTO class). `barman` → CNPG PVCs excluded at resource level via `inheritedMetadata.labels` (ADR-145), never Velero; `kopia-velero` → owned canonical file data on the Velero Schedule to the RustFS BSL; `snapshot-only` → Longhorn RecurringJob, which is rollback inside one failure domain, not backup; `reconstructible` → no backup with the reason named (ADR-047). Exclusion trap: `backup.velero.io/backup-volumes-excludes` alone REROUTES the volume to a snapshot, it does not skip the bytes. Always emit the verdict with the storage decision; `odd/tasks/velero-backup-coverage.md` is the census that measures these declarations against live reality.

## Telemetry Shape Triage (Q3, observability)

Ask the workload's telemetry SHAPE before any scrape/OTLP wiring, after Q0-Q2.
Shapes declare intent; a signal-gate later verifies declaration vs reality (S6).
Normative detail lives in `docs/guides/logging-tracing-convention.md` and the
scrape/labels contracts linked below — this section only asks and routes,
never duplicates them.

- Q3a Logs? stdout? JSON or text? JSON preferred, plain tolerated; record which
  for the JSON-inventory SIGNAL gate.
- Q3b Metrics? Exactly one of three shapes: (1) exposes Prometheus `/metrics`
  path:port → `VMServiceScrape` + `athanor.io/scrape-target: service`
  (`VMPodScrape` ONLY with no stable Service); (2) OTLP-push only → NO scrape,
  wire the collector OTLP receiver instead; (3) neither → declare absent,
  recorded (Headplane negative precedent). Worked example — rustfs: exposes NO
  `/metrics`, 100% OTel-collector-oriented per upstream docs → shape (2): no
  `VMServiceScrape`, collector OTLP-receiver wiring (integration pending, S6).
- Q3c Traces? Emits OTLP spans? Default: NO — zero emitters in `apps/` today;
  opt-in only per the convention.
- Q3d Wiring + PSS hint? Resulting wiring: `VMServiceScrape` vs collector OTLP
  receiver vs none (RED plane `athanor.io/metrics-scrape` + discovery plane
  `athanor.io/scrape-target` per the live-proof gate below; per-workload lane
  rules unchanged). PSS is a hint only: hostPath/hostPorts (node-level
  collectors) → privileged precedent; ordinary workloads → baseline; the
  decision lives with the authoring skill, recorded here.
- Return Q3 shape verdicts as extra rows alongside the 10-row table; existing
  rows unchanged.
- Contracts (link, don't duplicate): `docs/guides/logging-tracing-convention.md`
  (tiers, DoD checklist, PSS tree); namespace label contract
  `docs/guides/namespace-label-contract.md` + `docs/guides/labels-taxonomy.md`;
  VMAgent selectors
  `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml:26-33`.

## Execution Steps

1. Load the `namespace-contract` guide + ADR-061 first (labels constrain everything
   downstream).
2. Census in order: cluster (live or cached+warning) → metrics-endpoint probe →
   sibling-secret census → storage/priority SSOT read.
3. Per decision: verdict + evidence + owner skill. Genuine unknowns go back to the
   parent as open questions — never assumed, never debated in loops.
4. Emit the verdict table with provenance per row (live vs cached vs file).

## Output Contract

Return: 10-row verdict table (decision / verdict / evidence / owner skill /
provenance), open questions for the parent, and the handoff list. State what was
cached-vs-live explicitly.

## RED vs Discovery + Live-Proof Gate (harvested 2026-10-14, CCNP egress fix)

Two planes, never confused: `athanor.io/metrics-scrape` on namespaces is the
RED plane (Cilium reachability — can vmagent's SYN arrive?); `athanor.io/scrape-target`
on scrape objects is the discovery plane (does VMAgent select this target?).
Either without the other is coherent and diagnosable: `0/0` targets on
`/targets` = discovery gap (selector matches nothing); `Policy denied` in
hubble + DOWN with timeouts = RED gap.

Gotcha — fail-closed lanes look green statically: lane 1b (`toEndpoints`
`scrape-target: service`) matched zero live pods because the value lives on
VMServiceScrape objects, not on pods (headscale `b502fa2` case study: static
gates green, network dead). Same class: ingress `endpointSelector` ANDing
pod-label + ns-label selected one pod cluster-wide while comments promised OR.
Static gates NEVER prove reachability.

Mandatory live-proof gate for every scrape verdict (user shell — sandbox has
no kubeconfig, never cluster-read blind):

```bash
curl -s http://localhost:8429/targets   # via vmagent port-forward; want state=up
hubble observe --verdict DROPPED --from-namespace victoriametrics \
  --from-label app.kubernetes.io/name=vmagent --since 1m   # want zero flows
```

Verdict `reachable` requires target UP *and* zero drops; record provenance
(live vs cached) per row. `connection refused` / `404` on an UP-network path
are workload-layer bugs (wrong port/path in chart or scrape), never policy —
route to the owning skill, never to `design-cilium-policy`.

## Promotion

Experimental: 1st use = headplane follow-up decisions. Promote to stable on the
3rd workload use; demote or merge if contradicted.

## References

- `schemas/` — vendored API authorities (see Hard Rules: schemas over memory).
- CCNP cached fallback: `infrastructure/controllers/core/networking/cilium/production/network-policies/`
- VMAgent selectors: `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml:26-33`
- ESO mold + store: `apps/atuin/base/security/external-secret.yaml`,
  `infrastructure/controllers/core/security/external-secrets/base/security/cluster-secret-store-openbao.yaml`
- Storage SSOT: `infrastructure/crds/system/storage-classes/storage-classes.yaml`,
  `infrastructure/crds/system/priority-classes.yaml`
- ADR-037 (DNS), ADR-040/061 (selectors), ADR-048 (secret paths), ADR-047/052
  (buckets/backups), ADR-064 §5 + ADR-077/078 (secret family + precedent),
  ADR-032 (SOPS boundary).
