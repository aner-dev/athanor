# Kopia: the engine under Velero, and the product beside it

Answers one question with two halves: what Kopia is mechanically, and where it
sits in the hierarchy relative to Velero. Sources are upstream docs and the
Velero source pinned by the running release; live claims were measured on
`athanor` on 2026-11-25. The decision that falls out of this (single writer per
repository) is ADR-147; the binding per-deployment rules are
`docs/conventions/backup-lanes.md`.

Versions that matter: Velero 1.14 (2024-06-18) which pins
`github.com/kopia/kopia v0.16.0` through a **fork**, `github.com/project-velero/kopia`
(pseudo-version `v0.0.0-20240417031915`); upstream Kopia is at 0.22.x.

## 1. Four storage layers

Kopia is a backup engine built from four stacked layers over plain blob storage
(<https://kopia.io/docs/advanced/architecture/>):

| Layer | What it is |
| --- | --- |
| **BLOB** | Any backend implementing the Go `blob.Storage` API: S3, GCS, filesystem, SFTP, WebDAV, rclone. This is why "RustFS" needs no Kopia-specific support — S3 compatibility is enough |
| **CABS** | *Content-addressable block storage*. Blocks up to ~20 MB; the **block ID is a cryptographic hash of the content**, so identical bytes collapse into one block automatically. Blocks are encrypted, then packed into 20-40 MB pack blobs with random names; an index maps block ID → pack, offset, length |
| **CAOS** | Arbitrary-size objects. Large objects become indirect JSON that links blocks; directory listings are their own object type |
| **LAMS** | Small JSON **manifests** (snapshots, retention policies, usernames) addressed by `key=value` labels |

Blob prefix conventions in the repository: `p` data packs, `q` metadata packs,
`x` indices, `k` directory listings, `I` indirect objects.

The economic consequence is the reason this plane exists: **a repeat snapshot
costs only the bytes that changed.** The measured proof on this cluster was a
`PodVolumeBackup` of 65 536 bytes for a 1 GiB PVC whose sqlite database had
changed by exactly one page — not a copy of the volume.

## 2. Encryption, and who holds the key

Envelope scheme: passphrase → `scrypt` → key material that decrypts the
repository format blob; the blob records `tool`, `buildVersion`, `keyAlgo` and a
`uniqueID`. Supported algorithms are `AES256-GCM-HMAC-SHA256` and
`CHACHA20-POLY1305-HMAC-SHA256`
(<https://kopia.io/docs/advanced/encryption/>).

The design statement matters more than the algorithm: *"All Repository features
are implemented client-side, without any need for a custom server, thus
**encryption keys never leave the client**"* (<https://github.com/kopia/repo>).
Everything — dedup, compression, encryption, indexing — happens where the client
runs. The object store only ever sees opaque packs.

Consequence for us: RustFS holding `athanor-backups` cannot read our backups, and
neither can anyone who steals the disk — but equally, **whoever holds the
passphrase plus a client can delete them**, and the key is resident in whatever
process acts as a client. That is the fact behind the UI rejection in ADR-147.

## 3. Two modes

- **CLI** — a direct client of the storage backend, read-write.
- **Repository server** (`kopia server start`) — proxies storage so other clients
  only need `user@hostname` + password, with per-user **ACLs** (`READ` / `APPEND` /
  `FULL` over `snapshot` / `policy` / `user` / `acl` labels). Low-level verbs such
  as `repo status` refuse to run over a server connection
  (<https://kopia.io/docs/repository-server/>).

**Does Kopia ship a UI?** Yes — first-party — but it is a *property of the server
mode*, not a separate application: `kopia server start` serves it by default
(`--ui` default `true`), fronted by HTTP basic auth (`--server-username` default
`kopia`, `--server-password`) plus the repository-server user accounts above. The
assets live in the `kopia/htmlui` Go module and are compiled into the server
binary (<https://kopia.io/docs/reference/command-line/common/server-start/>,
<https://github.com/kopia/htmlui>). Two things upstream makes explicit and easy to
miss:

- **It is not read-only.** `--readonly` defaults to `false`; the flag's own
  description is *"Make repository read-only to avoid accidental changes"*.
- Serving it unauthenticated on a network is gated behind a flag whose name
  (`--allow-extremely-dangerous-unauthenticated-server-on-the-network`) is the
  documentation.

There is also a desktop KopiaUI application and a third-party web UI
(`joachimdalen/kopia-alternate-ui`), which is not a client of the repository — it
is a front-end over **one `kopia server` instance per repository**, so it inherits
every property above and adds one credential store of its own. Evaluated in
`backup-plane-extension-roi.md`.

## 4. How Velero composes it

Velero does **not** run Kopia as a sidecar binary. It integrates Kopia as Go
modules — the *Kopia uploader* and the *Kopia repository*
(<https://velero.io/docs/v1.14/file-system-backup/>) — and the `go.mod` of
v1.14.0 confirms the fork:

```
github.com/kopia/kopia v0.16.0
replace github.com/kopia/kopia => github.com/project-velero/kopia v0.0.0-20240417031915-e07d5b7de567
```

The `node-agent` DaemonSet hosts the file-system-backup modules (it still carries
restic for legacy reads alongside the Kopia uploader and repository). The CSI path
uses the same stack: the built-in data mover reads snapshot data with the Kopia
uploader and writes it to the repository, driven by `DataUpload`/`DataDownload`
CRs reconciled in that same DaemonSet
(<https://velero.io/docs/v1.14/csi-snapshot-data-movement/>).

Repository layout, measured live rather than recalled: **one Kopia repository per
namespace.** `kubectl get backuprepository -n velero` on 2026-11-25 returned
`headplane-default-kopia-knk6d` and `headscale-system-default-kopia-vfngs`, both
`Ready`, each carrying its own `volumeNamespace`, under the single
BackupStorageLocation prefix `velero` (`default`, `Available`). So the *prefix* is
shared and the *repositories* are not — the earlier phrasing "single shared
prefix" in the storage guide describes the BSL, not the repository count.

Maintenance follows the same split: since 1.14, Velero runs repository maintenance
as a per-repository Kubernetes Job (Kopia default cadence is hourly, keeping the
last three job objects), and space is only reclaimed by a **full** maintenance
cycle — so a plane whose maintenance Jobs fail silently degrades without failing
loudly (<https://velero.io/docs/v1.14/repository-maintenance/>).

## 5. The hierarchy answer

**Both, in two different planes — and conflating them is what makes the question
hard.**

| Plane | Relationship |
| --- | --- |
| Product | **Siblings.** Kopia is an independent product with its own CLI, its own server, its own release cadence and its own repository format. It runs perfectly well with no Velero anywhere near it — which is exactly what ADR-111 decided for the host-level lane |
| Composition | **Kopia is the lower layer.** When Velero uses it, Velero embeds it as a library and drives it from the node-agent; each `PodVolumeBackup` is a unit of Kopia work |

The analogy that holds is **Kubernetes : containerd**, not *product : feature*.
Velero is the DR **orchestrator**: it decides *what* is backed up, *when*, in
*what order*, *where* it goes, and how the object graph is rebuilt (namespace
remapping, pre/post hooks, TTL as a CR). Kopia is the **engine**: it decides how
bytes are chunked, deduplicated, compressed, encrypted and versioned.

Neither can replace the other:

| Kopia does not | Velero does not |
| --- | --- |
| See namespaces, Deployments, Secrets, PVCs | Deduplicate, compress or encrypt anything itself — it delegates |
| Order a restore or remap namespaces | Own a repository format or a maintenance cycle |
| Run pre/post application-consistency hooks | Manage retention policies at file level |
| Turn a schedule into a Kubernetes object | Serve a UI over the repository (no UI at all) |

**Why the distinction is load-bearing, not pedantic:** if Kopia were merely a
Velero plugin, "backend swap" would be an internal Velero concern. Because it is
an independent product with a repository format and a compatibility promise, its
**version** becomes a durability constraint on our recovery path — which is what
§7 is about.

## 6. The vocabulary trap: two different "snapshots"

This cluster has both, and they share only a word:

| | Longhorn snapshot | Kopia snapshot |
| --- | --- | --- |
| What it copies | Blocks of a volume, copy-on-write | A filesystem tree, chunked and deduplicated |
| Where it lives | The same volume on the same NVMe | A repository in object storage |
| Restore speed | Seconds (block-level) | Minutes (tree + chunks) |
| Survives disk or host loss | No | Only if the object store is genuinely off the failure domain — see `backup-lanes.md` R3 |
| Correct name here | **rollback** | **backup** |

Most of the confusion this repo accumulated about "who owns the backup" comes from
using one word for two mechanisms with different failure domains. Rule R3 in
`docs/conventions/backup-lanes.md` exists to keep them named apart.

## 7. The version-skew constraint that follows

Kopia's compatibility promise (<https://kopia.io/docs/advanced/compatibility/>):

- a version can read snapshots created by current and **at least one previous**
  version (for `v0.x`, the previous *minor*);
- it **refuses to mutate** repositories it is not designed to handle safely;
- it **never upgrades a repository format** without explicit human action.

Velero 1.14 writes with a **2024 fork of 0.16.0**. Upstream today is 0.22.x. Any
additional Kopia process we add — a UI, a server, an ad-hoc restore client —
either runs a 2024 binary pinned to the fork's behaviour, or accepts a six-minor
skew against the repository that holds our disaster-recovery data. The repository
itself records which features a client must have and will refuse to open if they
are missing (`repo/open.go`), which turns a careless upgrade into an outage of the
recovery path rather than a warning at startup.

That is a constraint, not a verdict — the verdict is ADR-147.

## References

- Kopia architecture: <https://kopia.io/docs/advanced/architecture/>
- Kopia encryption: <https://kopia.io/docs/advanced/encryption/>
- Repository server + ACLs: <https://kopia.io/docs/repository-server/>
- Server flags (`--ui`, `--readonly`, auth): <https://kopia.io/docs/reference/command-line/common/server-start/>
- Compatibility promise: <https://kopia.io/docs/advanced/compatibility/>
- Maintenance and the owner lock: <https://kopia.io/docs/advanced/maintenance/>
- `kopia/htmlui`: <https://github.com/kopia/htmlui>
- Velero file-system backup: <https://velero.io/docs/v1.14/file-system-backup/>
- Velero CSI data movement: <https://velero.io/docs/v1.14/csi-snapshot-data-movement/>
- Velero repository maintenance: <https://velero.io/docs/v1.14/repository-maintenance/>
- Velero 1.14 `go.mod` (the fork pin): <https://raw.githubusercontent.com/velero-io/velero/v1.14.0/go.mod>
- Measured live 2026-11-25: `BackupRepository` × 2 (`Ready`), `BackupStorageLocation/default` `Available`, prefix `velero`
