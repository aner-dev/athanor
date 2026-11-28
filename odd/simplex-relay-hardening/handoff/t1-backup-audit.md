# Handoff envelope — T1 — backup-strategy audit (delegated)

Evidence commit: `50b88ab05`. Lane: `odd/tasks/simplex-relay-hardening.md`.

Handed to one writer with `Spec: odd/tasks/simplex-relay-hardening.md, T1, S2/S6/S7` and the single
allowed surface `docs/research/simplex-relay-backup-audit.md`.

Evidence returned: 2 Velero schedules, includedNamespaces `[headscale-system]` and `[media]` — no `simplex`;
3 backup repositories, none for the namespace; 26 PodVolumeBackups, none from `simplex`; 42 Longhorn
RecurringJobs with no `default`-group job; four simplex volumes carrying only the inert `default` group;
zero Longhorn snapshots for them. Reclaim asymmetry measured: `smp-*` Retain on `longhorn-strict-local`,
`xftp-*` Delete on `longhorn-distributed`. CA private key measured absent from both config volumes.
