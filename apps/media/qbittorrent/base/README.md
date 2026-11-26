# qBittorrent torrent plane — gluetun + qBit (arr-stack L1)

Workload: `qbittorrent` in namespace `media`, deployed as an app-template
HelmRelease with three containers: `gluetun` (VPN kill-switch), `qbittorrent`
(the client) and `pf-update` (port-forward handoff sidecar). Plan and evidence:
`odd/tasks/qbittorrent-server.md` + `odd/tasks/qbittorrent-post-vpn.md`.

## Why it lives in `media` and not in its own namespace

L0.5 (one family namespace) plus ADR-114 (one `/data` PVC): a claim cannot be
mounted cross-namespace and *arr imports need hardlinks on the same
filesystem, so the writer and the readers must share the namespace. qBit was
built before that decision in `qbittorrent`; this directory is the migration.

Two consequences worth knowing before reading the manifests:

- **PSS is `privileged` for the whole namespace** (ADR-117, capability-class
  privileged). gluetun needs `NET_ADMIN` plus a root uid and a writable rootfs
  for its netfilter rule set; PSS levels are namespace-wide, so one container's
  cap add sets the level for every pod in `media`. gluetun itself stays scoped:
  `drop: [ALL]` + only `NET_ADMIN`, no `privileged: true`, no hostPath, no
  hostNetwork. The substitute guardrail is a pre-merge CI gate over
  `apps/media/`, never a runtime policy engine.
- **This base is wired from `apps/media/production/kustomization.yaml`**, not
  from `apps/media/base` (that base pins the `prowlarr` app label).

## Access

**No HTTPRoute.** qBit is Tailnet-only by decision (S4):

```sh
kubectl -n media port-forward svc/qbittorrent 8080:8080
```

Health is `GET /` on the WebUI port (HTTP 401 challenge maps to "alive").

## Observability

No `/metrics` endpoint exists (qBit has no Prometheus surface). This workload is
`replicas: 0` (frozen pre-VPN) and its Service carries **no** `athanor.io/probe:
blackbox` label: the label was retired 2026-11-26 because it made the
cluster-wide discovery probes publish two `probe_success = 0` series for a
Service with no endpoints. The pod keeps `athanor.io/scrape-target: pod`, the
destination half of the probe path, admitted by `ccnp-metrics-target-ingress`
only because the `media` namespace carries `athanor.io/metrics-scrape: "true"`.
Re-adding the Service label is a serving-pod change, not a labelling one.

## Storage and backup

- `/config` — chart-managed 5Gi PVC on `longhorn-strict-local`, `keep` across
  `helm uninstall`, group `qbittorrent`.
- `/data` — `existingClaim: qbittorrent-data`, 60Gi on `longhorn-media-retain`
  (replica 1, xfs, Retain, expansion allowed), mounted **once** at `/data`
  with plain subdirs (`torrents/incomplete`, `torrents/complete`, `media`).
  Three subPath mounts would return `EXDEV` on `link(2)` and defeat the
  hardlinks *arr imports rely on (D2, live-proven post-#374).
- Backup lane: RecurringJobs `qbittorrent-daily-snapshot` (retain 7) +
  `qbittorrent-weekly-backup` (retain 4) in `longhorn-system`, group
  `qbittorrent` — never `default`.

## Secrets

`ExternalSecret qbittorrent-secrets` (names/refs only, no material). The store
path keeps its pre-migration spelling `k8s/qbittorrent/qbittorrent`: OpenBao
paths are logical labels, and renaming them requires a contract edit plus
`bao:converge` + `bao:audit --live` by the human. The consistent end state
`k8s/media/qbittorrent` is recorded as a human step in the ODD task.

## Migration state

Authored, not applied. The namespace move cannot be done by Flux alone: a PVC
namespace is immutable and the 60Gi PV is Retain-reclaimed, so the cutover is
PV `claimRef` surgery run by the human (runbook in
`odd/tasks/qbittorrent-post-vpn.md`).
