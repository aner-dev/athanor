# ADR-079: Headscale Storage Strategy — SQLite over PostgreSQL

## Status

Proposed

- **Date:** 2026-10-13
- **Deciders:** Aner
- **Technical Domain:** Storage

## Context

Headscale ships today on SQLite, but no ADR records that choice:

- `apps/headscale/base/headscale-server.yaml:10-14` declares a `persistent_volume_claim` of `5Gi` on `longhorn-strict-local`. The same volume holds the database, the Noise private key, and the DERP private key.
- `apps/headscale/base/headscale-server.yaml:24-28` sets `database.type: sqlite` with `sqlite.path: /var/lib/headscale/db.sqlite`. `replicas: 1`.
- `apps/headscale/README.md:20-23` rationalizes this in one table row ("Zero-operator backing store; sufficient for homelab scale"), but that is a README note, not a binding decision.
- ADR-064 decides five deployment points (public URL, prefixes, no-OIDC-first, internal route, secrets) and never mentions the storage engine, volume class, backup, or the PostgreSQL alternative.

Upstream forces the question:

- The official FAQ ("Which database should I use?") recommends SQLite: simple to set up, scales well for all of headscale's use cases, and is where development and testing happen primarily. PostgreSQL remains supported but is explicitly in maintenance mode. The project provides no PG-to-SQLite migration tool.
- Headscale's design goal is a single Tailnet for personal or small-organization use. It assumes a single writer. Community guidance converges on SQLite below ~50 nodes; beyond that, PostgreSQL becomes worth discussing, and for HA the maintainer-leaning path is SQLite replication (LiteFS + Consul), not multi-writer Postgres.

In-repo, CloudNativePG is real and already paid for by other workloads (`cnpg-system` operator, `postgresql.cnpg.io/v1` schema vendored). The precedents show the per-database cost: `apps/forgejo/base/storage/database-postgres.yaml` (60Gi + 10Gi WAL on `longhorn-strict-local`, Barman backup to `s3://athanor-backups/forgejo` via RustFS, 256Mi–1Gi RAM) and `apps/atuin/base/storage/cluster-postgresql.yaml` (2Gi minimal, same class and label contract). Every CNPG Cluster also needs per-app Cilium policy to `:5432`, credential ExternalSecrets, backup S3 secrets, and `db-engine` / `requires-s3` / `scrape-target` label wiring. On this single-node cluster every Cluster runs `instances: 1` with `enablePDB: false` and no anti-affinity, so a headscale Cluster would buy zero HA.

## Decision

1. **Stay on SQLite as the headscale backing store.** `database.type: sqlite`, `path: /var/lib/headscale/db.sqlite`. No CloudNativePG `Cluster` for headscale in this phase.
2. **Pin the volume contract.** `5Gi` PVC on `longhorn-strict-local` (Retain, `strict-local`, `WaitForFirstConsumer`, revision counter off). The database, `noise_private.key`, and `derp_server_private.key` share that volume; no second volume, no class change without a new ADR.

   **Why Longhorn over `local-path` (decided 2026-10-14, no prior alternatives analysis on record):** on a single node Longhorn buys zero HA and pays small userspace-engine IOPS overhead — accepted deliberately, because (a) the backup strategy in §4 *depends* on Longhorn snapshots (local-path has none, which would void it), (b) `local-path-delete` is the cluster default class and a footgun for primary data (Delete reclaim), (c) every other stateful workload already runs here (single substrate, no mixed cognitive load), and (d) the control plane is already paid for cluster-wide (marginal cost ~0). Honest cost: recovery requires Longhorn alive (vs plain files on disk). `local-path` stays valid for caches/ephemerals, never for the canonical control-plane DB.
3. **Stay single-replica.** `replicas: 1`, matching the single-writer assumption. No multi-replica headscale, no Postgres-backed scale-out in this phase.
4. **Back up at the volume + file layer, not via Barman.** Longhorn Retain + recurring snapshots and Velero coverage govern disaster recovery. Live copies of `db.sqlite` must use the SQLite backup API (`sqlite3 db.sqlite ".backup '...'"`), never a naive `tar` of the live file, because the database runs in WAL mode. The backup archive (db copy + `private.key` + `noise_private.key`) is control-plane-equivalent material: mode `0600`, encrypted before it leaves the node.
5. **Revisit only on named triggers.** Reopen this decision when any of these becomes true: sustained fleet beyond ~50 nodes with SQLite pressure proven by metrics; a real multi-replica headscale HA requirement; or a point-in-time-recovery / external-audit need that volume snapshots cannot satisfy. Until then, CNPG for headscale stays rejected.

## Consequences

### Positive

- **Upstream-aligned:** we run the engine the project develops and tests on, instead of the maintenance-mode path.
- **Minimal moving parts:** zero extra StatefulSets, zero `:5432` policy surface, zero DB credential rotation, zero Barman/S3 wiring for a tiny control-plane database (nodes, users, pre-auth keys, ACLs).
- **Deterministic recovery:** one Retain volume with snapshots plus a documented WAL-safe file procedure, instead of a second backup system to operate.
- **No invented HA:** on a single node, `instances: 1` Postgres adds latency (network hop + TLS) without buying availability.

### Negative / Trade-offs

- **Pre-auth keys stay weaker than SSO:** unchanged from ADR-064; orthogonal to storage, still awaiting an issuer.
- **No point-in-time recovery:** volume snapshots are coarser than WAL archiving. Accepted for a control plane that re-enrolls nodes cheaply; the triggers above define when this stops being acceptable.
- **Manual backup discipline:** the WAL-safe copy procedure must actually run (cron / Velero hook). A snapshot alone does not replace a tested restore.
- **Future migration cost:** if a trigger fires, moving SQLite to CNPG needs a planned migration (community tooling, re-enrollment risk), not a flag flip.

## Related ADRs

- **Related:** [ADR-064](064-headscale-deployment-decisions.md) (deployment decisions; this record closes its storage gap), [ADR-023](023-dedicated-longhorn-storage-class-for-postgresql-cnpg.md) (CNPG storage class), [ADR-012](012-longhorn-storage-bind-mount.md) (Longhorn substrate), [ADR-052](052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md) (CNPG backup plane we deliberately do not use here), [ADR-047](047-rustfs-s3-buckets-naming-convention.md) (bucket taxonomy for DB backups generally)

## References

- Headscale FAQ — Which database should I use (SQLite recommended, PostgreSQL in maintenance mode): https://juanfont.github.io/headscale/0.24.1/about/faq
- `apps/headscale/base/headscale-server.yaml:10-28` — live SQLite + PVC contract
- `apps/headscale/README.md:20-23` — prior README-only rationale this ADR promotes to binding
- `apps/forgejo/base/storage/database-postgres.yaml:54-92` — CNPG cost precedent (storage + WAL + Barman/S3)
- `infrastructure/crds/system/storage-classes/storage-classes.yaml:60-72` — `longhorn-strict-local` definition
