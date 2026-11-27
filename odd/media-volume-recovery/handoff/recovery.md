# Handoff — recovery (T4, T5)

Phase: the change that reopened scheduling, 2026-11-13. Three reversible value patches and one scale back to the GitOps-declared count. **Nothing was deleted.**

## Applied, with rollback values

| Target | From | To | Rollback |
|---|---|---|---|
| Node `spec.disks[default-disk-…].storageReserved` | `260916992409` (243 GiB) | `43486165402` (≈40.5 GiB) | re-patch to `260916992409` |
| Setting `storage-minimal-available-percentage` | `25` | `10` | re-patch to `25` |
| Setting `storage-reserved-percentage-for-default-disk` | `30` | `5` | re-patch to `30` |
| `media` Deployments `qbittorrent`, `navidrome`, `slskd`, `soularr` | `replicas: 0` (hand-scaled) | `replicas: 1` (GitOps value) | `kubectl -n media scale deploy <name> --replicas=0` |

```sh
kubectl -n longhorn-system patch setting.longhorn.io storage-minimal-available-percentage --type merge -p '{"value":"10"}'
kubectl -n longhorn-system patch setting.longhorn.io storage-reserved-percentage-for-default-disk --type merge -p '{"value":"5"}'
kubectl -n longhorn-system patch nodes.longhorn.io athanor-node-01 --type json \
  -p '[{"op":"replace","path":"/spec/disks/default-disk-ad192bd47d0036e8/storageReserved","value":43486165402}]'
kubectl -n media scale deploy <name> --replicas=1     # x4, then flux reconcile helmrelease
```

## Why the scale was needed (T5)

The four Deployments had been hand-scaled to `0` (events at 19:57Z, `generation=2`, no annotation). Helm's `install` retried against an existing Deployment that could never become ready, so it timed out regardless of the volume being healthy: **storage alone would not have brought the pods back**. Restoring the desired count — not deleting the Deployments — is what let Helm converge.

## No destructive step

No PVC, no volume CR, no replica CR and no file under `/var/lib/longhorn` was touched. The only irreversible fact in this incident (the original volume's deletion) predates this session and is recorded in the plan's L8 as an open question for the humans.
