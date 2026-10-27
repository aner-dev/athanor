# ADR-097: RustFS Operator Deferred (Plain-Helm Staged Switch Instead)

- **Status:** Proposed
- **Date:** 2026-10-27
- **Deciders:** Aner
- **Technical Domain:** Storage
- **Supersedes:** Nothing (first operator verdict; complements ADR-047 bucket naming)

## Context

S6 of the observability backlog asked whether RustFS telemetry should ride a
chart switch, the backlog, or the operator (`rustfs/operator`). Two explorer
passes returned URL-cited evidence (Engram `odd/observability-docs/s6-rustfs-docs`,
`odd/observability-docs/s6-rustfs-operator`; ODD `odd/tasks/refactor-rustfs.md`).
The user call on 2026-10-27 was **A**: staged upstream-chart switch
post-verdict, operator revisited later. This ADR records why, so the operator
is not re-litigated without new evidence.

Evidence summary (2026-10-27, verified, not re-researched here): operator repo
`rustfs/operator` at v0.0.8 (~Oct 2026) carries a pre-release banner
("validate upgrades and Tenant changes in a non-production cluster first");
CRDs are `Tenant` (`rustfs.com/v1alpha1`) + `PolicyBinding` only; charts are
`rustfs-operator` + `rustfs-tenant` wrapper (passthrough `tenant.spec`, no
operator dependency in-chart). No adopters found. Reference stack and sources:
`github.com/rustfs/operator`, `docs.rustfs.com/en/installation/cloud-native/operator*`,
`operator.rustfs.com`.

## Decision

1. **Operator DISCARDED for now.** Plain-Helm staged switch instead: upstream
   `rustfs` chart 1.0.4 (OTLP `obs_endpoint` since 0.0.86), single-node pin,
   existing-claim PVC adoption, alias Services preserving the canonical
   endpoint (PR `refactor/rustfs`).
2. **Why not the operator, one line per reason:**
   - Pre-release (v0.0.8 banner) on the S3 path every writer depends on.
   - No native OTLP field on `Tenant` — telemetry would ride generic env
     passthrough at best (CRD schema unconfirmed), buying nothing for S6.
   - No documented PVC adoption path ("do not adopt an existing Tenant";
     uninstall = storage teardown) vs the plain chart's `existingClaim`
     relief — migration would mean data-copy on a 100Gi live volume.
   - Upgrade tax: CRDs hand-applied with `--force-conflicts` every release,
     breaking history (0.0.6 removed Roles, `sts.tls.auto` flip, console
     Recreate); single-disk multi-pool topologies rejected.
3. **Revisit triggers (any one reopens):** operator reaches a stable (non-pre)
   release WITH a native OTLP field AND a documented existing-PVC adoption
   path, or a genuine multi-pool need appears. Revisit is a new ADR amending
   this one, never a silent reinstall.

## Consequences

### Positive

- S3 stays on a boring Deployment + Retain PVC through the OTLP migration;
  no CRD lifecycle, no data-copy, no pre-release risk on the backup path.
- The `/minio` scrape → OTLP verification (T5) runs on unchanged topology.

### Negative / Trade-offs

- Multi-pool expansion later means either chart `pools.*` (append-only,
  StatefulSet recreation discipline) or reopening this ADR — no free
  horizontal scale story today (none needed: single-node).

## Related ADRs

- **Related:** [ADR-047](047-rustfs-s3-buckets-naming-convention.md) (bucket naming),
  [ADR-034](034-rustfs-s3-buckets-naming-convention-standard.md),
  [ADR-052](052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md)
  (CNPG S3 strategy), [ADR-096](096-observability-logs-traces-victoria-stack.md)
  (OTLP backends receiving RustFS telemetry).

## References

- ODD: `odd/tasks/refactor-rustfs.md` (S5, T6); switch PR `refactor/rustfs`.
- Operator sources: `github.com/rustfs/operator`, `docs.rustfs.com/en/installation/cloud-native/operator*`.
