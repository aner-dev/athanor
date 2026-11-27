# Vaultwarden storage and backup contract

The chart-managed PVC is declared in `../helm-release.yaml`
(`persistence.data`), not here: a second hand-written claim would either
collide with that claim or orphan a duplicate, and `helm.sh/resource-policy:
keep` is only meaningful on the Helm-rendered object (ADR-098). This file holds
the recovery contract that a bare PVC manifest cannot express.

## Canonical file set on `/data`

A usable Vaultwarden restore must contain all of these, written by the app into
`/data`:

- `db.sqlite3` — ciphers, folders, users, devices and settings;
- `db.sqlite3-wal` / `db.sqlite3-shm` — uncheckpointed WAL state. SQLite replays
  these on open. A copy that omits them can lose the newest writes;
- `attachments/` — encrypted attachment blobs;
- `config.json` — server configuration written at first boot;
- `rsa_key*` — the server's RSA keypair used by clients for key exchange. Losing
  it forces every client to re-enrol its symmetric key.

Nothing from this set belongs in git. The admin token is NOT part of it: that
material lives only in OpenBao and is projected by ESO.

## Longhorn lane (existing class jobs, no new per-app job)

The PVC is classed `irreplaceable`: losing it means reconstructing an
encrypted human vault that is nowhere else. The class jobs in
`infrastructure/controllers/core/storage/longhorn/base/storage/class-recurring-jobs.yaml`
already provide daily local snapshot (`0 3 * * *`, retain 7) and weekly S3
backup (`0 4 * * 0`, retain 4) to the cluster `defaultBackupStore`
(`s3://athanor-backups/longhorn`, ADR-047 bucket). A per-app
`vaultwarden-daily-snapshot` / `-weekly-backup` pair would duplicate that
retention and is deliberately absent (ADR-131 §2).

**Membership is not declarative.** The `recurring-job-group.longhorn.io/irreplaceable`
label on the PVC is documentation only — Longhorn does not copy PVC labels onto
`Volume` objects. After the first bind, a human resolves the live volume name
and applies one imperative label (ADR-131 §3), then verifies a real firing:

```sh
kubectl -n vaultwarden get pvc vaultwarden -o jsonpath='{.spec.volumeName}'
kubectl -n longhorn-system label volumes.longhorn.io <volume> \
  recurring-job-group.longhorn.io/irreplaceable=enabled
```

The claim name above is the rendered one at app-template 5.3.0 with
`fullnameOverride: vaultwarden` (verified by `helm template`); confirm again on
a chart bump. Do not hardcode a `pvc-<uuid>` across rebuilds.

## WAL-safe file-level copy (manual, when a portable artifact is needed)

A volume snapshot is crash-consistent, not a logical dump. For a portable copy,
use the headscale runbook mold (`headscale/README.md` §"WAL-safe copy"): run a
temporary pod with a `sqlite3` client on the PVC and use
`sqlite3 /data/db.sqlite3 ".backup '/tmp/db-backup.sqlite'"`, then add the other
canonical files and encrypt with the ADR-032 cold-storage age recipient before
uploading to `s3://athanor-backups/vaultwarden/`. Never `tar`/`cp` a live
WAL-mode database. No backup CronJob, S3 credential payload or dedicated
`vaultwarden/` prefix is authored in this slice: that would be a new lane and a
new contract entry, both outside this task's authorization.

## Restore drill (owed, not performed here)

1. Stop writes (scale the deployment to 0 with Flux suspend semantics in mind).
2. Restore the canonical file set from the class snapshot/backup into the same
   claim, preserving ownership `1000:1000`.
3. Start the pod, verify `/alive` on 8080, then verify a known vault item and
   the native admin login after a fresh session.
4. Record integrity `ok` and RTO in the ODD log. An untested backup is a wish
   (ADR-079 §4).
