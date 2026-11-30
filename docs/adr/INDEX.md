# ADR Index — `athanor` homelab

Snapshot `2026-10-09` (v3). Statuses below mirror the `Status` line in each file, verified file-by-file. Source of truth is the file itself, not this table.

Rules: filename `NNN` is canonical (if a title says a different number, filename wins). Numbers are never reused. `013-ip-pools` was a 0-byte duplicate deleted during audit — the number `013` is retired, never reassigned; the surviving record is `013-network-segmentation-strategy.md`. New ADR = add one row here + bidirectional links per ADR-053 §2.

Start with [README](README.md), then [ADR-053](053-adr-lifecycle-standard.md) + [ADR-055](055-adr-governance-standard.md) (governance pair; ADR-054 is history).

## Quick path

1. Find your domain below → open the governing ADR → check its `Status` line.
2. `Accepted` = load-bearing. `Superseded` = history — read the linked successor. `Proposed` = pending acceptance, not yet binding. `Deprecated` = no longer applies, no successor.

## Docs governance

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [053](053-adr-lifecycle-standard.md) | ADR Lifecycle and Status Standard | Accepted | Single lifecycle authority |
| [054](054-adr-audit-and-enforcement-standard.md) | ADR Audit and Enforcement Standard | Superseded by ADR-055 | History; do not extend |
| [055](055-adr-governance-standard.md) | ADR Governance Standard | Proposed | Supersedes ADR-054; awaits acceptance |

## GitOps / Flux

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [001](001-repository-structure.md) | Repository Structure and GitOps Strategy | Proposed | History |
| [003](003-use-kustomize-overlays-for-env-separation.md) | Kustomize Overlays for Env Separation | Superseded by ADR-072 | See chain § |
| [010](010-fluxcd-orchestration-layers-architecture.md) | FluxCD Orchestration Layers (notes) | Proposed | Notes-only |
| [014](014-separation-of-infrastructure-provisioning-and-kubernetes-workloads.md) | Separation of Provisioning and Workloads | Accepted | Tofu provisions, GitOps reconciles |
| [030](030-flux-bootstrap-cluster-entrypoint.md) | Flux Bootstrap Cluster Entrypoint | Accepted | — |
| [031](031-gotk-bootstrap-to-fluxinstance.md) | GOTK Bootstrap to FluxInstance | Accepted | — |
| [067](067-core-vs-extended-controller-tiers.md) | Core vs Extended Controller Tiers (Substrate vs Capabilities) | Accepted | Membership test + boot order; atlas verdict pending |
| [032](032-flux-sops-secret-management-and-decryption-strategy.md) | Flux SOPS Secret Management | Accepted | Also Security |
| [038](038-fluxcd-helmrelease-targetNamespace-SOP.md) | HelmRelease targetNamespace SOP | Accepted | — |
| [043](043-crds.md) | Helm-Managed CRD Lifecycle | Accepted | — |
| [066](066-crd-single-owner-lifecycle.md) | Every CRD Gets Exactly One Owner (Explicit Flux Lifecycle) | Accepted | No implicit defaults; layer-01 vs chart-owned split |
| [072](072-kustomize-overlay-authoring-contract.md) | Kustomize Overlay Authoring Contract | Accepted | Supersedes ADR-003 |
| [073](073-path-standardization-family.md) | Path Standardization Family | Proposed | Registry + future rule; awaits acceptance |
| [074](074-monorepo-src-lane.md) | Monorepo src/ Lane for First-Party Apps | Proposed | Exception lane for app code; records topology/churn/OCI decisions |
| [076](076-mcp-servers-policy.md) | MCP Servers Policy (Flux-Operator-MCP Read-Only Only) | Proposed | Allowlist of one; rejects generic DevOps MCP list |

## Networking / Cilium / Gateway / DNS

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [011](011-gateway-strategy.md) | Cilium Security Posture and L7 Gateway | Superseded by ADR-056 | See chain § |
| [013-network](013-network-segmentation-strategy.md) | Network Segmentation Strategy | Accepted | Sole owner of NNN 013 |
| [022](022-Zero-Trust-Network-Isolation-via-2-Layer-Cilium-Identity-Matching.md) | Zero-Trust 2-Layer Cilium Isolation | Superseded by ADR-057 | See chain § |
| [025](025-cilium-network-policy-namespace-selector-standardization.md) | CNP Namespace Selector Standard | Superseded by ADR-061 | See chain § |
| [026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md) | Gateway API + Wildcard Certs in kube-system | Accepted | Gateway placement axis |
| [027](027-Adopting-`.internal`-TLD-for-In-Cluster-and-Homelab-Private-Wildcard-DNS.md) | `.internal` TLD for Private DNS | Accepted | — |
| [037](037-cluster-wide-coredns-egress-ingress-baseline.md) | CoreDNS Egress/Ingress Baseline | Accepted | Data-plane DNS baseline; Related ADR-044 |
| [040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md) | Namespace-Prefixed matchLabels | Superseded by ADR-081 | See chain § |
| [041](041-standardization-of-intra-namespace-network-policy-baseline.md) | Intra-Namespace Baseline | Accepted | — |
| [042](042-vmagent-clusterwide-network-policy-standard.md) | VMAgent Clusterwide Policy | Accepted | — |
| [044](044-cilium-network-policy-configuration-decoupling.md) | Decouple Cilium/SPIRE Policies | Accepted | Control-plane decoupling axis; Related ADR-037 |
| [049](049-standardizating-doble-quoted-values-in-cnp-manifests.md) | Double-Quoted Values in CNPs | Accepted | Slug typos fossilized |
| [050](050-standardize-cilium-gateway-api-exposure-through-load-balancer-services.md) | Gateway API via LoadBalancer Services | Accepted | Gateway exposure axis |
| [056](056-gateway-strategy-consolidation.md) | Consolidate Gateway Strategy on Cilium Gateway API | Proposed | Supersedes ADR-011; routes to 026 + 050 |
| [057](057-cilium-identity-matching-consolidation.md) | Consolidate Cilium Identity-Matching (022 → 061 + 040) | Proposed | Supersedes ADR-022; routes to 061 + 040 |
| [061](061-cilium-peer-selector-standard.md) | Cilium Peer-Selector Standard (Short + Long) | Proposed | Supersedes ADR-025; dual standard + mTLS deferred |
| [064](064-headscale-deployment-decisions.md) | Headscale Deployment Decisions (URL, Prefixes, No-OIDC-First) | Proposed | VPN-first access plane; defers OIDC + UDP relay |
| [077](077-headplane-ui-deployment.md) | Headplane UI Deployment (Web Console for Headscale) | Accepted | Server-side console; read-only API-key mount; OIDC deferred |
| [078](078-headplane-cookie-secret-eso.md) | Headplane Cookie Secret via ESO + OpenBao | Accepted | Partially supersedes ADR-077 §5; app-secret norm |
| [069](069-runner-direct-service-bypass-gateway.md) | Runner Direct Service Bypass Gateway | Proposed | CI east-west off gateway; complements 011/026 |
| [081](081-cilium-selector-implementation-standard.md) | Cilium Selector Implementation Standard (Executable Gates) | Proposed | Supersedes ADR-040; mechanics HOW/CAN, lanes stay 061 |
| [083](083-node-local-consumption-via-clusterip.md) | Node-Local Consumption of In-Cluster Services via ClusterIP | Proposed | Reaffirms ADR-050 (keep LB mode, reject hostNetwork); host-netns uses app ClusterIP, never the Gateway VIP; parallel path, document per app |
| [084](084-cnpg-operator-egress-clusterwide-contract.md) | CNPG Operator Egress as Clusterwide Contract (N-DB Scale) | Proposed | Operator → :8000 for N `<app>-db` via governed label; replaces per-app ns pins |
| [085](085-app-template-workload-identity-standard.md) | app-template Workload Identity Standard (Label Override via extraSelectorLabels) | Accepted | Overrides release-name label to the semantic app name via a chart values knob (`global.nameOverride` on the pinned 3.7.3, `extraSelectorLabels` on ≥5.3.0); fixes silent selector failures |
| [086](086-cilium-peer-selection-platform-actors.md) | Cilium Peer Selection for Platform Actors Without enforced-policy Identity | Accepted | Blesses SA key, defines tier hierarchy, converges 5 call sites |
| [102](102-blocky-ha-ci-dns.md) | Blocky HA (2 Replicas + PDB) for CI-Critical DNS | Proposed | 1 replica = total internal-DNS outage per restart; Quad9 NXDOMAIN poison; Cilium discarded with evidence |
| [103](103-lb-only-external-services.md) | LoadBalancer-Only for External Services (NodePort Rejected) | Proposed | Incident-probe exception only; norm in `docs/conventions/lb-over-nodeport.md`; complements 050 |
| [110](110-host-level-datapath-state-outside-gitops.md) | Host-Level Datapath State Outside GitOps Ownership | Proposed | Declares/verifies/retires kernel-runtime state GitOps cannot own (first instance: proxy-return `ip rule`); removal tied to upstream #49784/#46422 |
| [122](122-l7-dns-egress-standard.md) | L7 DNS Egress Standard (FQDN egress unavailable here, proxy-first) | Accepted | `toFQDNs` is not an admissible egress peer form until the pod→L7 hand-off is fixed and the canary is green; peer-form order is in-cluster forward proxy → address lane → `toFQDNs` last; `rules.http` explicitly out; fix branch held; inert FQDN lanes recorded as cleanup debt |
| [136](136-public-tls-termination-at-headscale.md) | Public TLS termination at headscale for one tailnet URL | Superseded by ADR-137 | Workload-owned wildcard exception to ADR-026; superseded before implementation: operator cannot speak TLS gRPC |
| [137](137-haproxy-tls-for-tailnet-control-plane.md) | HAProxy TLS front for the tailnet control plane | Proposed | Supersedes ADR-136; TLS at a local HAProxy, headscale stays plaintext for the operator's gRPC; single URL LAN+road |
| [138](138-haproxy-over-nginx-for-tailnet-tls.md) | HAProxy over nginx for the tailnet TLS proxy | Proposed | Proxy selection: TCP-mode TLS fit, cert PEM shape, VPS stack consistency, stats; related ADR-137 |
| [161](161-weather-proxy-nginx-bff.md) | Weather BFF on nginx — Dedicated Reverse Proxy Behind the Internal Gateway | Proposed | First ADR-122 form-1 consumer outside media: nginx BFF `weather.athanor.local` → gost :8888; no toFQDNs; cache emptyDir; related 122/132/137/119 |
| [162](162-provider-agnostic-ci.md) | Provider-Agnostic CI — One Contract, Signal Anywhere, Authority Local | Proposed | L0.5 check-manifest (registry, not runner); signal L1 on public GitHub/Codeberg, authority L2 stays on local Forgejo; 3 couplings parameterized; CircleCI deferred; ratchet zero-NEW-failures — related 133/161/113 |
| [146](146-split-dns-for-tailnet-internal-names.md) | Split-DNS for `*.athanor.local` on the tailnet | Proposed | `dns.nameservers.split` v0.29.4; override=false keeps device DNS primary; Blocky via tunnel; no public surface; related 026/064/137 |
| [153](153-dedicated-per-service-ca-and-tailnet-static-vip.md) | Dedicated per-service CA and tailnet-only static VIP for the SimpleX relay pair | Proposed | Also Security/PKI. Per-service CA outside the shared `pki_int` (a fingerprint pin over a shared intermediate claims "anything my PKI signed"; `k8s-webhooks` has `allow_any_name`), key in the OpenBao host plane and deleted from the volume by the init ceremony; one static VIP per relay (`192.168.100.246` SMP `5223`, `192.168.100.247` XFTP `8443`), raw TCP, no DNS name, no Gateway attachment; identity plane not involved; the address carries a credential never written to git — related 021/026/050/103/119/145/146 |
| [157](157-friend-onboarding-tailnet-only.md) | Friend onboarding stays on the tailnet; public exposure of the messaging relay rejected | Proposed | Amends 153 with the friend-onboarding rule it did not cover. Measured, not preferred: the access path is CGNAT so publishing needs a second public host whose 443 is already headscale's (137/138); admission control is one shared queue password with **no per-friend revocation**, so the blast radius public exposure cannot express is exactly what a tailnet ACL can; the address is bound to the certificate, so "publish temporarily" is unavailable; and a live credential defect — the `smp` start banner carrying the queue password into the log store — rides the same path and is a blocking prerequisite. Makes **no anonymity claim** in either direction: the relay is identity-anchored and outside the harness by construction, and one endpoint concentrates metadata rather than mixing it. Reversal conditions in §5 — related 153/156 |

## Storage / Longhorn

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [002](002-local-path-as-storage-provisioner.md) | Local Path as Storage Provisioner | Deprecated | Empty placeholder; see ADR-012/023 |
| [004](004-adding-longhorn-as-storage-provisioner.md) | Adding Longhorn as Storage Provisioner | Deprecated | Notes-only; decision lives in ADR-012/023 |
| [006](006-hybrid-storage-approach.md) | Hybrid Secret Management Approach | Deprecated | Dual status + evaporated Vault context |
| [012](012-longhorn-storage-bind-mount.md) | Longhorn Storage Bind Mount | Accepted | — |
| [023](023-dedicated-longhorn-storage-class-for-postgresql-cnpg.md) | Dedicated Longhorn Class for CNPG | Superseded by ADR-104 | Partial — class governance in 104; performance rationale survives |
| [079](079-headscale-storage-sqlite-over-postgres.md) | Headscale Storage Strategy (SQLite over PostgreSQL) | Proposed | Closes ADR-064 storage gap; no CNPG for headscale |
| [098](098-helm-managed-pvc-lifecycle-keep.md) | Helm-Managed PVC Lifecycle — `keep` Is Mandatory, Upgrades Prune | Proposed | Helm 4 prune-on-upgrade; keep audit + resource-set diff gate; see `docs/conventions/storage-pvc-lifecycle.md` |
| [104](104-cnpg-class-governance-backup-ownership.md) | CNPG Class Governance + Backup Ownership Arbiter | Superseded by ADR-145 | Partially superseded ADR-023; its dedicated-class and class-name skip rule are retired by ADR-145; dead-label removal and backup ownership remain history |
| [108](108-snapshot-lanes-csi-vs-longhorn-scheduler.md) | Snapshot Lanes — CSI VolumeSnapshot for On-Demand, Longhorn RecurringJob for Scheduled Retention | Proposed | S4 decision: CSI lane for on-demand/portable, Longhorn scheduler for retention; relates to 082/104 |
| [114](114-arr-stack-media-storage.md) | arr-stack Media Storage Strategy | Proposed | Single shared `/data` on `longhorn-media-retain` (replica 1, xfs, Retain); forbid per-type/per-ns split; L0.5 ns decision in storage-strategy guide; relates to ADR-012/047 |
| [129](129-arr-stack-games-leg.md) | The arr-stack Games Leg — DAT-First Acquisition, One Read-Only Reader, No New Volume, a Fourth Lifecycle Class | Superseded by ADR-139 | DAT lane primary (manifest verified by CRC32+size, CronJob-shaped; most trackers fail G1 and Prowlarr has no games app type); RomM read-only consumer, DAT manager the sole writer of `media/games`; no own PVC/namespace (ADR-114 forbids the split); fourth lifecycle class `irreplaceable` narrows ADR-047 and generalises ADR-121; corpus-first, reader-second; RomM inherits the ADR-117 privileged namespace with `drop: [ALL]` + the pre-merge `apps/media/` gate; superseded by ADR-139 (games leg retired), Context/Decision/Consequences preserved as history |
| [145](145-one-strict-local-stateful-storage-class.md) | One Strict-Local StorageClass for Stateful Workloads | Accepted | Supersedes ADR-104; retires `longhorn-postgres`, one class for CNPG and file state, Velero CNPG exclusion via `velero.io/exclude-from-backup`; Barman stays sole Postgres PITR |
| [130](130-two-representations-per-work.md) | Two representations per work: archival object vs working reflowable | Accepted | Format is a role decision, never an extension preference: an archival/attestation object (as acquired, immutable, carries stable pagination) plus a working/ingestion object (derived, reflowable, disposable, re-generable); justified on format-intrinsic grounds only, per `docs/research/text-formats.md` §7; selection decides the format, never conversion; citations address the archival object; blesses no acquisition source and creates no arr-stack rung; nothing superseded — related 113/114/121/128 |
| [131](131-longhorn-lifecycle-classes.md) | Longhorn Lifecycle Classes Drive Backup Membership | Proposed | Membership by lifecycle class, not by app: `irreplaceable` / `renewable` / `queue-or-ephemeral`, one imperative group label per volume (PVC label stays intent-only), three class jobs replace 40; census 2026-11-18: 46 volumes (12 irreplaceable, 12 renewable, 22 released orphans DO-NOT-LABEL), 38 jobs / 19 groups but 4 snapshots + 1 backup; `default` catch-all rejected (46 volumes incl. 345 GiB of orphans); CNPG/OpenBao keep their owning plane (ADR-104/082); target and bucket untouched; nothing superseded — related 129/128/121/114/108/079/047/104 |
| [133](133-acquisition-writers-and-read-only-readers.md) | Acquisition Writers and Read-Only Readers Are Domain Subsystems | Accepted | Domain subsystems over shared media invariants: the acquisition writer owns its library subtree, readers are RO consumers, metadata ownership is declared per domain, format/matcher/app choice stays lane-local; no provider, VPN, chart, backup or deploy decision — related 113/114/121/129/130/131; ADR-139 partially supersedes §7 (games writer/reader example) only, Decision untouched |
| [135](135-media-namespace-rbac-and-exec-contract.md) | Media Namespace RBAC and Exec Contract | Proposed | `media`-only identity/verb/subresource matrix with owner and fixture gate; no standing exec/portforward/attach, mutation by ceremony; ADR-117 C1-C5 and ADR-120 SA floor are unwired follow-ups — related 112/114/115/117/120/133 |
| [139](139-games-leg-retirement.md) | Games Leg Retirement — Personal Media Ingest Without a Cluster Catalog | Proposed | Retires the games leg; personal media is owned locally and ingested by the human outside any arr pipeline; no cluster catalog or replacement acquisition workload; supersedes ADR-129 and partially supersedes ADR-133 §7 only; ADR-114/117 untouched |
| [147](147-single-writer-backup-repository.md) | Single Writer Per Backup Repository | Accepted | One writer and one maintenance owner per Kopia repository; `kopiur` rejected as a second plane (candidate only as a replacement) and no Kopia UI against a Velero-owned repo (0.16 fork vs 0.22.x skew, delete-by-default, key resident); verification stays `kubectl` + harness; ADR-111 host repo out of scope — related 082/047/052/067/111 |
| [148](148-three-homes-for-crd-knowledge.md) | Three Homes for CRD Knowledge | Accepted | Machine field truth = generated `schemas/**` (gate, contract is "every rendered group/kind/version", proven by velero.io carrying only `schedule_v1.json`); snippets = per-skill `assets/`; human contract = prose per kind. A hand-maintained repo-wide schema/snippet directory is rejected; authority order is schema for shape, `--dry-run=server` for behaviour, ADR for policy; machine-local artefacts stay out of git — related 065/113/122/147 |
| [155](155-rustfs-data-volume-on-strict-local-single-replica.md) | RustFS Data Volume Moves to `longhorn-strict-local`, One Replica, by Cutover | Proposed | 100Gi `rustfs-data` (buckets `athanor-vault` + `athanor-backups`, i.e. Ente photos plus the Barman/Longhorn/Velero targets themselves) leaves `local-path-retain` for `longhorn-strict-local`: `Retain`, `WaitForFirstConsumer`, snapshots, growth, replicas 1 (one node, one failure domain — copies on one NVMe are rollback, not backup). Records that the HelmRelease's `storageclass.name` is inert under `existingClaim.dataClaim`, so the change is an ADR-152 cutover with the consumer quiesced, `rsync -aHAX --numeric-ids`, byte+consumer-path verification, Git-owned claim in the 0-byte `pvc.yaml`, old claim deleted last. Backup lane is `irreplaceable-local` snapshots only — no class S3 backup, because the backup target lives inside the same volume. Does NOT deliver offsite durability (ADR-154 unimplemented) or a restore drill; no class created or re-parameterised — related 012/041/047/079/082/097/098/114/131/145/152/154; supersedes nothing |

## S3 / RustFS

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [034](034-rustfs-s3-buckets-naming-convention-standard.md) | S3 Storage Taxonomy and Path Standard | Superseded by ADR-047 | Back-reference present |
| [035](035-rustfs-s3-credentials-kvv2-path-standardization.md) | S3 Secret Paths in OpenBao | Accepted | Partially superseded by ADR-088 (split-by-responsibility survives) |
| [047](047-rustfs-s3-buckets-naming-convention.md) | S3 Bucket Taxonomy Expansion | Accepted | Supersedes ADR-034; 4-bucket taxonomy |
| [052](052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md) | Zero-Trust eBPF Contract for CNPG S3 Backups | Accepted | Governs DB → RustFS data plane |
| [082](082-velero-kopia-backup-plane.md) | Velero with Kopia as the Offsite File-Backup Plane | Accepted | BSL SSOT + Kopia over Restic; answers TODO one-liner; accepted 2026-11-25 on live proof, per-deployment rules in `docs/conventions/backup-lanes.md` |
| [097](097-rustfs-operator-deferred.md) | RustFS Operator Deferred (Plain-Helm Staged Switch) | Proposed | Operator v0.0.8 pre-release, no OTLP field, no PVC adoption; revisit triggers |
| [154](154-backblaze-b2-as-offsite-destination.md) | Backblaze B2 as the Offsite Destination | Accepted | Accepted 2026-11-26; gives ADR-047's unimplemented offsite mirror a named destination. Six decisions: B2 Cloud Storage, not Computer Backup (that is an endpoint-agent product class with no object API); EU Central (Amsterdam) as a posture choice only (price identical across regions, US legal reach unchanged); two application keys with the mirror key stripped of `deleteFiles`, because append-only is a credential capability and rclone's `--immutable` still permits deletion; no Object Lock and no lifecycle delete rules; N=7 dated prefixes (65.3 GB peak, ≈$4.60/yr); private TLS-only bucket on the native `rclone b2` backend. The region is chosen at account creation and cannot be changed, so a wrong choice is a re-mirror and a new account; the mirror stays unimplemented until the human mints the delete-less key, and nothing claims coverage before that — related 047/082/088/151/152; supersedes nothing |

## Security / Secrets / PKI

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [017](017-decryption-engine-switch.md) | Flux Decryption GPG to Age | Accepted | — |
| [018](018-standardized-naming-convention-for-external-secrets-kinds.md) | Naming for ExternalSecrets Kinds | Superseded by ADR-088 | Single-bundle `<app>-secrets` replaced by `<app>-<responsibility>` |
| [019](019-mtls-strategy.md) | Deprecating App-Layer mTLS | Accepted | — |
| [021](021-decoupled-global-issuer-and-workload-certificate-strategy.md) | Decoupled Issuer and Workload Certs | Accepted | — |
| [028](028-cert-manager-auto-approval-controller-strategy.md) | Omit auto-approval / Approver Policy | Accepted | — |
| [029](029-sops-over-eso-openbao-for-alerting-path-observability.md) | SOPS over ESO/OpenBao for Alerting | Accepted | Also Observability |
| [033](033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md) | OpenBao Raft + Pre-Upgrade Gate | Accepted | Lifecycle/backup axis; Related ADR-039 |
| [039](039-openbao-raft-storage-architectural-change.md) | OpenBao Raft Architectural Change | Accepted | Topology/storage axis; Related ADR-033 |
| [046](046-remove-openbao-transit-management-from-opentofu.md) | Remove Transit from OpenTofu | Accepted | — |
| [048](048-openbao-secrets-path-standardization.md) | Namespace Isolation for KVv2 Paths | Superseded by ADR-088 | Mount-relative path family survives as the canonical spelling; truncated tail — see audit report |
| [059](059-openbao-dr-divergence-reconciliation.md) | Reconcile OpenBao DR Divergence (033 ↔ 039) | Proposed | Related-only; no supersession |
| [070](070-trust-manager-bundle-distribution-internal-ca-trust.md) | Trust Manager Bundle Distribution for Internal CA Trust | Proposed | Automates CA distribution to Forgejo Runner via trust-manager Bundle |
| [080](080-agent-observer-read-only-access.md) | Read-Only Observer Identity for AI Agents | Superseded by ADR-115 | Eyes-without-hands RBAC survives as optional hardening; the blanket `pods/exec` denial is replaced by a named read-only exec class per lane |
| [100](100-github-mirror-credential-classes.md) | GitHub as Mirror and Portfolio, Credentials by Blast Radius | Proposed | Also GitOps/Flux; C1/C1a/C2/C3 credential classes, material by failure domain |
| [088](088-secret-payload-contract.md) | Secret Payload Contract | Accepted | Supersedes ADR-018, ADR-048; partially supersedes ADR-035 (split-by-responsibility survives) |
| [095](095-openbao-adopt-alias-without-rotation.md) | Adopt Alias Without Rotation | Accepted | Amends ADR-088's generator vocabulary with `adopt:<OLD>`; supersedes nothing |
| [111](111-host-credential-provisioning-under-one-unlock.md) | Host Credential Provisioning Under One Authorized Unlock | Proposed | Agents seed host-plane records and mint scoped Forgejo tokens under one unlocked vault; controls are the manifest ceiling + vault gate + audit line, the ack is a decision record (D2), `contract.yaml` untouched (D6) |
| [113](113-chart-vehicle-default.md) | Chart Vehicle Default (native vs app-template vs raw) | Proposed | Vendor chart wins; else bjw-s app-template; raw only CronJob/static class; ADR-085 is identity-only |
| [118](118-mise-env-bao-addr-route-default.md) | mise [env] BAO_ADDR Route Default | Accepted | Workstation client default is the declarative route; VAULT_ADDR/TF_VAR/transit deliberately untouched; break-glass is forward + direct script |
| [112](112-scoped-debug-capability.md) | Scoped Agent Debug Capability (Read-Only Doas Wrapper + Ephemeral Debug Pod) | Proposed | Read-only wrapper allowlist + ephemeral pod; scopes k3d-local-dev never-sudo; related 080, 110 |
| [115](115-agent-exec-lanes.md) | Agent Exec Lanes — Read-Only by Default, Mutation by Ceremony | Accepted | Supersedes ADR-080; read-only exec named per lane, mutation by per-operation ceremony; host plane stays ADR-112 |
| [117](117-media-capability-class-pss.md) | Capability-Class Privileged for the Media Namespace | Proposed | `media` enforce privileged + warn restricted for gluetun NET_ADMIN (no node access); CI gate substitutes admission; amendment 2026-11-13 records compensation stack C1-C5, the occupancy table and the `check-media-namespace.sh` gate spec; relates ADR-094/114/120 |
| [119](119-identity-plane-authelia-hybrid-sso.md) | Identity Plane — Authelia as Single Login, Hybrid OIDC + Edge Ext-Authz | Proposed | One process behind one policy: `/api/authz/ext-authz` on routes + OIDC for Forgejo/Grafana; cookie domain `athanor.local`; fail-closed, break-glass = route-scoped GitOps revert; OpenBao UI, ntfy, registry and L4 lanes excluded by design |
| [120](120-workload-rbac-resource-floor.md) | Cluster Workload RBAC and Resource Floor | Proposed | Four-plane framing (admission/RBAC/CNP/quota); every workload owns a SA in Git with automount false, zero bindings by default, token opt-in justified; every namespace gets Quota + LimitRange; `media` pilot + conversion table; enforcement is a repo check (no policy engine); also Conventions/IaC |
| [121](121-audiobook-engine-choice.md) | Audiobook engine choice: Audiobookshelf, audioserve rejected | Proposed | ABS (Node + SQLite, idle 113-130MB) on `/data/media/audiobooks` read-write in `media/` per ADR-114/117/120; scan pathology budgeted (`max-old-space-size`, `/metadata/streams` emptyDir, off-peak batches); audioserve rejected (no DB/scraping/podcasts/ebooks/users, rigid naming, absolute-path cache key, stale Android, 2-5min/book); dedicated ns only if hand-curated; related 047/113/114/116/117/120 |
| [123](123-soulseek-lane-engine-choice.md) | Soulseek Engine Choice — slskd + soularr Bridge, Import Stays Lidarr's | Proposed | slskd is the Soulseek access layer; soularr accepted as the v1 bridge over nightly-only plugin routes (`Lidarr.Plugin.Slskd`, native plugin) and immature `slusk`; bridge is thin, import stays Lidarr's (L3b); Tubifarry deferred (nightly + Codec Tinker), aurral OPEN (not decided here); lane ships idle (`no-connect`, no world lane) until the paid VPN month; one contract payload for the API key; related 081/085/088/098/113/114/116/117 |
| [160](160-soulseek-single-identity.md) | One Stable Soulseek Identity Behind the VPN | Proposed | Exactly one slskd-held identity, always behind VPN with kill-switch; no extra accounts for anonymity (correlatable exits); rotation is availability-only with recorded reason; credential via contract/ESO payload — related 053/055/088/111/123 |
| [124](124-agent-credential-session-cache.md) | Agent Credential Session Cache (One Pop-up per 6h Window) | Proposed | One read-only 6h child of the authorized unlock, cached 0600 in `$XDG_RUNTIME_DIR`; write lanes still need root; reconciles ADR-111 D4 and ADR-115 §5 via §7/ADR-112 |
| [125](125-stateless-opentofu-for-openbao.md) | Stateless OpenTofu for OpenBao | Accepted | No state backend by explicit scope decision while single-writer + idempotent + no-destroy preconditions hold; .tf stays FORMA; writers are PUT-idempotent; reopen triggers defined |
| [134](134-vaultwarden-exposure-options.md) | Vaultwarden Exposure Options — Internal-Only, LAN-Only, Public, or Deferred | Superseded by ADR-140 | Option A accepted: internal-only `*.athanor.local`, tailnet off-LAN, one Authelia `ExternalAuth` filter + `ReferenceGrant` + `default_policy: deny`, browser-only edge enforcement and fail-closed 403 accepted; no public route; S5 human-vault boundary and S6 skill/contract debts recorded as prerequisites; related 026/047/050/064/070/088/103/107/113/119/131 |
| [140](140-vaultwarden-authelia-sso.md) | Vaultwarden Native Authelia OIDC SSO | Superseded by ADR-142 | Supersedes ADR-134 Decision items 1-2 (edge filter + ReferenceGrant): confidential OIDC client `vaultwarden`, PKCE S256, redirect `https://vaultwarden.athanor.local/identity/connect/oidc-signin`, scopes `openid offline_access profile email`, existing `one_factor` policy; native login kept as break-glass with `SSO_ONLY=false`; master password still required; internal-only exposure retained — partially superseded by ADR-142 for its one-web-redirect client shape and native-client-unverified statement only; related 088/113/119 |
| [142](142-vaultwarden-browser-extension.md) | Bitwarden Browser-Extension SSO with Vaultwarden | Proposed | Partially supersedes ADR-140 :52/:59 and :115-116 only: two-hop extension SSO (`client_id=browser` → Vaultwarden `sso-connector.html` redirect → Authelia via Vaultwarden's own `oidc-signin` callback); no new Authelia redirect URI and no Vaultwarden extension flag; master password still required, Authelia session reused, real click-through operator-attested (S6); desktop/mobile and mobile CA trust out of scope; ADR-134 internal-only exposure and human-vault boundary intact — related 119/134 |

## Observability

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [016](016-observability-scrape-switching-strategy.md) | Observability Strategy (distributed scrapes) | Superseded by ADR-091 | The distributed model survives; the missing half (who collects, how a target resolves) is 091 |
| [024](024-switching-to-centralized-observability-namespace.md) | Centralized Observability Namespace | Superseded by ADR-094 | Three namespaces stay; the zone labels are corrected; no workload moves |
| [051](051-monitoring-architecture-standardization-for-cloudnativepg-databases.md) | Monitoring for CNPG vs Stateless | Accepted | One-way link to ADR-042 |
| [060](060-observability-scrape-refinement.md) | Observability Scrape Refinement (016 ↔ 051) | Accepted | Related-only; no supersession; re-verified 2026-10-21 |
| [062](062-observability-logs-visualization-engines.md) | Observability Engines for Logs and Visualization (Loki + Grafana) | Proposed | Defers Quickwit/GreptimeDB/Perses with triggers; §logs partially superseded by ADR-096, Grafana half stays live; Grafana is gated behind a green plane |
| [096](096-observability-logs-traces-victoria-stack.md) | Observability Logs + Traces on Victoria Stack (VL + VT) | Proposed | Partially supersedes ADR-062 §logs (Loki → VictoriaLogs); Grafana half stays live |
| [063](063-scrape-label-selector-standard.md) | Scrape-Label Selector Standard (Closed Kind Lanes + Probe Lane) | Accepted | Related-only; retires ADR-016 §36 mandate; re-verified 2026-10-21 |
| [091](091-single-writer-collection-and-target-resolution.md) | Single-Writer Collection and Target Resolution | Proposed | Supersedes ADR-016; vmagent is the only collector; four-layer target contract |
| [093](093-metrics-data-lifecycle.md) | Metrics Data Lifecycle | Proposed | Retention 3M, 50k series ceiling, daily backup with a freshness rule |
| [094](094-observability-namespace-topology.md) | Observability Namespace Topology | Proposed | Supersedes ADR-024; three namespaces, one zone, PSS per namespace |
| [071](071-alerts-notifications-pipeline-record.md) | Alerts-Notifications Pipeline Record (ntfy + Flux + VMA + Secrets) | Accepted (A) | ADR-029 companion; alerting-plane SOPS carve-out incl. `apps/observability/ntfy/**` |
| [092](092-absence-semantics-and-deadman-switch.md) | Absence Semantics and the Dead-Man Switch | Proposed | `up == 0` is blind to a vanished target; watchdog + out-of-cluster witness |
| [105](105-vmui-exposure-and-vmanomaly-deferral.md) | Expose Embedded vmui, Defer vmanomaly | Accepted | vmui route planned (follow-up slice); vmanomaly deferred with falsifiable triggers |
| [106](106-vmui-lane-shape-refinement.md) | vmui CNP Lane Shape Refinement | Accepted | Refines 105§2 (related-only, no supersession): fromEntities ingress + 8428/8429 |
| [107](107-vmagent-ui-internal.md) | Expose Embedded vmagent UI Internal-Only (CORE Rationale) | Accepted | Mirrors 105/106 for vmagent: vmagent.athanor.local + fromEntities ingress → 8429 |
| [126](126-alert-plane-agent-consumer-legitimacy.md) | Alert-Plane Consumer Legitimacy — Standing Read-Only Agent Lane, Repair Gated | Accepted | Two consumer classes (device, agent-read) with four legitimacy conditions (ro ACL proven by a refused publish, host-plane token, report-only output, attended start); autonomous repair deferred behind a cumulative bar — a venue surviving ADR-033's nightly sleep, a standing-grant ADR of its own, and a bounded runbook class; identity register stays in conventions, never in an immutable record (related 029/071/092/111/115/124) |

## Application / geo

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [132](132-decloud-geo-stack.md) | De-cloud Geo Stack — five separable planes, local-first | Accepted | Accepted 2026-11-20 after the search/routing closeout; tiles, labels, search and routing shipped (Valhalla alternates + maneuvers); isochrones service-only; Panoramax Phase 3 / not started |
| [149](149-ente-photos-deployment-vehicle.md) | Ente Photos Deployment Vehicle — bjw-s app-template (community chart rejected) | Accepted | Accepted 2026-11-24 after the owner's explicit gate; related-only to ADR-113/045/047/052/088/145; no supersession |
| [151](151-openbao-backup-lane.md) | OpenBao Backup Lane — an Application Export, Not a Volume Copy | Accepted | Raft-native `bao operator raft snapshot save` is the lane; Velero/Kopia must not adopt the Raft volume (live Raft/BoltDB mid-write); `app-native-export` added to the R1 verdict set; the transit seal instance is a restore prerequisite with only crash-consistent protection (asymmetry accepted and recorded); unseal material stays out of any snapshot; restore drill + staleness alert required before the lane is called proven; the pre-upgrade gate ADR-033 promised is absent — related 033/082/047/148 |
| [152](152-storage-mutations-are-cutovers.md) | Storage Mutations Are Cutovers | Accepted | Immutable PVC fields (class, access mode, volume mode, selector, dataSource, volumeName) change only by cutover: snapshot → new claim beside the old → byte + application verification → quiesce → switch through Git → soak → delete last. Labels/annotations are the only free mutation and the Longhorn group is a label; `dataSource` restore is unproven in this repo and carries a documented fallback; empty-but-`Bound` is the failure mode the sequence exists to catch — related 098/145/047/148 |
| [141](141-miniflux-domain-profiles.md) | Miniflux Domain Profiles via One User and Hidden Categories | Proposed | One Authelia identity; categories as domain boundaries; multiple users/instances rejected; no new ntfy topic |
| [150](150-music-player-desktop-client-choice.md) | Music player desktop client choice — Feishin primary, Supersonic fallback, rmpc deferred | Proposed | Feishin for file-backed theming + configurable keybindings; Supersonic for gapless + bidirectional queue; Web UI admin only; mobile out of scope (see navidrome-music-player-clients.md) |
| [156](156-workstation-phone-device-bridge-choice.md) | Workstation↔phone device bridge — KDE Connect daemon as the bridge, kcd as the scriptable alternative | Proposed | Four-class vocabulary fixed (device-integration bridge / LAN file transfer / folder sync / WAN transfer CLI); measured on the host over ten-minute windows rather than quoted: KDE Connect is 18 packages ≈63 MiB of disk (≈34 MiB of it telephony for an unused SMS plugin) and 36.3 MiB PSS idle, kcd 12.34 MiB and 11.3 MiB PSS — but the two **own heaps are equivalent** (8.8 vs 8.5 MiB) and the whole gap is reclaimable Qt6/KF6 mapping, so the cost is page cache, not working set; the Plasma desktop shell is not pulled (15 KF6 framework libraries only). kcd deferred, not rejected: same protocol and same phone app make it the drop-in, but it has no supervisor under OpenRC and one maintainer with 0 AUR votes. Clipboard stays off the SimpleX relay; Valent rejected (Flatpak-only host), GSConnect rejected (i3, not GNOME); LocalSend and WAN CLI classes deferred until a transfer actually fails. No phone was paired, so no transfer is proven. **Deployment vehicle: host configuration, not a workload** (`docs/conventions/host-plane-vs-cluster.md`); operational config lives in chezmoi and `~/sysadmin`, referenced not copied. **Host-state caveat:** measured on Artix/OpenRC/i3-X11 and the host moves to Arch/systemd/Hyprland, which voids three of the four reasons kcd was deferred (supervisor, clipboard path, Flatpak-only Valent) — the kcd verdict must be re-tested after the migration, not inherited — related 150/153/112/111 |
| [158](158-podcasts-in-audiobookshelf.md) | Podcasts in Audiobookshelf — separate library, Jellyfin explicitly out | Proposed | Second ABS library `podcasts` (`mediaType: podcast`, `/podcasts`); Jellyfin rejected (no podcast type, video resume, no feed lane); Navidrome rejected (music/Subsonic); no RSS fetcher v1 — related 114/121/130/131/133/146/150 |
| [159](159-no-lidarr-for-classical-music.md) | No Lidarr for Classical Music — wantlist→slskd pipeline, Lidarr stays for non-classical | Proposed | Permanent exclusion (not a metadata gap); catalogue-number keyed fetch via slskd REST, metaflac-verified, no unverified import; vault owns verdicts — related 114/123/150 |

## Registry / OCI

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [008](008-harbor-as-private-OCI-registry.md) | Harbor as Private OCI Registry | Proposed | Awaits acceptance decision; assumed by Accepted ADR-009 |
| [009](009-prefer-oci-registries.md) | Prefer OCI Registries | Accepted | — |
| [075](075-container-build-engine-buildah.md) | Buildah via podman build (sole engine) | Accepted | Related ADR-009, ADR-069 |

## Conventions / IaC

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [005](005-version-pining-with-mise.md) | Version Pinning with Mise | Accepted | — |
| [007](007-pathing-convention-in-infrastructure-as-code.md) | Pathing Convention in IaC | Accepted | Governs ADR-007 pathing |
| [015](015-explicit-version-pining-and-orchestrated-updates.md) | Explicit Pinning and Orchestrated Updates | Proposed | Related ADR-005 |
| [020](020-metadata-lifecycle-governance-and-label-abstraction-strategy.md) | Metadata Lifecycle Governance | Superseded by ADR-058 | See chain § |
| [036](036-pruning-redundant-label-pattern.md) | Pruning Redundant Label Pattern | Accepted | `part-of` scope axis |
| [045](045-SSOT-kustomization-labels.md) | SSOT Kustomization Labels | Accepted | Transformer + SSOT boundary axis |
| [058](058-label-ssot-consolidation.md) | Consolidate Kustomize Label SSOT (020 → 036 + 045) | Proposed | Supersedes ADR-020; routes to 036 + 045 |
| [065](065-retire-vendored-upstream-values.md) | Retire Vendored Upstream Values (Runtime Lookup Instead) | Proposed | Pins + helm show values replace reference/ snapshots |
| [087](087-base-integrity-is-machine-verified.md) | Base Integrity Is Machine-Verified | Accepted | Gate: ancestry + tree-drift (GATE), staleness overlap (SIGNAL); ADR numbers checked against base |
| [099](099-persistent-rootful-socket-k3d-validation.md) | Persistent Rootful Socket for K3D Validation | Proposed | Reverses TIL L14; per-run gate removed |
| [101](101-checkout-retry-infra-flake.md) | Checkout Retry on Runner DNS Flake | Proposed | One verbatim `if: failure()` retry per checkout (11 pr-gate + 1 publish-crds); warmup/mirror-patch/runner-level discarded |
| [128](128-personal-document-management.md) | Personal Document Management: Folder + Toolkit-CLI, DMS Deferred | Proposed | Default for 1-150 docs/yr; DMS via gated pilot only |
| [143](143-factura-e-emission-channel.md) | Factura E Emission Channel — Assisted PC First, Gated WSFEX | Superseded by ADR-144 | Recovered historical emission-channel decision under a free number because ADR-134 was already occupied on main; superseded by ADR-144 for the default contador gate and agent boundary only |
| [144](144-factura-e-self-service-gate.md) | Factura E Self-Service Gate — Candidate-Only Agent, Human Emission, Accountant Escalation | Accepted | Supersedes ADR-143 gate only: self-service `CANDIDATE_ONLY` draft prep, human issues/captures CAE, agent never emits or signs, paid contador escalates licensed acts and triggers; ADR-128/111 and WSFEX disablement intact |
| [109](109-src-project-documentation-strategy.md) | `src/` Project Documentation Strategy + Decorative Identity Governance | Proposed | Docs ladder L0–L3 in `src/AGENTS.md`; `visual-identity.md` is the normative decorative ref; vessel→workload mapping REJECTED |
| [127](127-mise-task-cluster-target-declaration.md) | Cluster Mutation Targets Are Declared, Not Ambient | Proposed | No global [env] KUBECONFIG; live intent per [tasks."<name>".env]; script guard + SIGNAL check; ADR-118 is the record precedent |

## Supersession chains (all live pairs)

Bidirectional per ADR-053 §2 — each old ADR carries `Superseded by`, each new ADR carries `Supersedes`:

| Old | New | Direction |
|-----|-----|-----------|
| ADR-054 (Audit and Enforcement Standard) | ADR-055 (Governance Standard) | 054 → 055: mutable debt inside an immutable standard + missing Status line |
| ADR-011 (Gateway Strategy, Traefik-era) | ADR-056 (Gateway Consolidation) | 011 → 056: authority consolidated into ADR-026 (placement) + ADR-050 (exposure) |
| ADR-022 (2-Layer Identity Matching) | ADR-057 (Identity-Matching Consolidation) | 022 → 057: single-axis strategy subsumed by the dual standard; authority routed to ADR-061 (selection rule) + ADR-040 (format) |
| ADR-025 (Namespace Selector Standard) | ADR-061 (Peer-Selector Standard) | 025 → 061: mandated `namespaceSelector` field does not exist in the CNP API; mTLS mandate unimplemented (deferred with criteria) |
| ADR-020 (Metadata Lifecycle Governance) | ADR-058 (Label SSOT Consolidation) | 020 → 058: authority consolidated into ADR-045 (transformer/SSOT) + ADR-036 (`part-of` scope) |
| ADR-034 (S3 Taxonomy, 2-bucket) | ADR-047 (Bucket Taxonomy Expansion, 4-bucket) | 034 → 047: back-reference added on ADR-034; forward `Supersedes` already on ADR-047 |
| ADR-077 §5 (`cookie_secret` via SOPS) | ADR-078 (`cookie_secret` via ESO + OpenBao) | 077 §5 → 078: app-secret norm is ESO + OpenBao (5 sibling precedents); SOPS is bootstrap-layer per ADR-032 |
| ADR-080 (Read-Only Observer Identity) | ADR-115 (Agent Exec Lanes) | 080 → 115: the blanket `pods/exec` denial is refuted by the house skills that already order read-only in-pod CLI reads; replaced by a named read-only class per lane + per-operation mutation ceremony. 080 §1 (no admin kubeconfig in a sandbox) is carried forward unchanged |
| ADR-040 (Namespace-Prefixed matchLabels) | ADR-081 (Selector Implementation Standard) | 040 → 081: format-only rule subsumed by executable gates (exact/set + whitelist pre-check); lanes stay ADR-061 |
| ADR-018 (Naming for ExternalSecrets Kinds) | ADR-088 (Secret Payload Contract) | 018 → 088: single-bundle `<app>-secrets` replaced by `<app>-<responsibility>` over a closed vocabulary |
| ADR-048 (Namespace Isolation for KVv2 Paths) | ADR-088 (Secret Payload Contract) | 048 → 088: the mount-relative `k8s/<ns>/<app>` path family survives as the canonical manifest spelling |
| ADR-134 (Vaultwarden Exposure Options) | ADR-140 (Vaultwarden Native Authelia OIDC SSO) | 134 → 140: edge `ExternalAuth` + `ReferenceGrant` decision items 1-2 replaced by a native confidential Authelia OIDC client (PKCE S256, `one_factor`, native login kept with `SSO_ONLY=false`); internal-only exposure and human-vault boundary survive; 134 Context/Decision/Consequences untouched per ADR-053 §3 |
| ADR-140 (Vaultwarden Native Authelia OIDC SSO) | ADR-142 (Bitwarden Browser-Extension SSO with Vaultwarden) | 140 → 142: partial supersession of ADR-140 :52/:59 one-web-redirect client shape and :115-116 native-client-unverified statement only; two-hop browser extension uses Vaultwarden's own `oidc-signin` callback to Authelia and its stored `sso-connector.html` client redirect, so no new Authelia redirect URI and no extension flag; read-only authorize probe measured 307 to Authelia (S4), real click-through operator-attested (S6); master password still required, ADR-134 internal-only exposure and human-vault/machine-secret boundary intact; 140 Context/Decision/Consequences untouched per ADR-053 §3 |
| ADR-129 (arr-stack games leg) | ADR-139 (Games Leg Retirement) | 129 → 139: whole-record supersession after retirement of the games leg; local human ingest, no cluster catalog; ADR-129 Context/Decision/Consequences untouched per ADR-053 §3 |
| ADR-143 (Factura E Emission Channel — Assisted PC First, Gated WSFEX) | ADR-144 (Factura E Self-Service Gate — Candidate-Only Agent, Human Emission, Accountant Escalation) | 143 → 144: default contador OK gate replaced by self-service `CANDIDATE_ONLY` preparation, human emission/CAE capture and event-triggered accountant escalation; agent never emits/signs and WSFEX stays disabled; ADR-143 Context/Decision/Consequences untouched per ADR-053 §3 |

Related-only chains (explicitly non-superseding, both/all sides stay live):

- `033 ↔ 039 ↔ 059`: ADR-033 (lifecycle/backup axis) and ADR-039 (topology/storage axis) linked by mutual `Related ADRs`; ADR-059 reconciles without superseding. All three agree both stay `Accepted` (059 itself `Proposed` until accepted).
- `016 ↔ 051 ↔ 060` (plus `024` context): ADR-016 (distributed model) specialized per workload type by ADR-051; ADR-060 records the refinement verdict. All links `Related` only; 016 and 051 stay `Accepted`. One-way `051 → 042` reference (telemetry scraping background) has no back-link; tracked as residual debt. **Updated 2026-10-21:** ADR-016 is now `Superseded by ADR-091` (the collection model it never decided) and ADR-024 is `Superseded by ADR-094` (the topology it got wrong). The 016 ↔ 051 ↔ 060 refinement verdict itself is unchanged and now sits under ADR-091, which restates what still holds.
- `050 ↔ 083`: ADR-083 (node-local consumption via ClusterIP) **reaffirms** ADR-050 instead of superseding it — the LoadBalancer/VIP exposure model stays load-bearing, and 083 adds its host-netns corollary plus the hostNetwork-mode rejection. ADR-050 carries no back-link yet: residual debt of the same kind as `051 → 042` above.
- `088 ↔ 095`: ADR-095 (adopt alias) **amends** ADR-088's generator vocabulary by adding `adopt:<OLD>` without superseding it — the payload contract's Decision stays authoritative and both records stay `Accepted`.
- `062 §logs ↔ 096`: ADR-096 **partially supersedes** ADR-062 §logs only (Loki choice replaced by VictoriaLogs; Grafana half stays live). ADR-062 Context/Decision untouched per ADR-053 §3; both records stay `Proposed`.
- `023 → 104 → 145`: ADR-104 **partially superseded** ADR-023 (class-governance half: `longhorn-postgres` sole CNPG class + Velero skip rule; performance rationale survives). ADR-145 now **supersedes ADR-104** and retires the dedicated class entirely: `longhorn-strict-local` is the single stateful class and CNPG PVCs opt out of Velero with `velero.io/exclude-from-backup`. ADR-023 and ADR-104 Context/Decision/Consequences stay untouched per ADR-053 §3.
- `114 ↔ 121 ↔ 128 ↔ 130`: ADR-130 (two representations per work) is Accepted as of 2026-11-22 and supersedes nothing — no Context, Decision or Consequences text was edited (ADR-053 §2, §3). It decides the *format roles* of a text work: ADR-114 keeps both objects on the single shared `/data`, ADR-121 keeps audiobooks with Audiobookshelf, ADR-128 keeps the games leg (and the comics/manga image lane) untouched, and ADR-113 supplies whatever chart a future reader uses. All four stay as they are.
- `133 → 113/114/121/129/130/131` (related-only): ADR-133 is Accepted and states the general writer/reader boundary over shared platform invariants. It supersedes nothing and edits no existing ADR; the related records stay live with their own narrower decisions.
- `133 §7 ↔ 139`: ADR-139 **partially supersedes** ADR-133 §7 only (the games DAT writer / RomM RO reader example; that leg is retired). ADR-133's Decision is untouched per ADR-053 §3, and its general writer/reader boundary stays `Accepted` and authoritative for the live media domains.
- `135 → 112/114/115/117/120/133` (related-only): ADR-135 applies the RBAC/exec contract to `media` only and supersedes nothing. ADR-115 owns verb lanes and the mutation ceremony, ADR-117 owns the PSS compensation stack and absent namespace gate, ADR-120 owns the per-workload SA floor; all related records stay live.
- `136 → 137`: ADR-137 **supersedes** ADR-136 before implementation. Discovery showed headscale v0.29.4 shares one `tlsConfig` between HTTP and gRPC, and headscale-operator v0.6.1 cannot speak TLS gRPC (upstream `infradohq/headscale-operator#144`) — so TLS must terminate in a local HAProxy (ADR-137), with HAProxy chosen over nginx in ADR-138. ADR-136's `Certificate` work is retained; its termination location is replaced. 136's status line flipped to `Superseded by ADR-137`; Context/Decision/Consequences untouched per ADR-053 §3.
- `113 ↔ 145 ↔ 147` (related-only): ADR-149 selects bjw-s `app-template` for self-hosted Ente Photos and classifies the `l4gdev/helm-charts` community chart as third-party, not a vendor chart under ADR-113. ADR-113 stays `Proposed`, ADR-145 stays `Accepted`, and ADR-149 was accepted 2026-11-24; nothing is superseded. ADR-045 (Kustomization label SSOT), ADR-047 (`athanor-vault`), ADR-052 (two-layer S3 labels), ADR-088 (ESO/OpenBao secrets) and ADR-145 (`longhorn-strict-local`) all remain live constraints on the workload.
- `153 → 021/026/050/103/119/146` (related-only): ADR-153 composes existing rules instead of replacing any — ADR-021 owns issuer topology, ADR-026/050 own Gateway exposure, ADR-103 keeps external Services LoadBalancer-only, ADR-119 keeps the L4 lanes out of the identity plane, ADR-146 owns tailnet split DNS. It is the first `client-pinned` instance under `docs/conventions/certificate-authority-classes.md` and the first use of `docs/conventions/raw-tcp-vip-exposure.md`; both documents close gaps no ADR covered, so nothing is superseded and no accepted text is edited.
- `154 → 047/082/088/151/152` (related-only): ADR-154 names the offsite destination ADR-047 asserted and ADR-082 never decided, and supersedes nothing. ADR-047's bucket taxonomy and its "no offsite for re-downloadable media" clause stay live and unedited; ADR-082 keeps ownership of the backup plane (the mirror replicates that plane's output, it is not a second lane); ADR-088 governs the mirror key's payload shape once it exists; ADR-151/152 keep their own lanes. The mirror is unimplemented at the time of acceptance, so no ADR-047 offsite claim is satisfied by this row.

## Deprecated records

| ADR | Reason |
|-----|--------|
| ADR-002 | Empty placeholder, never Accepted; storage decision lives in ADR-012/023 |
| ADR-004 | Notes-only, no normative Decision; storage decision lives in ADR-012/023 |
| ADR-006 | Dual `Proposed / Accepted` status plus evaporated Vault context; misfiled under Storage |

No Deprecated record has a successor — per ADR-053 §4, `Deprecated` (not supersession) is the correct terminal state.

## Deleted file note

- `013-ip-pools.md` (0 bytes, duplicate NNN with `013-network-segmentation-strategy.md`, never load-bearing) was deleted during audit. Number `013` is retired and will never be reused, per ADR-053 §5. The surviving record is `013-network-segmentation-strategy.md`.

## Maintenance

- New ADR `NNN`: add one row in the matching domain table + update the chain section above if it supersedes. Filename `NNN` wins on conflict; numbers are never reused.
- Status flips: update the file's status line, this row, and the chain section together (atomic file + row + chain). Never edit Context/Decision/Consequences of an accepted ADR (ADR-053 §3).
- Verify with `scripts/check-adr.sh` (status vocabulary, exactly-one-status, bidirectional links, filename-wins, NNN uniqueness, INDEX-vs-file consistency). Debt detail goes in a dated audit report, never in a standard file.
