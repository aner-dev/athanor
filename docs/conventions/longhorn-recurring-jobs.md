# Longhorn RecurringJobs Standard

Normative procedure for automated volume protection. Authority: ADR-079 §4
(Retain + recurring snapshots govern disaster recovery; a snapshot alone does
not replace a tested restore), ADR-047 (bucket taxonomy), the Longhorn README
(`VolumeSnapshot` vs `Backup` vs `RecurringJob` model). First implementation:
headscale T2 (`apps/headscale/storage/`, `odd/tasks/headscale-access.md` L7).

## Decision tree: which mechanism

| Need | Mechanism | Notes |
|------|-----------|-------|
| On-demand / pre-upgrade local snapshot | Standard `VolumeSnapshot`, `type: snap` | Fast, NVMe-local, no Git object per snapshot |
| On-demand manual offsite copy | Standard `VolumeSnapshot`, `type: bak` | Incremental blocks to S3; deleting the VS prunes S3 blocks (`deletionPolicy: Delete`) |
| Automated schedule + retention | Longhorn `RecurringJob` (this doc) | Cron + retain, no per-fire manifests in Git |
| Hot-file truth (SQLite in WAL mode) | File-level `sqlite3 .backup` + age + S3 | Never `tar`/`cp` the live file; complements volume snapshots, never replaced by them |

## Naming, groups, schedule norms

- Jobs are named `<app>-daily-snapshot` and `<app>-weekly-backup`.
- Every app gets its **own group** `<app>` (`spec.groups: [<app>]`).
  **Never put jobs in the `default` group**: every live volume already carries
  `recurring-job-group.longhorn.io/default=enabled`, so a `default`-group job
  snapshots the whole fleet (dozens of volumes × retain on NVMe). Verified
  2026-10-28: zero RecurringJobs exist, the `default` stamp is inert — keep it
  that way.
- Norms (deviate with a reason in the ODD log): daily snapshot `0 3 * * *`
  retain 7; weekly S3 backup `0 4 * * 0` retain 4; `concurrency: 1`.
- `task: backup` snapshots first, then ships incremental blocks to the
  cluster `defaultBackupStore` (`s3://athanor-backups/longhorn`, no per-job
  S3 wiring). `task: snapshot` stays local.

## Spec + placement contract

- `apiVersion: longhorn.io/v1beta1`… `longhorn.io/v1beta2`, `spec.name` ==
  `metadata.name` (required fields: `name`, `groups`, `task`, `cron`,
  `retain`, `concurrency`).
- Jobs **must** land in `longhorn-system` (Longhorn ignores other namespaces).
- **Pin-escape rule (live-proven 2026-10-28):** a Kustomization with a
  `namespace:` pin rewrites explicit namespaces build-wide — a
  `longhorn-system` RecurringJob under such a base renders as the app
  namespace and silently never fires. Own these jobs in a **separate pin-free
  overlay** wired from `production/` next to `../base` (precedent for
  cross-namespace app objects: forgejo/linkding own `flux-system` objects).
  Verify placement by effect: `kustomize build <overlay>` must show
  `namespace: longhorn-system` on the jobs and the app namespace untouched.

## Wiring: how a volume joins a group (in order)

1. **A PVC label or annotation does NOT enroll the volume — measured, 2026-11-13.**
   This step used to say "PVC annotation, when you author the PVC. Preferred,
   fully declarative", and the whole fleet was built on it. It is false on this
   cluster: a 1 GiB probe PVC carrying
   `recurring-job-group.longhorn.io/slskd: enabled` as an **annotation**
   provisioned a volume whose only group label was `default` — identical to the
   **label** form every app in this repo writes. Every volume in
   `longhorn-system` therefore sits in `default`, and **no RecurringJob targets
   `default`**, so the per-app jobs have no members and the declaration protects
   nothing. Keep the PVC entry as documentation of intent if you like, but never
   read it as coverage; the membership that fires is step 2, applied to the
   volume. Fleet census and repair: `odd/tasks/longhorn-recurring-job-membership.md`.
2. **Operator-created PVC (no annotation surface — verify with
   `kubectl explain <cr>.spec.<pvc-block>`): exactly ONE imperative label on
   the live Volume CR**, same key pattern the provisioner stamps:
   ```bash
   kubectl label volumes.longhorn.io <volume> -n longhorn-system \
     recurring-job-group.longhorn.io/<app>=enabled
   ```
   Rules: resolve `<volume>` live (`kubectl get pvc <claim> -n <ns>` →
   `.spec.volumeName`; volume names are `pvc-<uuid>` and change on
   reprovision — **re-resolve, never hardcode across rebuilds**); record the
   command + volume + date in the ODD task log and the app README runbook;
   verify a firing afterwards (Longhorn UI or
   `kubectl get recurringjobs -n longhorn-system`), never assume the label
   took. This label is Longhorn-native membership state (etcd-persisted, not
   reconciled away) — the sanctioned path when (1) is unavailable, not drift.
3. **Never class-wide `recurringJobSelector` on a shared class.**
   `longhorn-strict-local` is shared by linkding, forgejo-runner, atuin,
   victorialogs, headscale and more — a class selector would enroll the fleet
   exactly like a `default`-group job. A dedicated per-app StorageClass just
   to carry a selector is unjustified weight for one label.

## Relation to `athanor.io/backup-policy`

`label-placement-protocol.md` §3.3 lists `athanor.io/backup-policy: daily` as
a functional trigger. That label is advisory: **no controller syncs it into
Longhorn membership** — the mechanism is exclusively the native group label
above. Do not add syncing code; do not set `athanor.io/backup-policy` and
call the volume protected. If a future controller ever owns the mapping, that
is a separate ADR, not a quiet sidecar.

## Verification (per app, pasted into the ODD log)

- [ ] Jobs exist in `longhorn-system` with the group's cron/retain.
- [ ] Volume carries `recurring-job-group.longhorn.io/<app>=enabled`.
- [ ] At least one firing observed per job (snapshot listed; S3 objects exist
      under `s3://athanor-backups/longhorn` for the backup task).
- [ ] Restore drill run from the backup (scale-to-0 mold, Flux-reconcile
      caveat noted) with integrity `ok` and RTO recorded. Untested backup is
      a wish (ADR-079 §4).

## Anti-patterns (all observed or nearly committed)

- Jobs in group `default`; selectors on shared classes; one-off
  `VolumeSnapshot` manifests accumulating in Git for schedules.
- `tar`/`cp` of a live WAL-mode sqlite file; PRIVATE key material in Git (never —
  private halves live in `~/.config/sops/age/` + KeePassXC). PUBLIC recipients
  (age1...) DO live in the runbook — public keys are not secret (SOPS envelope
  headers carry them); the headscale bundle recipient is the ADR-032
  cold-storage key, wired 2026-10-29.
- Retain volumes with zero snapshots and no file-level procedure.
