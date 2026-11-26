# offsite-mirror — `athanor-backups` to Backblaze B2, nightly, dated prefixes

The first working offsite leg. One `batch/v1` CronJob copies the
`athanor-backups` bucket to the B2 bucket `athanor-offsite-backups` under a
dated prefix (`YYYY-MM-DD/`), through the repo's transport wrapper. It owns no
byte: it replicates the **output** of the backup plane and never becomes a
restore authority (T1) and never counts as a workload's backup coverage (§6 of
the transport standard).

| Question | Owner |
| --- | --- |
| T1–T12, blast radius, byte arithmetic | `docs/conventions/cloud-storage-transport.md` |
| Destination, region, key custody, N=7 | `docs/adr/154-backblaze-b2-as-offsite-destination.md` |
| Spec (S3 credential shape, S4 the job) | `odd/tasks/offsite-mirror.md` |
| Procedure | `.agents/skills/rclone-transport/SKILL.md` |
| What this README answers | why these manifests are raw, and what they deliberately do not do |

## Why raw manifests (ADR-113)

`# vehicle: raw` — the allowed raw class is "CronJob/static-route with a
recorded reason", and this is exactly that: one pod spec, no Service, no
route, no chart-managed object, and **no volume of any kind**. app-template
would add a HelmRelease and a second OCI digest pin for a workload the manifest
already describes completely.

## Why two images in one pod

`scripts/cloud-transport.sh` is **bash** (arrays, `${@:2}`), and the official
`rclone/rclone` image is Alpine with busybox ash only. So:

- `initContainers[seed-rclone]` — official `rclone/rclone`, pinned by digest,
  copies its statically linked binary into a shared emptyDir;
- `containers[mirror]` — official `bash:5.2`, pinned by digest, runs the
  wrapper from a ConfigMap generated out of `scripts/cloud-transport.sh`.

Both the enforcement point and the transport binary therefore come from a
pinned, official source, and no copy of the wrapper lives in this tree.

## What it must never do

- **Never `sync`.** The wrapper's allowlist refuses it (T11) and this is the
  reason the dated prefix exists: a mirror that matches the destination
  destroys the previous good copy first (T5).
- **Never delete.** The mirror key has `listFiles`, `readFiles`, `writeFiles`
  and **no** `deleteFiles` (ADR-154 d3); the pruner key that can delete never
  enters the cluster. Retention (N=7) is therefore **not implemented here** —
  it is a human run with the human-held pruner key.
- **Never accept a silent empty run.** `--error-on-no-transfer` (exit 9) and
  `--max-transfer` are injected; `backoffLimit: 1` leaves a persistent failure
  red instead of retrying forever.
- **Never carry a credential in git.** Both key pairs are projected by ESO
  from OpenBao (ADR-088) and arrive as `RCLONE_CONFIG_*` environment variables
  (T10): the B2 mirror pair (`k8s/offsite-mirror/offsite-mirror`) and the
  RustFS source pair (`k8s/rustfs/rustfs`, the payload the cluster already
  uses). The B2 mirror key has no `deleteFiles`; the RustFS pair is the
  server's own — see the least-privilege gap below.

## Preconditions before it can run (declared, not implied)

1. The payloads `k8s/offsite-mirror/offsite-mirror` (B2 mirror key pair,
   minted with `listFiles`/`readFiles`/`writeFiles` and **no** `deleteFiles`
   per ADR-154 d3) and `k8s/rustfs/rustfs` (the RustFS S3 key pair, already
   live for the OpenBao backup CronJob) exist in OpenBao. The first lands
   through `mise run contract:apply` with the proposal at
   `/tmp/offsite-mirror-contract-proposal.yaml`; the second needs no new
   ceremony. `external-secret.yaml` is in `resources:` now (ACTIVATED
   2026-11-26, kustomization.yaml).
2. `scripts/kustomization.yaml` exists and generates the
   `cloud-transport-script` ConfigMap (see the note in `kustomization.yaml`).
3. The app is listed in `apps/kustomization.yaml` — a merged `apps/<name>/`
   directory deploys nothing on its own.
4. The namespace carries `athanor.io/s3-client: "true"` and the pod carries
   `athanor.io/requires-s3: "true"`. Both halves are required: the pair is what
   `ccnp-rustfs-s3-access` (egress) and `ccnp-rustfs-s3-ingress-contract`
   (RustFS accepting a cluster client — its ingress is default-deny) select on.
   Without the pod half the run dies at the server, not at the policy.
5. `odd/tasks/offsite-mirror.md` S6 (the miniflux WAL defect) is diagnosed:
   mirroring 3.8 GB of WAL before it is understood exports the defect with a
   week of history. A test run against a small prefix is allowed before that.

## Why the RustFS data volume was abandoned

The first manifest mounted the `rustfs-data` PVC read-only and copied
`/data/athanor-backups` file-for-file. The first run (2026-11-26,
`offsite-mirror-first-run-c5cxt`) never scheduled:

```text
0/1 nodes are available: persistentvolumeclaim "rustfs-data" not found
```

**A PVC is namespaced.** `rustfs-data` belongs to namespace `rustfs`; a pod in
`offsite-mirror` can never mount it, and no flag or option makes it possible.
That alone was fatal.

The second error would have survived a fix to the first, and that is why the
design was replaced rather than repaired: `/data/athanor-backups` is RustFS's
**on-disk layout** — per-object data plus the server's own metadata sidecars —
so a dated prefix would have been a copy of a filesystem, not of a bucket. It
would only have been readable by putting it back into a RustFS data volume, and
it bypassed the object layer every producer and every restore path already
speaks.

The mirror now reads the same bytes through the **S3 API** (`rustfs` remote →
`http://rustfs.rustfs.svc.cluster.local:9000`, bucket `athanor-backups`) and
writes them to B2. No volume is involved, no cross-namespace claim is needed,
and the pod keeps a read-only root filesystem and a non-root UID.

## What a restore driver must know (and nothing else states)

A dated prefix holds **objects**, key for key, with their metadata: the
destination is what `rclone copy` produced from `athanor-backups`, not a copy of
any filesystem. Consequences:

- **A prefix is self-contained.** `<YYYY-MM-DD>/` is a complete snapshot of
  `athanor-backups` as of that run, so restoring one prefix restores the bucket
  as it was and no earlier prefix is needed to make it consistent.
- **A restore is an rclone copy back, never a `sync`** (T11; the wrapper
  refuses `sync` in code). Two destinations are valid, and the choice belongs
  to the restore plan:
  - **into a bucket** — `rclone copy
    athanor_b2:athanor-offsite-backups/<date>/ <target>:<bucket>/<restore-prefix>/`
    — the normal path, because RustFS then writes its own on-disk layout for
    those objects;
  - **into a fresh RustFS data volume**, only when the whole object store is
    being rebuilt offline — and even then the copy is by key
    (`s3://<bucket>/<key>`), not by writing files into a data directory.
  A restore needs a credential with `writeFiles` on the target bucket. The
  mirror key has no `deleteFiles` and the wrapper refuses the destructive verbs,
  so a restore is additive: it lands under a restore prefix and never
  overwrites the source prefix it came from.
- **Object keys are the contract.** Anything reading the mirror addresses
  `athanor-backups` keys (`s3://athanor-backups/ente/…`,
  `…/forgejo/…`, `…/openbao/…`), never files under a data directory.
- **The byte arithmetic is unchanged.** The payload measured inside RustFS
  (`backup-classes.md` §2 C1, ≈10.5 GiB) is the same set of bytes, now copied as
  objects, so `S × (N + 1)` still holds.

### Least-privilege gap (declared, not hidden)

The source reads with `k8s/rustfs/rustfs` — RustFS's own key pair, the one the
server boots with and the one the OpenBao backup CronJob already uses. It is
broader than a single-bucket reader needs. A bucket-scoped, read-only pair
would have to be minted and declared in `contracts/contract.yaml` (ADR-088),
which is outside this workload's edit surface; until then the mirror reads with
the server pair and its only credential-side protection is that rclone never
writes to that remote.

### A known first-run risk

B2 caps object names at 200 bytes and RustFS does not. A key longer than that
(possible under `miniflux/`, `velero/` or `longhorn/`) fails at the destination
during the first full run. It is recorded here so the first red run is
diagnosed from the key name instead of re-litigating the design.

## Freshness (T6) is not wired yet

A missing line is a failure, and today nothing reads this leg. The next slices
are the run record plus the alert that fires when no `copy` **and** rung-1
`check --one-way` succeeded within 7 days.
