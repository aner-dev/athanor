# Handoff envelope — T1 analysis (Prowlarr L2)

Feature: `odd/tasks/prowlarr.md` · Task: T1 · Date: 2026-11-10 · Session:
`~/workspaces/homelab.feat-prowlarr` (`feat/prowlarr`, base `forgejo/main@5cdbcaff`).

Route: delegated, three read-only `gentle-ai-explore` runs (no manifests, no
edits, nothing pushed). This file keeps the raw evidence the plan document
(`## T1 findings` F1–F7) compresses, including the upstream URLs the plan
cannot carry inline.

## E1 — in-repo census: vehicle, namespace, storage, controller

- Vehicle doctrine: `docs/conventions/chart-vehicle.md:6-16` (vendor chart →
  native; no chart → bjw-s app-template; raw manifests only for the
  CronJob/static-route class), `docs/adr/113-chart-vehicle-default.md:13`,
  decided before storage/CNP/secret (`chart-vehicle.md:18`).
- app-template pin in-reuse:
  `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml:12,16,21`
  (`oci://ghcr.io/bjw-s-labs/helm/app-template`, tag `5.3.0`, digest sha256:0e13b145…).
- Envelope templates: `apps/qbittorrent/base/helm-release.yaml:1-17`,
  `apps/headplane/base/helm-release.yaml:1-18`.
- No servarr chart or Prowlarr image pin anywhere in-tree; `mirrors/configs/upstream.yaml:6`
  holds `charts: []`. Existing chart sources: `apps/linkding/base/repository-helm.yaml:8`,
  `apps/forgejo/base/repository-oci.yaml:8`, the three observability repos.
- No `media` namespace; 16 app namespaces only; `media` appears solely as the
  `app.kubernetes.io/part-of: media-stack` label value
  (`apps/qbittorrent/base/kustomization.yaml:19`, `apps/linkding/base/kustomization.yaml:26`).
  Creation precedent `apps/qbittorrent/base/namespace.yaml:1-27`; label contract
  `docs/guides/namespace-label-contract.md:24-27`; enrollment `apps/kustomization.yaml:23`.
- PSS levels in use: headplane `baseline` (`apps/headplane/base/namespace.yaml:8-11`),
  portfolio-site `restricted` (`:16-19`), qbittorrent `privileged` with a reason
  (`:17-23`). No convention doc fixes a level.
- Identity precedent 568: `apps/qbittorrent/base/helm-release.yaml:115-121`
  (`PUID`/`PGID`/`UMASK 002`), `:270-272` (runAsUser/fsGroup 568); doctrine
  `docs/guides/arr-stack-standards.md:13`.
- Storage: `infrastructure/crds/system/storage-classes/storage-classes.yaml:63-75`
  (`longhorn-strict-local`: replicas 1, Retain, WaitForFirstConsumer, ext4,
  strict-local); role `docs/guides/storage-management.md:24`; backup opt-in per
  app `docs/conventions/longhorn-recurring-jobs.md:20-26,66-70`; exemplar
  `apps/headplane/base/storage/recurring-jobs.yaml:28-52`; lane norms
  `docs/guides/storage-management.md:171-172`; sizing rule `:116-135`.
  Precendents: 1Gi (`apps/headplane/base/helm-release.yaml:96`,
  `apps/atuin/base/helm-release.yaml:101`, `apps/forgejo-runner/base/helm-release.yaml:281`),
  5Gi (headscale `apps/headscale/base/headscale-server.yaml:11`, grafana,
  qbittorrent `/config` `apps/qbittorrent/base/helm-release.yaml:229`).
- Controller/probes: `strategy: Recreate` for a single RWO PVC
  (`apps/qbittorrent/base/helm-release.yaml:27-31`); `extraSelectorLabels`
  ADR-085 A (`apps/headplane/base/helm-release.yaml:29-30`); probe idiom
  `custom: true` + real HTTP endpoint (`apps/headplane/base/helm-release.yaml:47-60`);
  `athanor.io/scrape-target: pod` + hardened pod defaults
  (`apps/qbittorrent/base/helm-release.yaml:258-263`).

### Defects recorded by E1

- `docs/guides/arr-stack-storage-strategy.md` (cited by the plan's S3/References)
  does not exist — ENOENT here and absent from `forgejo/main`.
- ADR-114 does not exist: `docs/adr/` stops at 113 (`docs/adr/INDEX.md:118-122`).
- `docs/guides/arr-stack-standards.md:7-14` is the only in-tree home for the
  media-storage verdicts; the single-`media`-ns decision has no home at all.

## E2 — in-repo census: secrets contract, CNP precedent, scrape labels

- KV path `k8s/<ns>/<app>` mount-relative; `secret/data/…` is API-level only
  (`docs/conventions/external-secrets-contract.md:31-43,105-125`). Entry fields
  `:46-60`; `responsibility` closed vocabulary `:44,67-79`; `<app>-<responsibility>`
  naming `:70-78`; payload-shape rules `:128-137`; generator vocabulary
  `:139-154`; rotation fields mandatory `:222-236`; bidirectional coverage /
  allowlist `:80-104`; converge semantics `:238-273`; audit + exit codes `:275-287,315-324`;
  ordered procedure `:333-340`.
- Manifest template: `apps/qbittorrent/base/security/external-secret.yaml:1-41`
  (`external-secrets.io/v1`, `refreshInterval: 1h`, `ClusterSecretStore openbao-store`,
  `creationPolicy: Owner`, per-key `data[]`). Labels come from the Kustomization
  (`apps/qbittorrent/base/kustomization.yaml:14-19`). `dataFrom.extract` is
  documented (`docs/guides/secret-worked-example.md:56-71`) but unused in `apps/`.
- Prowlarr's own credential: no download-client secret in this slice (S4/S6);
  qBittorrent's pair lives in its own record
  (`apps/qbittorrent/base/security/external-secret.yaml:32-41`).
- Default-deny: `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-global-zero-trust-baseline.yaml:2-20`;
  DNS inherited `…/ccnp-coredns.yaml:2-25`; never `:53` per workload
  (`.agents/skills/design-cilium-policy/SKILL.md:35-37`).
- `toFQDNs` precedents: `apps/ddns-updater/base/networkpolicy.yaml:33-42`,
  `apps/renovate/base/networkpolicy.yaml:50-68`, `apps/forgejo-runner/base/networking/cnp.yaml:57-76`.
  Entity egress precedent: `apps/qbittorrent/base/networking/cnp.yaml:30-42`
  (`toEntities: [world]` + 443).
- Scrape planes: namespace opt-in consumed by `ccnp-metrics-target-ingress`
  (`…/ccnp-infra-observability-baseline.yaml:150-180`); discovery via
  `athanor.io/scrape-target` matched by VMAgent selectors
  (`infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml:29-47`);
  doctrine `docs/guides/namespace-label-contract.md:27`.
- `check-values-subset.sh` GATE: `NEVER_TREE = ^\s*networkpolicies:`
  (`scripts/check-values-subset.sh:7-20,39,55`), doctrine
  `docs/conventions/app-template-values-subset.md:12,27`, rationale
  `odd/tasks/app-template-5x-migration.md:16,75`.
- Indexer/tracker domains: **nothing recorded** in `mirrors/`,
  `.agents/skills/torrent-plane/`, or the arr docs. Only tool URLs exist
  (`docs/research/qbitrr-jackett.md:21,23`).

## E3 — upstream primary sources (web)

- No first-party chart: `https://github.com/Prowlarr/Prowlarr` has no `charts/`
  or `Chart.yaml`; `https://raw.githubusercontent.com/Servarr/Wiki/master/prowlarr/installation.md`
  lists Windows/Linux/macOS/FreeBSD/Docker/reverse-proxy only;
  `https://prowlarr.com/helm-charts/` is a stub.
- Community charts are third-party: `https://artifacthub.io/packages/helm/media-servarr/prowlarr`
  (0.34.0), `https://artifacthub.io/packages/helm/bdclark-helm-charts/prowlarr`
  (0.3.6). `https://api.github.com/repos/k8s-at-home/charts` → `archived: true`
  (last push 2022-08-21). `https://api.github.com/repos/bjw-s-labs/helm-charts`
  → active, but only `app-template` + `library/common` (no per-app charts).
  bjw-s's own deployment of Prowlarr is app-template values:
  `https://github.com/bjw-s-labs/home-ops/blob/main/kubernetes/apps/downloads/prowlarr/app/helmrelease.yaml`.
- No official image: `https://raw.githubusercontent.com/Servarr/Wiki/master/prowlarr/installation/docker.md`
  names only `hotio` and `lscr.io/linuxserver`. Latest upstream release
  `v2.7.0.5723` (2026-10-27): `https://api.github.com/repos/Prowlarr/Prowlarr/releases/latest`.
  LSIO env `PUID`/`PGID`/`UMASK`, port 9696, `/config`:
  `https://docs.linuxserver.io/images/docker-prowlarr/`; hotio equivalent
  `https://hotio.dev/containers/prowlarr/`.
- Port/base URL: `https://raw.githubusercontent.com/Servarr/Wiki/master/prowlarr/settings.md`
  (9696, blank base URL); `DEFAULT_PORT = 9696` in
  `…/develop/src/NzbDrone.Core/Configuration/ConfigFileProvider.cs`.
- Keyless probe: `…/develop/src/Prowlarr.Http/Ping/PingController.cs` —
  `[AllowAnonymous] [HttpGet("/ping")]` → 200 `{"status":"OK"}`, 500 on
  DB/config failure. No root `/health`; `/api/v1/health` and
  `/api/v1/system/status` are keyed (`…/src/Prowlarr.Api.V1/openapi.json`).
- No Prometheus endpoint: `metrics` absent from `openapi.json`, no metrics
  controller in the `Prowlarr.Http` tree.
- Default egress hosts: `https://indexers.prowlarr.com` (definition list +
  package zip, on-disk fallback) — `…/src/NzbDrone.Core/IndexerVersions/IndexerDefinitionUpdateService.cs`;
  `https://prowlarr.servarr.com/v1/` and `https://releases.servarr.com/v1/` —
  `…/src/NzbDrone.Common/Cloud/ProwlarrCloudRequestBuilder.cs`. Definition source
  repo active: `https://api.github.com/repos/Prowlarr/Indexers`.
- API key is self-generated:
  `ApiKey => _authOptions.ApiKey ?? GetValue("ApiKey", GenerateApiKey())`
  (same `ConfigFileProvider.cs`) — options binding makes env seeding plausible
  but the exact env spelling is **unverified**; `appsettings.json` 404s on
  `develop`.

### Unknowns carried forward

1. Tracker/indexer egress list — needs the human (F6 open question).
2. API-key injection: env spelling unproven; adopt-and-preserve is the safe path.
3. Exact LSIO Prowlarr tag + digest — resolve from the registry at T4 authoring,
   never invented.
4. `image.digest` legality on app-template 5.3.0 is contradicted in-repo
   (`apps/qbittorrent/base/helm-release.yaml:46` pins it;
   `apps/headplane/base/helm-release.yaml:34-41` claims the schema rejects it) —
   settle with `helm template` in T4.
