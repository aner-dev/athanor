# Back up self-hosted Ente Photos — three pieces to decrypt, two planes to restore

**Decision:** a working Ente backend is Museum + Postgres + S3, so the backup is not one artifact: encrypted objects live in `athanor-vault` (ADR-047:16), Postgres base/WAL goes through Barman to `s3://athanor-backups/ente/` (ADR-047:15), and the Museum configuration travels with the deployment as GitOps refs (never values). Nothing is production-ready until a **restore drill** proves the DB point and the object generation line up. This is a WHAT reference; the executable HOW is `.agents/skills/ente-operator/SKILL.md`.

## Quick path

1. Confirm the backend trio: Museum, Postgres, S3 ([backup doc](https://ente.com/help/self-hosting/administration/backup)).
2. Keep encrypted blobs in `athanor-vault`, never in `athanor-media` (ADR-047:16 vs :17).
3. Point the CNPG `Cluster`'s Barman stanza at `s3://athanor-backups/ente/`, with ESO Secret refs only.
4. Capture the whole DB, the object-storage bucket, and the deployment's configuration inputs (here: the `ENTE_*` env contract plus the OpenBao secret refs, not a `museum.yaml` on disk).
5. Run the [restore-drill gate](#restore-drill-gate) and record it before calling the backup production-ready.

## Details

| Piece | What must be kept | House home | Source / evidence |
| :--- | :--- | :--- | :--- |
| Config | The deployment's config inputs: `ENTE_*` env in the HelmRelease + OpenBao key refs | GitOps record (refs, never values) | [Ente backup](https://ente.com/help/self-hosting/administration/backup); `apps/ente/base/helm-release.yaml` |
| Database | Whole DB; holds encrypted per-file and per-collection keys | CNPG `Cluster` `ente-db`, Barman → `athanor-backups/ente/` | ADR-047:15; `.agents/skills/storage/SKILL.md`; `apps/ente/base/storage/` |
| Objects | Whole object-storage bucket, encrypted | `athanor-vault` | ADR-047:16; **not** `athanor-media` (ADR-047:17) |
| User key | Master key derived from the user password, held client-side | User's password/recovery key; never on the server | [Ente architecture](https://ente.com/architecture) |
| Plain export | Optional desktop/CLI export, one-way | `~/Pictures/Ente` (CLI example) | [Export](https://ente.com/help/photos/features/backup-and-sync/export), [CLI](https://ente.com/help/cli/photos) |

## Why a backup is three things, not one

The official backup doc ([https://ente.com/help/self-hosting/administration/backup](https://ente.com/help/self-hosting/administration/backup)) defines a functional backend as Museum + Postgres + S3 and says to back up the configuration, the whole DB and the object-storage volumes. Decrypting a photo needs all three of:

1. the encrypted object data (S3 objects);
2. the encrypted file and collection keys from the DB;
3. the master key derived from that user's password (client side).

Lose any one and the bytes survive but the library does not open. Ente's own warning, quoted verbatim: “As the industry saying goes, a backup without a restore is no backup at all.”

The same doc recommends a plaintext export for newcomers and requires a full restore test, but gives **no detailed restore procedure** — the exact steps are *unknown* and must not be invented here. The house restore drill below is a gate, not a claimed upstream procedure.

## Key flow (why one password cannot open another library)

From [Ente architecture](https://ente.com/architecture): the client holds `masterKey`, the password-derived `keyEncryptionKey`, `collectionKey`, `fileKey`, `privateKey` and `recoveryKey`. The server holds encrypted master/private/recovery keys and plaintext `publicKey`; sharing wraps `collectionKey` with the recipient's `publicKey`. One user's password cannot unlock another user's library — **inference from this key flow, not a stated provider sentence**, with the exception of Legacy trusted contact, where a designated contact can recover access.

## House design decision: CNPG + Barman, RustFS buckets

- One CNPG `Cluster` per app, `instances: 1` on this single node ([CNPG reference](cloudnative-pg-reference.md)). The `initdb` → `recovery` pivot is an exclusive lifecycle choice: day zero uses `initdb`; a lost volume is recovered by pivoting the manifest to `recovery` and letting Flux reconcile.
- **Barman is the ONLY Postgres backup plane.** Do not add Velero per-DB backups or VolumeSnapshots as a second copy of the same bytes (`.agents/skills/storage/SKILL.md`; `docs/guides/storage-management.md`).
- The authored shape is `apps/ente/base/storage/cluster-postgresql.yaml`: `retentionPolicy: "30d"`, `destinationPath: "s3://athanor-backups/ente/"`, `endpointURL: "http://rustfs.rustfs.svc.cluster.local:9000"`, `s3Credentials` as ESO Secret/key refs only, and `ScheduledBackup` at 10:00.
- Storage class: `longhorn-strict-local` for both `storage` and `walStorage`. ADR-145 retires the dedicated `longhorn-postgres` class and makes `longhorn-strict-local` the single stateful class — an older note in this guide warned against replicating "drift" to that class; ADR-145 supersedes that warning, and no dedicated class is created for Ente.
- ADR-052 two-layer S3 boundary: namespace `athanor.io/s3-client: "true"` and pod label `athanor.io/requires-s3: "true"` (the latter via the chart's pod defaults / the operator's `inheritedMetadata.labels`). Governance labels come from Kustomize transformers only (ADR-045) — never duplicate them in the resource.
- Museum→S3 is **not** the ADR-052 direct path: the configured endpoint is a client-reachable name, so the traffic leaves for the internal gateway. Two lanes, two owners — see the operator skill.
- Cilium CNP changes go through the Gates in `.agents/skills/design-cilium-policy/SKILL.md`; exposure stays Tailnet-only (`docs/conventions/website-exposure.md`).

## Export path (not a backup substitute)

Ente desktop offers continuous, one-way incremental export ([export docs](https://ente.com/help/photos/features/backup-and-sync/export)); the web app cannot export. CLI example from [Ente CLI](https://ente.com/help/cli/photos): `ente photos export "$HOME/Pictures/Ente"`, with album filters, `metadata/` JSON, a `Trash/` directory, `--hardlinks` and `--adopt`. The CLI does **not** import or upload, so an export is an out-of-band plaintext copy, not a reversible restore path.

## Decision: `db.sslmode` = `require`

Recorded as a human decision (feature doc L11) and authored as `ENTE_DB_SSLMODE=require`. CNPG serves TLS by default, and libpq `require` encrypts without CA or MITM protection; there is no `sslrootcert` key anywhere in the repo, so no `certificates:` stanza was invented. Tightening to `verify-full` is a later decision that needs the CA material projected, not a config flip.

## Restore-drill gate

A DB PITR point must be consistent with the S3 object generation it references. No official Ente procedure and no repo procedure provides an atomic cross-plane restore — that is a **real gap**, marked unknown rather than assumed covered by Barman alone. Before declaring this backup production-ready:

1. pick a target timestamp and record the matching object generation;
2. restore the DB from Barman in an isolated namespace and verify file/collection key rows exist;
3. verify the `athanor-vault` object set at that generation is complete and reachable;
4. open a client with the owner's master key and prove a known photo decrypts;
5. write the procedure and its observed outputs down — an undocumented drill does not pass the gate.

The drill needs a named owner and date; both are human-owned and still open (feature doc T6).
The executable procedure, with the commands and the verdict table for each stage, is
[ente-restore-drill.md](ente-restore-drill.md).

## Checklist

- [ ] Backend trio confirmed: Museum + Postgres + S3.
- [ ] Config inputs (`ENTE_*` env + OpenBao refs), whole DB and object bucket are in the backup inventory.
- [ ] Blobs in `athanor-vault`; DB/WAL in `athanor-backups/ente/`; nothing in `athanor-media`.
- [ ] CNPG `Cluster` per app, one instance, `longhorn-strict-local` (ADR-145); Barman stanza present; `db.sslmode` recorded as `require`.
- [ ] ESO Secret refs only; no S3 key values in git; ADR-052 labels applied via SSOT; no duplicate labels.
- [ ] **Restore drill** documented and green, with DB point matched to S3 object generation, and a named owner.

## Next step

Use [ente-mobile-integration.md](ente-mobile-integration.md) for the Android client and [ente-multi-user-setup.md](ente-multi-user-setup.md) for per-person keys.
