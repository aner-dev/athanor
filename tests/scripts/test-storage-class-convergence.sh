#!/usr/bin/env bash
# Regression guards for ADR-145 storage-class convergence.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

fail() { printf 'FAIL %s\n' "$*" >&2; exit 1; }

# Binding config must not author manifests against the retired class.
stale="$(git grep -n 'longhorn-postgres' -- \
  apps/miniflux/base/storage apps/forgejo/base/storage \
  apps/linkding/base/storage apps/atuin/base/storage \
  infrastructure .opencode/skills/_shared/snippets.md \
  .agents/skills/pre-deployment-audit/SKILL.md || true)"
[[ -z "$stale" ]] || fail "retired class still referenced in binding config:\n$stale"

# CNPG inheritedMetadata must cover generated PVCs, not only Pods/Jobs.
jq -e '.properties.spec.properties.inheritedMetadata.description | contains("all objects")' \
  schemas/postgresql.cnpg.io/cluster_v1.json >/dev/null \
  || fail 'CNPG inheritedMetadata no longer promises inheritance by all objects'

# Velero must know the opt-out label used by ADR-145.
grep -q 'velero.io/exclude-from-backup' infrastructure/crds/velero/backups.yaml \
  || fail 'Velero CRD lost the exclude-from-backup label contract'

# ADR lifecycle and supersession chain stay valid.
bash scripts/check-adr.sh --base forgejo/main >/dev/null 2>&1 \
  || fail 'check-adr.sh failed'
grep -q '023 → 104 → 145' docs/adr/145-one-strict-local-stateful-storage-class.md \
  || fail 'ADR-145 supersession chain is stale'

# Live-cutover narration must match the tracker, not the pre-cutover plan.
stale_live="$(git grep -n -E 'no backup/restore cutover has been performed|no Barman stanza, backup payload or `ScheduledBackup`|que hoy no existe' -- \
  apps/miniflux/base/README.md docs/guides/storage-management.md \
  docs/research/rss-reader-selection.md docs/research/miniflux-rss-retention.md || true)"
[[ -z "$stale_live" ]] || fail "stale live-cutover narration:\n$stale_live"

# FORMA consumer must point at the manifest that actually exists.
grep -q 'apps/miniflux/base/storage/cluster-postgresql.yaml' contracts/contract.yaml \
  || fail 'FORMA consumer path does not point at the Miniflux Cluster manifest'

printf 'PASS storage-class convergence guards\n'
