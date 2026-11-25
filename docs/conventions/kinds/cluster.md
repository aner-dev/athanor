# `postgresql.cnpg.io/v1, Kind=Cluster`

Authority order (ADR-148 decision 6): the vendored schema wins on *shape*, a server-side dry-run wins on *behaviour*, the accepting ADR wins on *policy* — this file records policy only, and the fields live in `schemas/postgresql.cnpg.io/cluster_v1.json`.

## 1. Storage — one class name, both stanzas

`spec.storage.storageClass` and, where declared, `spec.walStorage.storageClass` are both `longhorn-strict-local` (ADR-145 decision 1). The retired `longhorn-postgres` was field-for-field identical (`docs/adr/145-one-strict-local-stateful-storage-class.md:21`), so the second name bought no behaviour — only a Velero skip rule that was never a real control (`docs/adr/145-one-strict-local-stateful-storage-class.md:30`).
`walStorage` exists so a WAL volume that fills or corrupts is not the data volume: the three sized Clusters declare it, and the atuin floor declares `storage` only (`apps/atuin/base/storage/cluster-postgresql.yaml:21-23`), matching the guide's floor stanza (`docs/guides/storage-management.md:242-245`). A second class name for WAL is forbidden; PVC classes are immutable, so a class change is a cutover, never an edit (ADR-145 decision 4).

## 2. Backup — the Barman stanza, always present

A `Cluster` with no `barmanObjectStore` does not merge (`docs/guides/storage-management.md:244-245`).

- `retentionPolicy` sits on `spec.backup`, **not** inside `barmanObjectStore`: CNPG moved it in 1.23 and the deployed operator (1.30.1) rejects the old position (`apps/linkding/base/storage/database-postgres.yaml:56-58`). `"30d"` in all four.
- `destinationPath` is `s3://athanor-backups/<app>/` — one bucket, one prefix per Cluster (ADR-047): `apps/forgejo/base/storage/database-postgres.yaml:83`; miniflux archives under `/converged/` (`apps/miniflux/base/storage/cluster-postgresql.yaml:30`).
- `endpointURL` is the in-cluster service, never a public name: `http://rustfs.rustfs.svc.cluster.local:9000` (`apps/forgejo/base/storage/database-postgres.yaml:84`).
- `s3Credentials` names a Secret **and the key inside it**. Floor spelling is `S3_ACCESS_KEY`/`S3_SECRET_KEY` (`docs/guides/storage-management.md:238-239`, `apps/linkding/base/storage/database-postgres.yaml:63-68`); the key is whatever the projected Secret carries, so miniflux's lowercase pair is legal (`apps/miniflux/base/storage/cluster-postgresql.yaml:35-38` ↔ `apps/miniflux/base/security/external-secret-backup.yaml:14-21`).
- Tuning is optional, the lane is not: `wal.compression: gzip`, `wal.maxParallel: 2` (`apps/forgejo/base/storage/database-postgres.yaml:92-94`).

WAL archiving alone is no restore point — base backups come from a sibling `ScheduledBackup` (`apps/linkding/base/storage/backup-pg.yaml:1-10`, `apps/miniflux/base/storage/backup-pg.yaml:1-10`). Those are the only two in the repo; forgejo and atuin carry the stanza with no schedule, which is measured drift.

## 3. Single-node shape

`instances: 1` everywhere (`apps/linkding/base/storage/database-postgres.yaml:9`, `apps/forgejo/base/storage/database-postgres.yaml:22`, `apps/miniflux/base/storage/cluster-postgresql.yaml:8`, `apps/atuin/base/storage/cluster-postgresql.yaml:7`), with `imageName` pinned to a `ghcr.io/cloudnative-pg/postgresql:16.x` tag, never floating (`apps/linkding/base/storage/database-postgres.yaml:8`).
Where PDB or anti-affinity is set, both are off and travel together — `enablePDB: false` plus `affinity.enablePodAntiAffinity: false` (`apps/forgejo/base/storage/database-postgres.yaml:51-54`, `apps/atuin/base/storage/cluster-postgresql.yaml:11,19`) — because a PDB blocks a drain on one node and anti-affinity cannot be satisfied by one node (the reason is in the manifest comments, `apps/forgejo/base/storage/database-postgres.yaml:50,52`). The schema default is `enablePDB: true`, so this is a deliberate override; linkding and miniflux declare neither field, which is divergence, not permission.

## 4. Identity labels the network baseline selects on

Two labels are not cosmetic: a clusterwide CCNP selects CNPG instance pods **by label**, so a Cluster that omits them is invisible to that policy.

- **`athanor.io/db-engine: "postgresql"`** — the selector key of `ccnp-cloudnative-pg-operator-infrastructure`, which owns instance status ingress, pod-to-pod replication and status (`infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-cloudnative-pg-operator-infrastructure.yaml:12,31`) and operator→instance egress (`:76`). The manifests say so in their own comments: *"Every Cluster must set this"* (`apps/linkding/base/storage/database-postgres.yaml:22-27`) and *"omitting it breaks reconcile"* (`apps/miniflux/base/storage/cluster-postgresql.yaml:48-50`).
- **`athanor.io/requires-s3: "true"`** — Barman archives from **these instance pods**, so the S3 lane needs the pod-level grant next to the namespace's `s3-client` (`apps/miniflux/base/storage/cluster-postgresql.yaml:51-53`, `apps/linkding/base/storage/database-postgres.yaml:28-32`).

**Measured drift (2026-11-25):** only `linkding` and `miniflux` declare both. `forgejo` (`apps/forgejo/base/storage/database-postgres.yaml:30-36`) and `atuin` (`apps/atuin/base/storage/cluster-postgresql.yaml:13-16`) declare **neither**, so the clusterwide baseline does not select their instance pods. They keep working because their own per-app lanes carry what they need — `forgejo`'s CNP is documented as defence in depth alongside that baseline — but nothing in the repo records *which* lane compensates, so the omission is invisible rather than decided. Treating this as closed would be a guess; the fix (add the labels, or record an exemption with its compensating lane) belongs to its own slice.

A related stale reference: `linkding`'s comment names the selector `ccnp-cnpg-instance-baseline`, while the policy file is `ccnp-cloudnative-pg-operator-infrastructure`. The rule is unchanged; the name in that comment is not the current one.

## 5. Velero exclusion — through `inheritedMetadata.labels`, nothing else

Barman owns Postgres bytes (ADR-052) and ADR-082 decision 1 forbids one byte in two lanes (`docs/adr/082-velero-kopia-backup-plane.md:34`); `backup-lanes.md` R1/R2 bind both the declared verdict and the *effectiveness* of the exclusion (`docs/conventions/backup-lanes.md:37-38`). The mechanism is one label the operator copies onto every subresource it creates:

```yaml
inheritedMetadata:
  labels:
    velero.io/exclude-from-backup: "true"
```

It must be `inheritedMetadata`, because the Kustomize label set does not reach operator-created subresources (`apps/forgejo/base/storage/database-postgres.yaml:26-29`) — which is why ADR-145 decision 2 replaced the class-name skip rule with this label (`docs/adr/145-one-strict-local-stateful-storage-class.md:30`). All four Clusters carry it (`apps/linkding/base/storage/database-postgres.yaml:14`, `apps/forgejo/base/storage/database-postgres.yaml:33`, `apps/miniflux/base/storage/cluster-postgresql.yaml:43`, `apps/atuin/base/storage/cluster-postgresql.yaml:16`). A pod annotation is not an exclusion: volume-level exclusion falls back to a snapshot (`docs/conventions/backup-lanes.md:89`).

## 6. Forbidden

1. A second StorageClass name, or a class change in place (ADR-145 decisions 1 and 4).
2. A `Cluster` with no `barmanObjectStore` (`docs/guides/storage-management.md:244-245`).
3. Velero per-DB coverage, or a `VolumeSnapshot` as the primary backup (`docs/guides/storage-management.md:189-195`).
4. Any second lane over the same bytes (ADR-082 decision 1; backup-lanes R2).
5. `retentionPolicy` nested inside `barmanObjectStore` — the live operator rejects it.

## 7. Where to check it

Shape: `scripts/validate-kubeconform.sh` against `schemas/postgresql.cnpg.io/cluster_v1.json`. Behaviour: `kubectl apply --dry-run=server -f <manifest>` — required, because `kubectl explain` lies on schemaless CRDs (ADR-148 decision 6). Policy: this file.

## 8. Precedents

| Precedent | Manifest | What it shows |
| --- | --- | --- |
| small DB with WAL | `apps/linkding/base/storage/database-postgres.yaml:8-68` | 5Gi + 3Gi WAL, uppercase S3 keys, `retentionPolicy` on `backup` |
| large DB with WAL | `apps/forgejo/base/storage/database-postgres.yaml:22-94` | 60Gi + 20Gi WAL, WAL tuning, PDB and anti-affinity off |
| minimal floor | `apps/atuin/base/storage/cluster-postgresql.yaml:1-53` | 2Gi, no `walStorage`, Barman stanza only |

Linkding is a shape precedent only: its `ExternalSecret` is commented out (`apps/linkding/base/security/external-secret.yaml:1-31`), so its credential names are unverified live.

## References

- [ADR-145](../../adr/145-one-strict-local-stateful-storage-class.md) — one strict-local class and the `inheritedMetadata` exclusion; [ADR-148](../../adr/148-three-homes-for-crd-knowledge.md) — authority order
- [ADR-052](../../adr/052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md), [ADR-082](../../adr/082-velero-kopia-backup-plane.md), [ADR-047](../../adr/047-rustfs-s3-buckets-naming-convention.md)
- `docs/conventions/backup-lanes.md` — R1/R2 and the volume-exclusion trap; `docs/guides/storage-management.md` §5.2, §5.5, §5.8
- [kinds/README.md](README.md) — coverage inventory; `schemas/postgresql.cnpg.io/cluster_v1.json` — field truth
