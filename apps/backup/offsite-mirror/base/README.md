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
route, no chart-managed object, no PVC of its own (it borrows the existing
`rustfs-data` claim read-only). app-template would add a HelmRelease and a
second OCI digest pin for a workload the manifest already describes completely.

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
- **Never carry a credential in git.** The two B2 key halves are projected by
  ESO from OpenBao (ADR-088) and arrive as `RCLONE_CONFIG_*` environment
  variables (T10).

## Preconditions before it can run (declared, not implied)

1. The payload `k8s/offsite-mirror/offsite-mirror` exists in OpenBao — through
   `mise run contract:apply` with the proposal at
   `/tmp/offsite-mirror-contract-proposal.yaml`, then the ceremony with a
   **delete-less** mirror key. `external-secret.yaml` is commented out of
   `resources:` until then.
2. `scripts/kustomization.yaml` exists and generates the
   `cloud-transport-script` ConfigMap (see the note in `kustomization.yaml`).
3. The app is listed in `apps/kustomization.yaml` — a merged `apps/<name>/`
   directory deploys nothing on its own.

## What a restore driver must know (and nothing else states)

A dated prefix is a copy of **RustFS's on-disk layout, not a set of loose
objects**: the mirror copies `/data/athanor-backups` file-for-file, so a restore
reads that layout (per-object data plus RustFS's metadata sidecars) rather than
object keys over an S3 API, and it must be recovered into a RustFS data volume —
not uploaded object-by-object into a fresh bucket. The same layout is what the
repo measures payload with (`du -sh /data/athanor-backups/*`, backup-classes.md
§2 C1), which is why the arithmetic and the copy agree on ≈10.5 GiB.
4. `odd/tasks/offsite-mirror.md` S6 (the miniflux WAL defect) is diagnosed:
   mirroring 3.8 GB of WAL before it is understood exports the defect with a
   week of history. A test run against a small prefix is allowed before that.

## Freshness (T6) is not wired yet

A missing line is a failure, and today nothing reads this leg. The next slices
are the run record plus the alert that fires when no `copy` **and** rung-1
`check --one-way` succeeded within 7 days.
