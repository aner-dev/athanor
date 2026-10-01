# ADR Index — `athanor` homelab

Snapshot `2026-10-01`. Statuses below are point-in-time as declared in each file. Source of truth is the file itself, not this table. Audit of the 52 pre-053 ADRs is pending — expect `Accepted → Deprecated / Superseded` flips in v2.

Rules: filename `NNN` is canonical (if a title says a different number, filename wins). Numbers are never reused. `013` is duplicated (two files). New ADR = add one row here + bidirectional links per ADR-053 §2. Debt details live in ADR-054, not here.

Start with [README](README.md), then [ADR-053](053-adr-lifecycle-standard.md) + [ADR-054](054-adr-audit-and-enforcement-standard.md).

## Quick path

1. Find your domain below → open the governing ADR → check its `Status` line.
2. `Accepted` = load-bearing. Anything else = history or proposal — read the linked successor.

## Docs governance

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [053](053-adr-lifecycle-standard.md) | ADR Lifecycle and Status Standard | Accepted | Governs lifecycle; self-referential |
| [054](054-adr-audit-and-enforcement-standard.md) | ADR Audit and Enforcement Standard | (no Status line) | Governs audit; itself missing status — fix in audit |

## GitOps / Flux

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [001](001-repository-structure.md) | Repository Structure and GitOps Strategy | Proposed | Monorepo + Flux + Kustomize |
| [003](003-use-kustomize-overlays-for-env-separation.md) | Kustomize Overlays for Env Separation | Accepted | — |
| [010](010-fluxcd-orchestration-layers-architecture.md) | FluxCD Orchestration Layers (notes) | (missing) | Notes-only, no heading/status |
| [014](014-separation-of-infrastructure-provisioning-and-kubernetes-workloads.md) | Separation of Provisioning and Workloads | Accepted | Tofu provisions, GitOps reconciles |
| [030](030-flux-bootstrap-cluster-entrypoint.md) | Flux Bootstrap Cluster Entrypoint | Accepted | — |
| [031](031-gotk-bootstrap-to-fluxinstance.md) | GOTK Bootstrap to FluxInstance | Accepted | — |
| [032](032-flux-sops-secret-management-and-decryption-strategy.md) | Flux SOPS Secret Management | Accepted | Also Security |
| [038](038-fluxcd-helmrelease-targetNamespace-SOP.md) | HelmRelease targetNamespace SOP | Accepted | — |
| [043](043-crds.md) | Helm-Managed CRD Lifecycle | Accepted | Titles `ADR 013` — filename wins |

## Networking / Cilium / Gateway / DNS

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [011](011-gateway-strategy.md) | Cilium Security Posture and L7 Gateway | Accepted | — |
| [013-network](013-network-segmentation-strategy.md) | Network Segmentation Strategy | Accepted | Duplicate NNN with `013-ip-pools` |
| [013-ip-pools](013-ip-pools.md) | (empty) | (missing) | 0 bytes; duplicate NNN |
| [022](022-Zero-Trust-Network-Isolation-via-2-Layer-Cilium-Identity-Matching.md) | Zero-Trust 2-Layer Cilium Isolation | Accepted | — |
| [025](025-cilium-network-policy-namespace-selector-standardization.md) | CNP Namespace Selector Standard | Accepted | — |
| [026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md) | Gateway API + Wildcard Certs in kube-system | Accepted | — |
| [027](027-Adopting-`.internal`-TLD-for-In-Cluster-and-Homelab-Private-Wildcard-DNS.md) | `.internal` TLD for Private DNS | Accepted | — |
| [037](037-cluster-wide-coredns-egress-ingress-baseline.md) | CoreDNS Egress/Ingress Baseline | Accepted | — |
| [040](040-namespace-prefixed-matchLabels-standard-for-cilium-policies.md) | Namespace-Prefixed matchLabels | Accepted | Load-bearing CNP standard |
| [041](041-standardization-of-intra-namespace-network-policy-baseline.md) | Intra-Namespace Baseline | Accepted | — |
| [042](042-vmagent-clusterwide-network-policy-standard.md) | VMAgent Clusterwide Policy | Accepted | Titles `ADR-041` — filename wins |
| [044](044-cilium-network-policy-configuration-decoupling.md) | Decouple Cilium/SPIRE Policies | Accepted | Titles `ADR-042` — filename wins |
| [049](049-standardizating-doble-quoted-values-in-cnp-manifests.md) | Double-Quoted Values in CNPs | Accepted | — |
| [050](050-standardize-cilium-gateway-api-exposure-through-load-balancer-services.md) | Gateway API via LoadBalancer Services | Accepted | — |

## Storage / Longhorn

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [002](002-local-path-as-storage-provisioner.md) | (empty) | (missing) | 0 bytes |
| [004](004-adding-longhorn-as-storage-provisioner.md) | Longhorn notes | (missing) | Notes-only, no heading/status |
| [006](006-hybrid-storage-approach.md) | Hybrid Secret Management Approach | Invalid (`Proposed / Accepted`) | Must become exactly one status in audit |
| [012](012-longhorn-storage-bind-mount.md) | Longhorn Storage Bind Mount | Accepted | — |
| [023](023-dedicated-longhorn-storage-class-for-postgresql-cnpg.md) | Dedicated Longhorn Class for CNPG | Accepted | — |

## S3 / RustFS

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [034](034-rustfs-s3-buckets-naming-convention-standard.md) | S3 Storage Taxonomy and Path Standard | Accepted | Target of `047 Supersedes`, no back-ref (broken) |
| [035](035-rustfs-s3-credentials-kvv2-path-standardization.md) | S3 Secret Paths in OpenBao | Accepted | — |
| [047](047-rustfs-s3-buckets-naming-convention.md) | S3 Bucket Taxonomy Expansion | Accepted | `Supersedes ADR-034`; heading lacks `ADR-` prefix |
| [052](052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md) | Zero-Trust eBPF Contract for CNPG S3 Backups | Accepted | Governs DB → RustFS data plane |

## Security / Secrets / PKI

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [017](017-decryption-engine-switch.md) | Flux Decryption GPG to Age | Accepted | Titles `ADR 001` — filename wins |
| [018](018-standardized-naming-convention-for-external-secrets-kinds.md) | Naming for ExternalSecrets Kinds | Proposed | — |
| [019](019-mtls-strategy.md) | Deprecating App-Layer mTLS | Accepted | Titles `ADR 003` — filename wins |
| [021](021-decoupled-global-issuer-and-workload-certificate-strategy.md) | Decoupled Issuer and Workload Certs | Accepted | — |
| [028](028-cert-manager-auto-approval-controller-strategy.md) | Omit auto-approval / Approver Policy | Accepted | — |
| [029](029-sops-over-eso-openbao-for-alerting-path-observability.md) | SOPS over ESO/OpenBao for Alerting | Accepted | Also Observability |
| [033](033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md) | OpenBao Raft + Pre-Upgrade Gate | Accepted | — |
| [039](039-openbao-raft-storage-architectural-change.md) | OpenBao Raft Architectural Change | Accepted | — |
| [046](046-remove-openbao-transit-management-from-opentofu.md) | Remove Transit from OpenTofu | Accepted | — |
| [048](048-openbao-secrets-path-standardization.md) | Namespace Isolation for KVv2 Paths | Accepted | — |

## Observability

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [016](016-observability-scrape-switching-strategy.md) | Observability Strategy (distributed scrapes) | (missing) | No Status section |
| [024](024-switching-to-centralized-observability-namespace.md) | Centralized Observability Namespace | Accepted | — |
| [051](051-monitoring-architecture-standardization-for-cloudnativepg-databases.md) | Monitoring for CNPG vs Stateless | Accepted | Titles `ADR-036` — filename wins |

## Registry / OCI

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [008](008-harbor-as-private-OCI-registry.md) | Harbor as Private OCI Registry | Proposed | — |
| [009](009-prefer-oci-registries.md) | Prefer OCI Registries | Accepted | — |

## Conventions / IaC

| ADR | Title | Status | Notes |
|-----|-------|--------|-------|
| [005](005-version-pining-with-mise.md) | Version Pinning with Mise | Accepted | — |
| [007](007-pathing-convention-in-infrastructure-as-code.md) | Pathing Convention in IaC | Accepted | Governs ADR-007 pathing |
| [015](015-explicit-version-pining-and-orchestrated-updates.md) | Explicit Pinning and Orchestrated Updates | Proposed | Titles `ADR-005` — filename wins |
| [020](020-metadata-lifecycle-governance-and-label-abstraction-strategy.md) | Metadata Lifecycle Governance | Accepted | — |
| [036](036-pruning-redundant-label-pattern.md) | Pruning Redundant Label Pattern | Accepted | — |
| [045](045-SSOT-kustomization-labels.md) | SSOT Kustomization Labels | Accepted | Load-bearing label standard |

## Supersession chains

- `047 → 034`: `047` declares `Supersedes ADR-034`; `034` has no back-reference. Broken pair per ADR-054. No other `Supersedes` / `Superseded by` links exist in the corpus (verified `2026-10-01`).
- No `Deprecated` ADRs at snapshot. Expect additions during audit.

## Maintenance

- New ADR `NNN`: add one row in the matching domain table + update this chain section if it supersedes. Filename `NNN` wins on conflict.
- Status flips during audit: update the row + the file's status line together. Never edit Context/Decision/Consequences of an accepted ADR (ADR-053 §3).
- Debt (empty files, duplicates, drift, missing status): tracked in ADR-054. This index only flags inline, never duplicates the audit table.
