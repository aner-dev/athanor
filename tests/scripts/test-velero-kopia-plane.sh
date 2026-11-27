#!/usr/bin/env bash
# Read-only done-ness harness for the Velero + Kopia backup plane.
# Usage: tests/scripts/test-velero-kopia-plane.sh [--probe] [--strict]
#   --probe  also creates a temporary Backup, proves a Kopia PVB and deletes it.
#   --strict turns WARN into a non-zero exit code.
# Never reads or prints secret values; only names, phases and counts.
set -uo pipefail

FAILS=0
WARNS=0
pass() { printf 'PASS %s\n' "$*"; }
fail() { printf 'FAIL %s\n' "$*"; FAILS=$((FAILS + 1)); }
warn() { printf 'WARN %s\n' "$*"; WARNS=$((WARNS + 1)); }
j() { jq -r "$1" 2>/dev/null; }

bsl_phase=$(kubectl get backupstoragelocation.velero.io/default -n velero -o json | j '.status.phase')
[[ "$bsl_phase" == "Available" ]] && pass "BSL default is Available" || fail "BSL default phase=$bsl_phase"

vsl_count=$(kubectl get volumesnapshotlocation.velero.io -n velero --no-headers 2>/dev/null | wc -l | tr -d ' ')
[[ "$vsl_count" -ge 1 ]] && pass "VSL present ($vsl_count)" || fail "no VolumeSnapshotLocation"

deploy_ready=$(kubectl get deployment/velero -n velero -o json 2>/dev/null | j '.status.readyReplicas // "0"')
[[ "$deploy_ready" == "1" ]] && pass "Velero server 1/1 Ready" || fail "Velero server readyReplicas=$deploy_ready (expected deployment/velero)"

ds_ready=$(kubectl get daemonset/node-agent -n velero -o json | j '.status.numberReady // "0"')
ds_desired=$(kubectl get daemonset/node-agent -n velero -o json | j '.status.desiredNumberScheduled // "0"')
[[ "$ds_ready" == "$ds_desired" && "$ds_ready" != "0" ]] && pass "node-agent Ready $ds_ready/$ds_desired" || fail "node-agent Ready $ds_ready/$ds_desired"

crd_count=$(kubectl get crd --no-headers 2>/dev/null | rg -c 'velero\.io' || true)
[[ "$crd_count" -ge 13 ]] && pass "Velero CRDs vendored ($crd_count)" || fail "only $crd_count Velero CRDs"

eso_ready=$(kubectl get externalsecret/velero-backup -n velero -o json | j '.status.conditions[]? | select(.type=="Ready") | .status')
[[ "$eso_ready" == "True" ]] && pass "ESO velero-backup Ready" || fail "ESO velero-backup not Ready"

s3_labels=$(kubectl get pods -n velero -o json | j '[.items[] | select(.metadata.labels["athanor.io/requires-s3"]=="true")] | length')
ns_s3=$(kubectl get namespace velero -o json | j '.metadata.labels["athanor.io/s3-client"] // ""')
[[ "$s3_labels" -ge 2 && "$ns_s3" == "true" ]] && pass "S3 lane labels present (pods=$s3_labels, namespace=true)" || fail "S3 lane labels missing (pods=$s3_labels, namespace=$ns_s3)"

ccnp_ready=$(kubectl get ccnp/ccnp-rustfs-s3-egress-contract -o json | j '[.status.conditions[]? | select(.type=="Valid" or .type=="Ready") | .status] | any(. == "True")' 2>/dev/null)
[[ "$ccnp_ready" == "true" ]] && pass "RustFS egress CCNP Valid" || warn "RustFS egress CCNP valid=$ccnp_ready"

helm="infrastructure/controllers/extended/storage/velero/base/helm-release.yaml"
rg -q 'uploaderType: kopia' "$helm" && pass "chart declares uploaderType kopia" || fail "uploaderType kopia missing"
rg -q 'deployNodeAgent: true' "$helm" && pass "chart declares deployNodeAgent true" || fail "deployNodeAgent true missing"
if rg -q 'velero-plugin-for-csi' "$helm"; then fail "obsolete CSI initContainer present"; else pass "no CSI initContainer"; fi
rg -q 'upgradeCRDs: false' "$helm" && pass "CRD upgrades owned by GitOps layer" || fail "upgradeCRDs false missing"

kopia_pvb=$(kubectl get podvolumebackups.velero.io -A -o json | j '[.items[] | select(.status.phase=="Completed" and .spec.uploaderType=="kopia" and (.status.snapshotID // "") != "")] | length')
[[ "$kopia_pvb" -ge 1 ]] && pass "Completed Kopia PVBs with snapshotID ($kopia_pvb)" || fail "no completed Kopia PVB with snapshotID"

repo_ready=$(kubectl get backuprepositories.velero.io -A -o json | j '[.items[] | select(.status.phase=="Ready")] | length')
[[ "$repo_ready" -ge 1 ]] && pass "Kopia repositories Ready ($repo_ready)" || fail "no Ready Kopia repository"

sched=$(kubectl get schedule.velero.io/headscale-daily-file-offsite -n velero -o json)
sched_status=$(printf '%s' "$sched" | j '.status.phase')
sched_cron=$(printf '%s' "$sched" | j '.spec.schedule')
[[ "$sched_status" == "Enabled" && "$sched_cron" == "30 14 * * *" ]] && pass "daily Schedule Enabled at 14:30" || fail "Schedule status=$sched_status cron=$sched_cron"

cnpg_total=$(kubectl get pvc -A -l cnpg.io/cluster --no-headers 2>/dev/null | wc -l | tr -d ' ')
cnpg_excluded=$(kubectl get pvc -A -l cnpg.io/cluster,velero.io/exclude-from-backup=true --no-headers 2>/dev/null | wc -l | tr -d ' ')
[[ "$cnpg_total" -gt 0 && "$cnpg_total" == "$cnpg_excluded" ]] && pass "CNPG PVCs opted out of Velero ($cnpg_excluded/$cnpg_total)" || fail "CNPG exclude coverage $cnpg_excluded/$cnpg_total"

restore_proof=$(rg -c 'integrity ok' docs/guides/velero-kopia-verification.md 2>/dev/null || true)
[[ "${restore_proof:-0}" -ge 1 ]] && pass "documented restore drill with SQLite integrity check" || warn "no documented restore integrity proof in verification guide"

failed=$(kubectl get backups.velero.io -A -o json | j '[.items[] | select(.status.phase=="Failed")] | length')
completed=$(kubectl get backups.velero.io -A -o json | j '[.items[] | select(.status.phase=="Completed")] | length')
[[ "${failed:-0}" -eq 0 ]] && pass "no Failed Backup CRs" || warn "$failed Failed vs $completed Completed Backup CRs (daily schedule reliability)"

maint=$(kubectl get backuprepositories.velero.io -A -o json | j '[.items[] | select((.status.message // "") | contains("error to build maintenance job"))] | length')
[[ "${maint:-0}" -eq 0 ]] && pass "no Kopia maintenance-job errors" || warn "$maint repositories report maintenance job build error"

if [[ "${1:-}" == "--probe" || "${2:-}" == "--probe" ]]; then
  name="velero-doneness-probe-$(date +%s)"
  printf '%s\n' "INFO probe=$name"
  cat <<EOF | kubectl apply -f - >/dev/null
apiVersion: velero.io/v1
kind: Backup
metadata:
  name: $name
  namespace: velero
  labels:
    athanor.io/purpose: velero-doneness
spec:
  includedNamespaces:
  - headscale-system
  includeClusterResources: false
  defaultVolumesToFsBackup: true
  snapshotVolumes: false
  storageLocation: default
  ttl: 1h
EOF
  phase=""
  for _ in $(seq 1 18); do
    phase=$(kubectl get backup.velero.io/"$name" -n velero -o jsonpath='{.status.phase}' 2>/dev/null || true)
    [[ "$phase" == "Completed" || "$phase" == "Failed" ]] && break
    sleep 5
  done
  [[ "$phase" == "Completed" ]] && pass "live probe Backup Completed" || fail "live probe Backup phase=$phase"
  probe_pvb=0
  for _ in $(seq 1 12); do
    probe_pvb=$(kubectl get podvolumebackups.velero.io -A -o json | jq -r --arg b "$name" '[.items[] | select(.metadata.labels["velero.io/backup-name"]==$b and .status.phase=="Completed" and .spec.uploaderType=="kopia")] | length' 2>/dev/null)
    [[ "${probe_pvb:-0}" -ge 1 ]] && break
    sleep 5
  done
  [[ "${probe_pvb:-0}" -ge 1 ]] && pass "live probe produced Completed Kopia PVB ($probe_pvb)" || fail "live probe produced no Kopia PVB"
  kubectl delete backup.velero.io/"$name" -n velero --wait=false >/dev/null 2>&1 || true
fi

printf '\nSUMMARY fail=%d warn=%d\n' "$FAILS" "$WARNS"
if [[ "$FAILS" -gt 0 ]]; then exit 1; fi
if [[ "$WARNS" -gt 0 && ( "${1:-}" == "--strict" || "${2:-}" == "--strict" ) ]]; then exit 2; fi
exit 0
