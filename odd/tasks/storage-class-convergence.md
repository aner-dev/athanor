# StorageClass convergence — one strict-local class for stateful workloads
Branch `fix/storage-class-convergence` off `forgejo/main`. Delivery: feature branch, work-unit commits.
Status: Active. Date: 2026-11-24
Lane: live (docs/manifests local first; Miniflux PVC class change needs an owner-authorized Barman recovery with restore proof)

## Specs

- **S1** — Owner decision, verbatim: "si es lo mas optimo convertir a strict-local, hagamos eso, no importa que requiera cambios across many workloads. Lo que importa es tomar la decision mas robusta y logica de storage management standard, asi que con ese criterio decidi e implementá". Acceptance: `longhorn-postgres` no longer exists as a declared class or as a workload `storageClass`; `longhorn-strict-local` is the single class for CNPG data and WAL, with the rationale binding in an ADR and the guide.
- **S2** — Owner execution directive, verbatim: "no veo razon por la que NO hacer AHORA esos cambios, a que se debe? deberiamos simplemente analizarlo thoroughly y crear un ODD de fix y ejecutarlo en paralelo?". Acceptance: a thorough evidence map precedes edits, this ODD is the single tracker, and execution runs to a verified outcome or an explicitly recorded blocker.
- **S3** — Lifecycle constraint: ADR-053 §3 forbids rewriting an Accepted ADR's Context/Decision/Consequences; a reversal needs a new NNN with bidirectional supersession and an atomic INDEX update (`docs/adr/053-adr-lifecycle-standard.md:53-73`, `docs/adr/055-adr-governance-standard.md:36-48`, `docs/adr/INDEX.md:251-255`).
- **S4** — Data safety: a CNPG PVC's class is immutable; migration is a Barman recovery bootstrap, and a backup without a restore is theater (`docs/guides/storage-management.md:272-293`, `odd/tasks/velero-backup-track.md:108`). Acceptance: live Miniflux data and WAL are restored and verified before old volumes are removed; an independent verifier checks the high-risk step.
- **S5** — Backup boundary: Barman remains the sole Postgres PITR plane; no byte backed up twice (`docs/adr/082-velero-kopia-backup-plane.md:33`). Acceptance: removing the class-based skip claim does not leave CNPG PVCs exposed to a future Velero FS schedule; the real exclusion mechanism is documented and verified.

## Tasks

- **T1 (S1-S2) Thorough evidence map** — route: delegated explorer; status: done; commit: 40ecae615 (tracker).
- **T2 (S1,S3) New ADR + atomic INDEX update** — route: inline adr-author; status: done; commit: b874179b7. ADR-145 (not 143: base had taken 143/144), ADR-104 flipped to `Superseded by ADR-145`, INDEX row and chain updated atomically; `check-adr.sh` PASS 7/7.
- **T3 (S1,S5) Manifests: delete the class, repoint Miniflux, fix the Velero schedule comment** — route: inline; status: done; commit: c2e0c65d9. CNPG generated PVCs now carry `velero.io/exclude-from-backup: "true"` through `inheritedMetadata.labels` on Miniflux, Forgejo, Linkding and Atuin; skill molds updated.
- **T4 (S1,S3,S5) Docs: guide, research, app README, binding task refs** — route: delegated worker; status: in progress; commit: pending.
- **T5 (S4) Live Miniflux Barman recovery and restore proof** — route: inline with independent verifier; status: blocked; commit: none. Blocker: no Barman stanza, no backup payload, no ScheduledBackup and zero CNPG Backups live; a proposal exists but the contract apply and converge are human-gated.
- **T6 (S1-S5) Checks** — route: inline; status: pending; commit: pending. Acceptance: `check-adr.sh --base forgejo/main`, `check-base-integrity.sh --base forgejo/main --all`, kustomize/kubeconform, and testing pair reported honestly.
- **T7 (S1-S2) Close and report** — route: inline; status: pending; commit: pending.

## Log

- L1 2026-11-24, verbatim owner answer 1: "si es lo mas optimo convertir a strict-local, hagamos eso, no importa que requiera cambios across many workloads. Lo que importa es tomar la decision mas robusta y logica de storage management standard, asi que con ese criterio decidi e implementá"
- L1 2026-11-24, verbatim owner answer 2: "no veo razon por la que NO hacer AHORA esos cambios, a que se debe? deberiamos simplemente analizarlo thoroughly y crear un ODD de fix y ejecutarlo en paralelo?"
- L1 context: the previous "Q1 both layers" decision in `odd/tasks/velero-backup-track.md:82-84` (dedicated class plus Schedule exclusions) is superseded by this convergence decision. T6 in that tracker (migrate three CNPG clusters *to* `longhorn-postgres`) is obsolete and must be marked as such rather than executed.
- L2 evidence (2026-11-24): live Miniflux has PVCs `miniflux-db-1` (5Gi) and `miniflux-db-1-wal` (3Gi) on `longhorn-postgres`, but `kubectl get scheduledbackup,backup -n miniflux` → none; `apps/miniflux/base/storage/cluster-postgresql.yaml:38-40` explicitly defers the Barman payload. A PITR cutover is therefore impossible until a human approves and applies a backup payload.
- L2 gate (2026-11-24): FORMA proposal at `/tmp/miniflux-backup-contract-proposal.yaml` (sha256 `971c8be5dbd183733f47311867e8cccc9d30b37674f5e0c95700eb3a5725ee37`) dry-ran clean via `mise run contract:apply -- --proposal … --dry-run`; broker printed a 22-line insert before the `# --- navidrome ---` anchor with `miniflux-backup` / `s3_access_key` / `s3_secret_key`, external generators owned by `rustfs`, and wrote nothing. The human must approve the diff, apply without `--dry-run`, run `mise run bao:converge`, then audit before any live migration step.
