#!/usr/bin/env bash
# capacity-vm-inventory.sh — regenerate the VM-plane capacity snapshot from manifests.
#
# Pilot method (T3): the inventory is GENERATED from the checked-in manifests,
# never hand-edited. The snapshot doc (docs/guides/capacity-vm-plane.md)
# carries a "GENERATED — do not hand-edit" header naming this script; any
# drift is fixed by editing the manifests and re-running, not by editing the doc.
#
# Precedent note (honest novelty claim): there is NO exact precedent for
# manifest→checked-in-md in this repo's evidence set. Adjacent work only:
# kube-capacity is the closest live-CLI fit table (runtime, not manifests);
# kube-resource-report is the closest generated-doc precedent (but it scrapes
# the live cluster at runtime); OpenCost/Kubecost were judged TOO HEAVY for a
# single node — static price (hardware-limits.md) + manifest totals suffice.
# This script is the first manifest→markdown pilot, scoped to the VM plane.
#
# Usage:
#   ./scripts/capacity-vm-inventory.sh            regenerate the snapshot doc
#   ./scripts/capacity-vm-inventory.sh --check    regenerate to temp and diff;
#                                                 exits non-zero on drift.
#
# Requires: yq on PATH. Read-only apart from the --check temp dir and the
# generated doc write. No cluster access, no secrets.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

VM_BASE="$REPO_ROOT/infrastructure/controllers/extended/observability/victoriametrics/base"
OUT_FILE="$REPO_ROOT/docs/guides/capacity-vm-plane.md"

CHECK=0
if [[ "${1:-}" == "--check" ]]; then
  CHECK=1
elif [[ $# -gt 0 ]]; then
  echo "Usage: scripts/capacity-vm-inventory.sh [--check]" >&2
  exit 2
fi

# cpu_to_m: "100m" -> 100, "1" -> 1000, "0.5" -> 500
cpu_to_m() {
  local v="$1"
  if [[ "$v" == *m ]]; then
    echo "${v%m}"
  else
    awk -v c="$v" 'BEGIN { printf "%d", c * 1000 }'
  fi
}

# mem_to_mi: "256Mi" -> 256, "1Gi"/"2Gi" -> 1024/2048, "512M" -> ~488 (not used; fail loud)
mem_to_mi() {
  local v="$1"
  case "$v" in
    *Ki) awk -v c="${v%Ki}" 'BEGIN { printf "%d", c / 1024 }' ;;
    *Mi) echo "${v%Mi}" ;;
    *Gi) awk -v c="${v%Gi}" 'BEGIN { printf "%d", c * 1024 }' ;;
    *M) awk -v c="${v%M}" 'BEGIN { printf "%d", c * 1000 / 1024 }' ;;
    *G) awk -v c="${v%G}" 'BEGIN { printf "%d", c * 1000 * 1000 / 1024 }' ;;
    *) echo "UNPARSEABLE:$v" >&2; return 1 ;;
  esac
}

# row <name> <kind> <file-rel> <yq-base> <replicas> <storage>
row() {
  local name="$1" kind="$2" rel="$3" base="$4" replicas="$5" storage="${6:-—}"
  local f="$REPO_ROOT/$rel"
  local rcpu rmem lcpu lmem
  rcpu="$(yq eval "$base.requests.cpu // \"MISSING\"" "$f")"
  rmem="$(yq eval "$base.requests.memory // \"MISSING\"" "$f")"
  lcpu="$(yq eval "$base.limits.cpu // \"MISSING\"" "$f")"
  lmem="$(yq eval "$base.limits.memory // \"MISSING\"" "$f")"
  printf '| %s | %s | %s / %s | %s / %s | %s | %s |\n' \
    "$name" "$replicas" "$rcpu" "$rmem" "$lcpu" "$lmem" "$storage" "$rel"
  REQ_CPU_M=$((REQ_CPU_M + $(cpu_to_m "$rcpu") * replicas))
  REQ_MEM_MI=$((REQ_MEM_MI + $(mem_to_mi "$rmem") * replicas))
  LIM_CPU_M=$((LIM_CPU_M + $(cpu_to_m "$lcpu") * replicas))
  LIM_MEM_MI=$((LIM_MEM_MI + $(mem_to_mi "$lmem") * replicas))
}

REQ_CPU_M=0; REQ_MEM_MI=0; LIM_CPU_M=0; LIM_MEM_MI=0
TABLE_FILE="$(mktemp)"

HELM_REL="infrastructure/controllers/extended/observability/victoriametrics/base/helm-release.yaml"
HELM_BASE='.spec.values."victoria-metrics-operator"'
HELM_REP="$(yq eval "$HELM_BASE.replicaCount" "$REPO_ROOT/$HELM_REL")"

{
  row "operator"       "Deployment (chart)"  "$HELM_REL"                                                                                     "$HELM_BASE.resources"              "$HELM_REP" "—"
  row "vmagent"        "VMAgent"             "infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml" ".spec.resources" "1" "2Gi PVC"
  row "vmsingle"       "VMSingle"            "infrastructure/controllers/extended/observability/victoriametrics/base/observability/databases/metrics-db-vmsingle.yaml"   ".spec.resources" "1" "20Gi PVC"
  row "vmalert"        "VMAlert"             "infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-engine-vmalert.yaml"    ".spec.resources" "1" "—"
  row "vmalertmanager" "VMAlertmanager"      "infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager.yaml"            ".spec.resources" "1" "2Gi PVC"
} > "$TABLE_FILE"
TABLE="$(cat "$TABLE_FILE")"
rm -f "$TABLE_FILE"

# vmbackup CronJob: scheduled, NOT steady-state — reported, not totalled.
BACKUP_REL="infrastructure/controllers/extended/observability/victoriametrics/base/storage/metrics-backup.yaml"
BACKUP_BASE='.spec.jobTemplate.spec.template.spec.containers[0].resources'
BACKUP_ROW="$(printf '| %s | %s | %s / %s | %s / %s | %s | %s |\n' \
  "vmbackup (CronJob, scheduled — excluded from steady-state totals)" "0/1" \
  "$(yq eval "$BACKUP_BASE.requests.cpu" "$REPO_ROOT/$BACKUP_REL")" \
  "$(yq eval "$BACKUP_BASE.requests.memory" "$REPO_ROOT/$BACKUP_REL")" \
  "$(yq eval "$BACKUP_BASE.limits.cpu" "$REPO_ROOT/$BACKUP_REL")" \
  "$(yq eval "$BACKUP_BASE.limits.memory" "$REPO_ROOT/$BACKUP_REL")" \
  "—" "$BACKUP_REL")"

REQ_MEM_GI="$(awk -v m="$REQ_MEM_MI" 'BEGIN { printf "%.2f", m / 1024 }')"
LIM_MEM_GI="$(awk -v m="$LIM_MEM_MI" 'BEGIN { printf "%.2f", m / 1024 }')"
HEAD_CPU_M=$((8000 - REQ_CPU_M))
HEAD_MEM_MI=$((28 * 1024 - REQ_MEM_MI))
HEAD_MEM_GI="$(awk -v m="$HEAD_MEM_MI" 'BEGIN { printf "%.2f", m / 1024 }')"

DOC="$(cat <<EOF
# VM-plane capacity inventory (snapshot)

> GENERATED — do not hand-edit. Regenerate with \`./scripts/capacity-vm-inventory.sh\`
> (use \`--check\` in CI to fail on drift). Source of truth is the manifests
> listed in the last column; fix numbers there, then re-run.
>
> Method pilot (T3, VM-plane only — no cluster-wide big-bang): manifest→checked-in-md
> has NO exact precedent in this repo (novel — adjacent only: kube-capacity as the
> closest live-CLI fit table, kube-resource-report as the closest generated-doc
> precedent but runtime-scrape; OpenCost/Kubecost TOO HEAVY for single-node, so
> static budget from docs/conventions/hardware-limits.md + manifest totals suffice).

Node budget (docs/conventions/hardware-limits.md): **8000m CPU / 28Gi memory**
available for workloads (12 threads − 4 reserved; 32GB − 4GB reserved).
Absolute caps: total requests ≤ 7000m CPU / 24Gi memory.

| Component | Replicas | Requests cpu / mem | Limits cpu / mem | Storage | Source manifest |
|-----------|----------|--------------------|------------------|---------|-----------------|
$TABLE
$BACKUP_ROW

## Steady-state totals (vmbackup excluded — runs on schedule only)

- Requests: **${REQ_CPU_M}m CPU / ${REQ_MEM_MI}Mi (${REQ_MEM_GI}Gi)**
- Limits: **${LIM_CPU_M}m CPU / ${LIM_MEM_MI}Mi (${LIM_MEM_GI}Gi)**
- Storage claimed: **24Gi** (vmagent 2Gi + vmsingle 20Gi + vmalertmanager 2Gi)
- Headroom vs workload budget: **${HEAD_CPU_M}m CPU / ${HEAD_MEM_MI}Mi (${HEAD_MEM_GI}Gi)** free
- Headroom vs absolute request caps: **$((7000 - REQ_CPU_M))m CPU / $(((24 * 1024) - REQ_MEM_MI))Mi** free

## Fit note (see capacity-analyst skill for the worked answer)

Runner \`capacity: 2 → 3\` adds one concurrent job slot. Jobs run on the host via
the podman socket (outside the runner pod cgroup), so the pod delta is one extra
poll loop only — the plane totals above do not move; judge the fit against the
headroom line, not against VM-plane limits.
EOF
)"

if [[ "$CHECK" == 1 ]]; then
  TMP="$(mktemp -d)"
  printf '%s\n' "$DOC" > "$TMP/capacity-vm-plane.md"
  if diff -u "$OUT_FILE" "$TMP/capacity-vm-plane.md"; then
    echo "capacity-vm-plane.md in sync."
    rm -rf "$TMP"
  else
    echo "DRIFT: snapshot doc differs from manifests — re-run without --check." >&2
    rm -rf "$TMP"
    exit 1
  fi
else
  printf '%s\n' "$DOC" > "$OUT_FILE"
  echo "Wrote $OUT_FILE"
fi
