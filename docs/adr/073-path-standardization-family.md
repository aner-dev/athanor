# ADR-073: Path Standardization Family

- **Status:** Proposed
- **Date:** 2026-10-12
- **Deciders:** Aner
- **Technical Domain:** Platform Conventions (Storage, Secrets, DNS, Layout)

## Context

Path conventions grew one deployment at a time and half of them are
unwritten. Verified 2026-10-12: the 4-bucket S3 taxonomy (ADR-047) holds,
but object prefixes are per-consumer folklore (`s3://athanor-backups/
victoriametrics/`, `s3://athanor-backups/openbao/openbao-<date>.snap`,
`s3://athanor-backups/forgejo/`); velero's prefix is undeclared (chart
default); two different S3 endpoints are in use (`s3.athanor.home` in
velero, `rustfs.storage.svc.cluster.local:9000` hardcoded in the openbao
backup cronjob); the backup annotation mechanism
(`athanor.io/rustfs-backup: "bucket-sync"` + `destinationPath`) is observed
but undocumented; 17 ExternalSecret files exist with no naming convention on
record (unopened per the secrets boundary); host storage paths ride on
chart defaults (longhorn, local-path) without declaration.

## Decision

1. Every path family gets a convention doc and a row in the mutable registry
   `docs/conventions/path-registry.md`. New deployment introducing a new
   path family ships its convention doc plus the registry row — no ADR
   amendment needed.
2. S3 object prefixes standardize on `s3://athanor-backups/<consumer>/`
   (consumer = app or controller name). Existing divergent prefixes migrate
   opportunistically (same doctrine as ADR-072 §7).
3. Exactly one canonical in-cluster S3 endpoint — UNDECIDED pending live verification. Both endpoints in use are suspect: velero's `s3.athanor.home` has no Blocky mapping (likely unresolvable, backups may be failing now); the openbao cronjob's `rustfs.storage.svc.cluster.local:9000` names namespace `storage` while rustfs lives in namespace `rustfs`. The expected answer is cluster-local Service DNS (no Gateway, no certs, no external DNS for in-cluster S3), exact form to be confirmed with `dig`/backup-status from the cluster. `athanor.home` is to be eliminated, not adopted: adopting it would demand Blocky mappings + wildcard cert + Gateway listener for zero benefit.
4. Backup destinations standardize on the observed mechanism:
   `athanor.io/rustfs-backup: "bucket-sync"` plus explicit
   `destinationPath`. Undeclared chart-default destinations (velero prefix)
   must be pinned explicitly when touched.
5. Host storage paths: explicit `hostPath`/data-path values wherever the
   deployment mounts node storage; chart-default data paths accepted as-is
   while the chart version is pinned — deviation from default must be
   declared, never assumed.
6. ExternalSecret naming stays debt until its owner documents it; the
   secrets boundary (never open the files for inventory) stands.

## Options Considered

- **One ADR per family:** rejected — five micro-ADRs for what is one habit
  (declare paths where paths are declared). The registry scales; ADRs do not.
- **Big-bang prefix migration:** rejected — same rationale as ADR-072:
  live backup paths, no behavioral gain, migrate on touch.
- **Standardize the endpoint by fiat to either suspect value:** rejected — both are unverified (`athanor.home` unresolvable per Blocky config; the `.svc` address names the wrong namespace). Verify live first, then pin one.

## Consequences

### Positive

- New deployments answer "where do I put X" from the registry instead of
  inventing prefixes, endpoints, or annotations.
- The in-cluster S3 endpoint is undecided until a live read (`dig s3.athanor.home` and `rustfs.storage.svc.cluster.local` from a cluster pod, plus velero/openbao backup status). Velero backups are suspect until then.

### Negative / Trade-offs

- Grandfathered prefixes persist until touched; `ls` on the bucket stays
  heterogeneous for a while.
- ExternalSecret naming remains undocumented until someone with read
  access writes it down.

## Related ADRs

- **Related:** [ADR-007](007-pathing-convention-in-infrastructure-as-code.md) (Vault paths; examples use retired layout, rule stands), [ADR-047](047-rustfs-s3-buckets-naming-convention.md) (bucket taxonomy), [ADR-072](072-kustomize-overlay-authoring-contract.md) (manifest layout)
- **Registry:** [docs/conventions/path-registry.md](../conventions/path-registry.md)
