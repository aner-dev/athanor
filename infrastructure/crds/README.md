# Vendored CRDs — GitOps owns the custom resource definitions

The CRDs in this directory are **applied from Git by Flux**, not by the operators
or Helm charts that consume them. Every controller in this cluster is installed
with CRD upgrades disabled (`upgradeCRDs: false` for Velero, the default for
app-template releases with vendor charts), so the definition of a kind changes
here or it does not change at all.

That split exists for one reason: a CRD is cluster-scoped, destructive to update,
and invisible in a Helm diff. Letting a chart carry it means an apply can delete a
version while objects of that version still exist.

## What lives here

| Directory | Contents | Who needs it |
| --- | --- | --- |
| `velero/` | 13 `velero.io` CRDs (`Backup`, `Schedule`, `Restore`, `PodVolumeBackup`, `PodVolumeRestore`, `BackupRepository`, `BackupStorageLocation`, `VolumeSnapshotLocation`, `DataUpload`, `DataDownload`, `DeleteBackupRequest`, `DownloadRequest`, `ServerStatusRequest`) | Velero server + node-agent; the backup plane is unusable without them |
| `external-snapshotter/` | 6 `snapshot.storage.k8s.io` CRDs, including the `VolumeGroupSnapshot` family | the CSI snapshot lane and Longhorn `VolumeSnapshotClass` |
| `gateway-api/` | the upstream `gateway.networking.k8s.io` bundle in one file | Gateway/HTTPRoute objects rendered by Cilium |
| `flux-operator/` | the Flux Operator bundle (`FluxInstance`, `FluxReport`, `ResourceSet`, …) | the Flux control plane bootstrapped from `clusters/` |
| `system/` | not CRDs: `PriorityClass` objects, the `kube-system` namespace, `StorageClass` definitions | cluster bootstrap |

`kustomization.yaml` at this level is the single entry point Flux reconciles; it
lists the four vendored bundles plus the three `system/` paths. A new vendored
bundle is added here and nowhere else.

## Rules

- **Never hand-edit a vendored CRD body.** These files are upstream release
  artefacts. An edit that is not in upstream is a merge conflict on the next bump
  and a lie about provenance.
- **Bump the whole bundle, never one file.** A CRD set is versioned together;
  mixing files from two releases produces a schema the operator does not expect.
- **A new API version needs a schema, not only a CRD.** `schemas/<group>/<kind>_<version>.json`
  is what `scripts/validate-kubeconform.sh` validates rendered manifests against,
  and `scripts/check-schema-coverage.sh` fails on a rendered kind with no vendored
  schema. Adding the CRD without the schema makes the next render of that kind
  either silent or red — pick deliberately (ADR-148).
- **Do not let an operator upgrade CRDs.** If a chart offers it, leave it off and
  say why in the release manifest; a chart-driven CRD upgrade is an unversioned,
  unreviewed, cluster-scoped write.

## Bump procedure

1. Take the CRD manifest(s) from the upstream release that matches the operator
   image you are about to run — not from `main`.
2. Replace the file(s) inside the bundle directory; keep `kustomization.yaml` in
   sync if file names changed.
3. Add or refresh the matching `schemas/<group>/…json` entries.
4. Validate: `scripts/validate-kubeconform.sh` (L3, uses the vendored schemas),
   `scripts/check-schema-coverage.sh` (every rendered kind has a schema), and
   `scripts/validate-kustomize.sh` (L2).
5. Apply through Flux only after `kubectl apply --dry-run=server` on the CRD
   passes in a throwaway cluster or the disposable k3d lane — a CRD bump is the
   class of change where a schema removal deletes data.

## References

- `docs/adr/148-three-homes-for-crd-knowledge.md` — where CRD knowledge lives (this tree holds manifests; `schemas/` holds field truth; `docs/conventions/kinds/` holds our opinion)
- `docs/conventions/backup-lanes.md` — the plane the `velero/` bundle serves
- `docs/guides/storage-management.md` §5.4 — the two `VolumeSnapshotClass` objects the snapshot CRDs make possible
- `scripts/validate-kubeconform.sh`, `scripts/check-schema-coverage.sh`, `scripts/vendor-crd-schemas.sh`
