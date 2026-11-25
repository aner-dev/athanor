# Cluster-wide capacity inventory (snapshot)

> GENERATED — do not hand-edit. Regenerate with `./scripts/capacity-cluster-inventory.sh`
> (`--check` fails on drift, `--gate` enforces the caps). Source of truth is the
> manifests in the last column; fix numbers there, then re-run.
>
> Method: same as the VM-plane pilot (scripts/capacity-vm-inventory.sh) extended
> cluster-wide per odd/tasks/resource-management.md. Live scheduler truth is
> `kubectl describe node` Allocated; this doc is what git declares.

Node budget (docs/conventions/hardware-limits.md): **8000m CPU / 28Gi memory**
available for workloads (12 threads − 4 reserved; 32GB − 4GB reserved).
Absolute caps: total steady-state requests ≤ 7000m CPU / 24Gi memory.

| Workload/container | Replicas | Requests cpu / mem | Limits cpu / mem | Source manifest |
|--------------------|----------|--------------------|------------------|-----------------|
| forgejo/native [.spec.values.resources] | 1 | 200m / 256Mi | 1000m / 512Mi | apps/forgejo/base/helm-release.yaml |
| atuin/app | 1 | 10m / 64Mi | MISSING / 256Mi | apps/atuin/base/helm-release.yaml |
| otel-collector/native [.spec.values.resources] | 1 | 200m / 256Mi | 500m / 512Mi | apps/observability/otel-collector/base/helm-release.yaml |
| victoriatraces/native [.spec.values.server.resources] | 1 | 100m / 256Mi | MISSING / 1Gi | apps/observability/victoriatraces/base/helm-release.yaml |
| grafana/native [.spec.values.resources] | 1 | 100m / 256Mi | MISSING / 1Gi | apps/observability/grafana/base/helm-release.yaml |
| victorialogs/native [.spec.values.server.resources] | 1 | 50m / 512Mi | 1000m / 1024Mi | apps/observability/victorialogs/base/helm-release.yaml |
| ntfy/main | 1 | 10m / 64Mi | MISSING / 512Mi | apps/observability/ntfy/base/helm-release.yaml |
| nominatim/nominatim | 1 | 200m / 3Gi | 4 / 10Gi | apps/geocode/base/helm-release.yaml |
| nominatim/prepare-pgdata | 1 | 10m / 32Mi | 100m / 64Mi | apps/geocode/base/helm-release.yaml |
| homepage/homepage | 1 | 50m / 128Mi | 500m / 512Mi | apps/dashboard/homepage/base/helm-release.yaml |
| valhalla/valhalla | 1 | 500m / 1Gi | 4 / 8Gi | apps/routing/base/helm-release.yaml |
| renovate/renovate [CronJob] | 1 | 200m / 256Mi | 500m / 512Mi | apps/renovate/base/cronjob.yaml |
| main/main | 1 | 100m / 128Mi | 500m / 256Mi | apps/x402-facilitator/testnet/helm-release.yaml |
| x402-gost/x402-gost | 1 | 50m / 64Mi | 100m / 128Mi | apps/x402-facilitator/testnet/helm-release-gost.yaml |
| x402-facilitator-reconcile/reconcile [CronJob] | 1 | MISSING / MISSING | MISSING / MISSING | apps/x402-facilitator/testnet/reconciliation-cronjob.yaml |
| main/main | 1 | 100m / 128Mi | 500m / 256Mi | apps/x402-facilitator/base/helm-release.yaml |
| tiles/tiles | 1 | 50m / 64Mi | 250m / 256Mi | apps/tiles/base/helm-release.yaml |
| tiles-extract-argentina/planetiler [CronJob] | 1 | 500m / 2Gi | 4 / 6Gi | apps/tiles/base/extract/cronjob-argentina.yaml |
| main/main | 1 | 300m / 384Mi | 1000m / 768Mi | apps/forgejo-runner/base/helm-release.yaml |
| main/sampler | 1 | 10m / 32Mi | 100m / 64Mi | apps/forgejo-runner/base/helm-release.yaml |
| museum/museum | 1 | 200m / 256Mi | 500m / 512Mi | apps/ente/base/helm-release.yaml |
| authelia-in-cluster-issuer/nginx [Deployment] | 1 | 10m / 16Mi | MISSING / 64Mi | apps/authelia/base/networking/in-cluster-issuer/deployment.yaml |
| portfolio-site/app | 1 | 50m / 64Mi | 100m / 128Mi | apps/portfolio-site/base/helm-release.yaml |
| cloudflared/cloudflared [Deployment] | 1 | 50m / 64Mi | 100m / 128Mi | apps/portfolio-site/base/cloudflared-deployment.yaml |
| vaultwarden/vaultwarden | 1 | 200m / 256Mi | MISSING / 512Mi | apps/vaultwarden/base/helm-release.yaml |
| miniflux/miniflux | 1 | 200m / 256Mi | 500m / 512Mi | apps/miniflux/base/helm-release.yaml |
| miniflux-gost/miniflux-gost | 1 | 50m / 64Mi | 100m / 128Mi | apps/miniflux/base/helm-release-gost.yaml |
| haproxy/haproxy | 2 | 50m / 64Mi | 100m / 128Mi | apps/headscale/base/haproxy/helm-release.yaml |
| haproxy/build-pem | 2 | 10m / 16Mi | 50m / 32Mi | apps/headscale/base/haproxy/helm-release.yaml |
| radicale/radicale | 1 | 50m / 64Mi | 250m / 256Mi | apps/radicale/base/helm-release.yaml |
| photon/photon | 1 | 200m / 1Gi | 2 / 3Gi | apps/suggest/base/helm-release.yaml |
| photon/fetch-jar | 1 | MISSING / MISSING | MISSING / MISSING | apps/suggest/base/helm-release.yaml |
| personal-site/app | 1 | 50m / 64Mi | 100m / 128Mi | apps/personal-site/base/helm-release.yaml |
| headplane/app | 1 | 10m / 64Mi | MISSING / 256Mi | apps/headplane/base/helm-release.yaml |
| ddns-updater/ddns-updater [CronJob] | 1 | 50m / 64Mi | 100m / 128Mi | apps/ddns-updater/base/cronjob.yaml |
| komga/komga | 1 | 200m / 256Mi | 500m / 512Mi | apps/media/komga/base/helm-release.yaml |
| gost/gost | 1 | 50m / 64Mi | 100m / 128Mi | apps/media/gost/base/helm-release.yaml |
| transcribe/transcribe [CronJob] | 1 | 1000m / 1Gi | 4000m / 8Gi | apps/media/transcribe/base/cronjob.yaml |
| chaptarr/chaptarr | 1 | 500m / 512Mi | 1000m / 1024Mi | apps/media/chaptarr/base/helm-release.yaml |
| chaptarr/init-media-books | 1 | 10m / 32Mi | 100m / 64Mi | apps/media/chaptarr/base/helm-release.yaml |
| slskd/slskd | 1 | 100m / 256Mi | 1000m / 1Gi | apps/media/slskd/base/helm-release.yaml |
| slskd/init-data-dirs | 1 | 10m / 32Mi | 100m / 64Mi | apps/media/slskd/base/helm-release.yaml |
| navidrome/navidrome | 1 | 100m / 256Mi | 1000m / 1Gi | apps/media/navidrome/base/helm-release.yaml |
| navidrome-set-client-password/set-client-password [CronJob] | 1 | 50m / 64Mi | 200m / 256Mi | apps/media/navidrome/base/provisioning/cronjob-client-password.yaml |
| qui/qui | 1 | 100m / 256Mi | 1000m / 1Gi | apps/media/qui/base/helm-release.yaml |
| audiobookshelf/audiobookshelf | 1 | 100m / 256Mi | 1000m / 2Gi | apps/media/audiobookshelf/base/helm-release.yaml |
| lidarr/lidarr | 1 | 200m / 512Mi | 2000m / 2Gi | apps/media/lidarr/base/helm-release.yaml |
| lidarr/init-media-music | 1 | 10m / 32Mi | 100m / 64Mi | apps/media/lidarr/base/helm-release.yaml |
| qbittorrent/gluetun | 0 | 50m / 64Mi | 500m / 256Mi | apps/media/qbittorrent/base/helm-release.yaml |
| qbittorrent/qbittorrent | 0 | 200m / 256Mi | 1000m / 1024Mi | apps/media/qbittorrent/base/helm-release.yaml |
| qbittorrent/pf-update | 0 | 10m / 32Mi | 100m / 64Mi | apps/media/qbittorrent/base/helm-release.yaml |
| qbittorrent/init-data-dirs | 0 | 10m / 32Mi | 100m / 64Mi | apps/media/qbittorrent/base/helm-release.yaml |
| beets/beets [CronJob] | 1 | 100m / 256Mi | 1000m / 1Gi | apps/media/beets/base/cronjob.yaml |
| radarr/radarr | 1 | 200m / 512Mi | 2000m / 2Gi | apps/media/radarr/base/helm-release.yaml |
| radarr/init-media-movies | 1 | 10m / 32Mi | 100m / 64Mi | apps/media/radarr/base/helm-release.yaml |
| mylar3/mylar3 | 1 | 200m / 512Mi | 2000m / 2Gi | apps/media/mylar3/base/helm-release.yaml |
| mylar3/init-media-comics | 1 | 10m / 32Mi | 100m / 64Mi | apps/media/mylar3/base/helm-release.yaml |
| librarr/librarr | 1 | 200m / 256Mi | 1000m / 1024Mi | apps/media/librarr/base/helm-release.yaml |
| librarr/init-media-books | 1 | 10m / 32Mi | 100m / 64Mi | apps/media/librarr/base/helm-release.yaml |
| games-publish/games-publish [CronJob] | 1 | 100m / 128Mi | 1000m / 512Mi | apps/media/games/base/cronjob-publish.yaml |
| romm/romm | 1 | 300m / 512Mi | 1500m / 2Gi | apps/media/romm/base/helm-release.yaml |
| romm/wait-for-db | 1 | 10m / 16Mi | 50m / 32Mi | apps/media/romm/base/helm-release.yaml |
| db/mariadb | 1 | 100m / 256Mi | 500m / 768Mi | apps/media/romm/base/helm-release.yaml |
| prowlarr/prowlarr | 1 | 100m / 256Mi | 500m / 768Mi | apps/media/base/helm-release.yaml |
| bazarr/bazarr | 1 | 100m / 256Mi | 1000m / 1Gi | apps/media/bazarr/base/helm-release.yaml |
| jellyfin/jellyfin | 1 | 200m / 512Mi | 2000m / 2Gi | apps/media/jellyfin/base/helm-release.yaml |
| jellyfin/seed-system-xml | 1 | 10m / 32Mi | 100m / 64Mi | apps/media/jellyfin/base/helm-release.yaml |
| jellyfin/seed-sso-plugin | 1 | 10m / 32Mi | 100m / 64Mi | apps/media/jellyfin/base/helm-release.yaml |
| jellyfin-reconcile/reconcile [CronJob] | 1 | 50m / 64Mi | 200m / 192Mi | apps/media/jellyfin/base/provisioning/cronjob-reconcile.yaml |
| soularr/soularr | 1 | 50m / 128Mi | 500m / 512Mi | apps/media/soularr/base/helm-release.yaml |
| soularr/render-config | 1 | 10m / 32Mi | 100m / 64Mi | apps/media/soularr/base/helm-release.yaml |
| linkding/native [.spec.values.resources] | 1 | 100m / 128Mi | 500m / 512Mi | apps/linkding/base/helm-release.yaml |
| fqdn-egress-canary/canary [CronJob] | 1 | 10m / 16Mi | 100m / 64Mi | infrastructure/controllers/extended/observability/victoriametrics/base/observability/canary/cronjob.yaml |
| vm-backup-athanor/vmbackup [CronJob] | 1 | 100m / 128Mi | 500m / 512Mi | infrastructure/controllers/extended/observability/victoriametrics/base/storage/metrics-backup.yaml |
| node-exporter/native [.spec.values.resources] | 1 | 10m / 32Mi | 100m / 64Mi | infrastructure/controllers/extended/observability/node-exporter/base/helm-release.yaml |
| blackbox-exporter/native [.spec.values.resources] | 1 | 10m / 32Mi | 100m / 64Mi | infrastructure/controllers/extended/observability/blackbox-exporter/base/helm-release.yaml |
| kube-state-metrics/native [.spec.values.resources] | 1 | 100m / 128Mi | 500m / 512Mi | infrastructure/controllers/extended/observability/kube-state-metrics/base/helm-release.yaml |
| trust-manager-hr/native [.spec.values.resources] | 1 | 10m / 32Mi | 100m / 128Mi | infrastructure/controllers/extended/security/trust-manager/base/helm-release.yaml |
| cloudnative-pg/native [.spec.values.resources] | 1 | 100m / 200Mi | 500m / 500Mi | infrastructure/controllers/extended/storage/cloudnative-pg/base/helm-release.yaml |
| rustfs/native [.spec.values.resources] | 1 | 100m / 256Mi | 1000m / 1Gi | infrastructure/controllers/extended/storage/rustfs/base/helm-release.yaml |
| rustfs-bucket-bootstrap/aws-cli [Job] | 1 | MISSING / MISSING | MISSING / MISSING | infrastructure/controllers/extended/storage/rustfs/base/storage/job-bucket-bootstrap.yaml |
| velero/native [.spec.values.resources] | 1 | 500m / 512Mi | 1000m / 1Gi | infrastructure/controllers/extended/storage/velero/base/helm-release.yaml |
| blocky/main | 2 | 10m / 64Mi | MISSING / 512Mi | infrastructure/controllers/extended/networking/blocky/base/helm-release.yaml |
| flux-operator/native [.spec.values.resources] | 1 | 100m / 64Mi | 500m / 1Gi | infrastructure/controllers/core/system/flux-operator/base/helm-release.yaml |
| external-secrets/native [.spec.values.resources] | 1 | 10m / 32Mi | 100m / 64Mi | infrastructure/controllers/core/security/external-secrets/base/helm-release.yaml |
| payload-audit/audit [CronJob] | 1 | 10m / 32Mi | MISSING / 128Mi | infrastructure/controllers/core/security/external-secrets/base/audit/cronjob.yaml |
| cert-manager-hr/native [.spec.values.resources] | 1 | 10m / 32Mi | 100m / 128Mi | infrastructure/controllers/core/security/cert-manager/base/helm-release.yaml |
| openbao/native [.spec.values.server.resources] | 1 | 200m / 256Mi | 500m / 512Mi | infrastructure/controllers/core/security/openbao/base/helm-release.yaml |
| openbao-snapshot-backup/s3-uploader [CronJob] | 1 | MISSING / MISSING | MISSING / MISSING | infrastructure/controllers/core/security/openbao/base/storage/openbao-cronjob-scheduled-backup.yaml |
| openbao-transit/openbao [Deployment] | 1 | MISSING / MISSING | MISSING / MISSING | infrastructure/controllers/core/security/openbao/base/transit-deployment.yaml |
| snapshot-controller/snapshot-controller [Deployment] | 1 | MISSING / MISSING | MISSING / MISSING | infrastructure/controllers/core/storage/longhorn/base/snapshot-controller/snapshot-controller.yaml |
| arp-watchdog/arp-watchdog [CronJob] | 1 | 10m / 32Mi | 100m / 64Mi | infrastructure/controllers/core/networking/cilium/base/arp-watchdog-cronjob.yaml |
| cilium-hr/native [.spec.values.resources] | 1 | 100m / 512Mi | 4000m / 4Gi | infrastructure/controllers/core/networking/cilium/base/helm-release.yaml |

## Steady-state totals (CronJobs/Jobs excluded — scheduled only; DaemonSets in own bucket)

- Requests: **7500m CPU / 17288Mi (16.88Gi)**
- Limits: **46050m CPU / 64020Mi**
- Headroom vs workload budget: **500m CPU / 11384Mi** free
- Headroom vs absolute request caps: **-500m CPU / 7288Mi** free
- DaemonSets (node-agents, own section): **0m CPU / 0Mi**
- Scheduled (CronJob/Job, not steady-state): **2180m CPU / 4112Mi**

## Gate findings

Missing requests:
- apps/x402-facilitator/testnet/reconciliation-cronjob.yaml :: CronJob/x402-facilitator-reconcile/reconcile
- apps/suggest/base/helm-release.yaml :: HelmRelease/photon/initContainers/fetch-jar (replicas=1)
- infrastructure/controllers/extended/storage/rustfs/base/storage/job-bucket-bootstrap.yaml :: Job/rustfs-bucket-bootstrap/aws-cli
- infrastructure/controllers/core/security/openbao/base/storage/openbao-cronjob-scheduled-backup.yaml :: CronJob/openbao-snapshot-backup/s3-uploader
- infrastructure/controllers/core/security/openbao/base/transit-deployment.yaml :: Deployment/openbao-transit/openbao
- infrastructure/controllers/core/storage/longhorn/base/snapshot-controller/snapshot-controller.yaml :: Deployment/snapshot-controller/snapshot-controller

Tier without hardware-limits.md citation:
- apps/atuin/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/observability/victoriatraces/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/observability/grafana/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/observability/ntfy/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/dashboard/homepage/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/routing/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/x402-facilitator/testnet/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/x402-facilitator/testnet/helm-release-gost.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/x402-facilitator/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/tiles/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/ente/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/authelia/base/networking/in-cluster-issuer/deployment.yaml :: Deployment/authelia-in-cluster-issuer (declares requests, no hardware-limits.md citation)
- apps/miniflux/base/helm-release-gost.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/headscale/base/haproxy/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/radicale/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/suggest/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/headplane/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/media/slskd/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/media/navidrome/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/media/qui/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/media/audiobookshelf/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/media/lidarr/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/media/radarr/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/media/mylar3/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/media/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/media/bazarr/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/media/soularr/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- apps/linkding/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/extended/observability/node-exporter/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/extended/observability/blackbox-exporter/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/extended/observability/kube-state-metrics/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/extended/security/trust-manager/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/extended/storage/cloudnative-pg/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/extended/storage/rustfs/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/extended/storage/velero/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/extended/networking/blocky/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/core/system/flux-operator/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/core/security/external-secrets/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/core/security/cert-manager/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/core/security/openbao/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/core/security/openbao/base/transit-deployment.yaml :: Deployment/openbao-transit (declares requests, no hardware-limits.md citation)
- infrastructure/controllers/core/networking/cilium/base/helm-release.yaml :: HelmRelease (declares requests, no hardware-limits.md citation)
