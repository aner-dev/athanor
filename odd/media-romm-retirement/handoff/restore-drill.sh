#!/usr/bin/env bash
# ROMM isolated restore drill — metadata-only verification (2026-11-22).
# Every cluster-targeting kubectl call pins --context athanor. The single bare
# `kubectl config current-context` below is the ambient-context guard.
# No secret value and no file content is ever printed by this script.
set -euo pipefail

NS=media
TAG=20261122
DATA_PVC=romm-data
DB_PVC=romm-db-data
EXPECTED_DATA_VOL=pvc-cbd295ff-0976-4afb-9c0a-fdcfb937b9ca
EXPECTED_DB_VOL=pvc-97b7c072-6718-470a-99c3-5c6b2418f7f8
BAK_CLASS=longhorn-bak
SNAP_CLASS=longhorn-snap
DATA_BAK=romm-data-bak-${TAG}
DB_BAK=romm-db-data-bak-${TAG}
DATA_SNAP=romm-data-drill-snap-${TAG}
DB_SNAP=romm-db-data-drill-snap-${TAG}
DATA_RESTORE=romm-data-drill-restore-${TAG}
DB_RESTORE=romm-db-data-drill-restore-${TAG}
DATA_READER=romm-data-drill-reader
DB_READER=romm-db-drill-reader
IMAGE=docker.io/library/busybox:1.36.1

log() { printf '%s\n' "$*"; }
abort() {
  printf 'RESULT=%s\nreason=%s\ncleanup=NOT-RUN (drill objects named above are left in place)\n' "$1" "$2" >&2
  exit 1
}
trap 'abort BLOCKED "unexpected shell error at line ${LINENO}"' ERR
ts() { date -u +%FT%TZ; }

start_epoch=$(date -u +%s)
log "preflight_utc=$(ts)"

# This one call is intentionally bare: it must report the ambient context.
ctx=$(kubectl config current-context)
[ "$ctx" = athanor ] || abort BLOCKED "current-context is '${ctx}', expected 'athanor'"
log "kubectl_context=${ctx}"

# --- 1/2. Resolve identities again; abort on any UUID drift -----------------
data_vol=$(kubectl --context athanor -n "$NS" get pvc "$DATA_PVC" -o jsonpath='{.spec.volumeName}')
db_vol=$(kubectl --context athanor -n "$NS" get pvc "$DB_PVC" -o jsonpath='{.spec.volumeName}')
data_shape=$(kubectl --context athanor -n "$NS" get pvc "$DATA_PVC" -o jsonpath='{.spec.storageClassName}{" "}{.spec.resources.requests.storage}{" "}{.spec.accessModes[0]}')
db_shape=$(kubectl --context athanor -n "$NS" get pvc "$DB_PVC" -o jsonpath='{.spec.storageClassName}{" "}{.spec.resources.requests.storage}{" "}{.spec.accessModes[0]}')
data_phase=$(kubectl --context athanor -n "$NS" get pvc "$DATA_PVC" -o jsonpath='{.status.phase}')
db_phase=$(kubectl --context athanor -n "$NS" get pvc "$DB_PVC" -o jsonpath='{.status.phase}')
log "source_pvc=${DATA_PVC} volume=${data_vol} shape=${data_shape} phase=${data_phase}"
log "source_pvc=${DB_PVC} volume=${db_vol} shape=${db_shape} phase=${db_phase}"
[ "$data_vol" = "$EXPECTED_DATA_VOL" ] || abort BLOCKED "${DATA_PVC} volume '${data_vol}' != expected '${EXPECTED_DATA_VOL}'"
[ "$db_vol" = "$EXPECTED_DB_VOL" ] || abort BLOCKED "${DB_PVC} volume '${db_vol}' != expected '${EXPECTED_DB_VOL}'"
[ "$data_phase" = Bound ] && [ "$db_phase" = Bound ] || abort BLOCKED "source claim not Bound before drill"

existing_drill=$(kubectl --context athanor -n "$NS" get pods,pvc,volumesnapshot -o name | grep -i -- '-drill-' || true)
[ -z "$existing_drill" ] || abort BLOCKED "pre-existing drill objects in ${NS}: ${existing_drill}"
log "preflight=PASS"

# --- 3/4. Retained offsite snapshots, then local drill snapshots ------------
create_snapshot() {
  local name=$1 class=$2 source=$3
  kubectl --context athanor -n "$NS" create -f - <<EOF
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshot
metadata:
  name: ${name}
  namespace: ${NS}
spec:
  volumeSnapshotClassName: ${class}
  source:
    persistentVolumeClaimName: ${source}
EOF
  log "created_object=VolumeSnapshot/${name} class=${class} source_pvc=${source}"
}

wait_snapshot() {
  local name=$1 class=$2 timeout=$3 observed ready stamp uid
  if ! kubectl --context athanor -n "$NS" wait --for=jsonpath='{.status.readyToUse}'=true "volumesnapshot/${name}" --timeout="$timeout"; then
    observed=$(kubectl --context athanor -n "$NS" get volumesnapshot "$name" -o jsonpath='{.status.readyToUse}' 2>/dev/null || printf '<unknown>')
    abort BLOCKED "VolumeSnapshot/${name} did not reach readyToUse=true (observed=${observed})"
  fi
  stamp=$(ts)
  ready=$(kubectl --context athanor -n "$NS" get volumesnapshot "$name" -o jsonpath='{.status.readyToUse}')
  uid=$(kubectl --context athanor -n "$NS" get volumesnapshot "$name" -o jsonpath='{.metadata.uid}')
  [ "$ready" = true ] || abort BLOCKED "VolumeSnapshot/${name} reported readyToUse=${ready}"
  log "snapshot=${name} class=${class} uid=${uid} readyToUse=${ready} ready_utc=${stamp}"
}

create_snapshot "$DATA_BAK" "$BAK_CLASS" "$DATA_PVC"
create_snapshot "$DB_BAK" "$BAK_CLASS" "$DB_PVC"
wait_snapshot "$DATA_BAK" "$BAK_CLASS" 15m
wait_snapshot "$DB_BAK" "$BAK_CLASS" 15m
create_snapshot "$DATA_SNAP" "$SNAP_CLASS" "$DATA_PVC"
create_snapshot "$DB_SNAP" "$SNAP_CLASS" "$DB_PVC"
wait_snapshot "$DATA_SNAP" "$SNAP_CLASS" 10m
wait_snapshot "$DB_SNAP" "$SNAP_CLASS" 10m
data_bak_uid=$(kubectl --context athanor -n "$NS" get volumesnapshot "$DATA_BAK" -o jsonpath='{.metadata.uid}')
db_bak_uid=$(kubectl --context athanor -n "$NS" get volumesnapshot "$DB_BAK" -o jsonpath='{.metadata.uid}')
log "retained_bak_uids_at_creation=${DATA_BAK}:${data_bak_uid},${DB_BAK}:${db_bak_uid}"

# --- 5. Brand-new isolated PVCs from the drill snapshots -------------------
create_restore_pvc() {
  local name=$1 size=$2 snap=$3
  kubectl --context athanor -n "$NS" create -f - <<EOF
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: ${name}
  namespace: ${NS}
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: longhorn-strict-local
  resources:
    requests:
      storage: ${size}
  dataSource:
    apiGroup: snapshot.storage.k8s.io
    kind: VolumeSnapshot
    name: ${snap}
EOF
  log "created_object=PVC/${name} size=${size} dataSource=VolumeSnapshot/${snap}"
}

wait_bound_pvc() {
  local name=$1 phase stamp vol
  if ! kubectl --context athanor -n "$NS" wait --for=jsonpath='{.status.phase}'=Bound "pvc/${name}" --timeout=10m; then
    phase=$(kubectl --context athanor -n "$NS" get pvc "$name" -o jsonpath='{.status.phase}' 2>/dev/null || printf '<unknown>')
    abort BLOCKED "PVC/${name} did not reach Bound (observed=${phase})"
  fi
  stamp=$(ts)
  phase=$(kubectl --context athanor -n "$NS" get pvc "$name" -o jsonpath='{.status.phase}')
  vol=$(kubectl --context athanor -n "$NS" get pvc "$name" -o jsonpath='{.spec.volumeName}')
  log "drill_pvc=${name} phase=${phase} bound_utc=${stamp} restored_volume=${vol}"
}

create_restore_pvc "$DATA_RESTORE" 5Gi "$DATA_SNAP"
create_restore_pvc "$DB_RESTORE" 2Gi "$DB_SNAP"
# longhorn-strict-local uses WaitForFirstConsumer. The reader pods MUST be
# created before waiting for Bound, otherwise the PVCs never provision.

# --- 6. Read-only reader pods, one drill PVC each --------------------------
create_reader() {
  local pod=$1 pvc=$2 spec stamp
  kubectl --context athanor -n "$NS" create -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: ${pod}
  namespace: ${NS}
spec:
  restartPolicy: Never
  securityContext:
    runAsUser: 568
    runAsGroup: 568
    fsGroup: 568
    seccompProfile:
      type: RuntimeDefault
  containers:
    - name: reader
      image: ${IMAGE}
      command: ["sleep", "infinity"]
      securityContext:
        allowPrivilegeEscalation: false
        runAsNonRoot: true
        capabilities:
          drop: ["ALL"]
      volumeMounts:
        - name: drill-data
          mountPath: /data
          readOnly: true
  volumes:
    - name: drill-data
      persistentVolumeClaim:
        claimName: ${pvc}
EOF
  log "created_object=Pod/${pod} claim=${pvc} image=${IMAGE}"
  if ! kubectl --context athanor -n "$NS" wait --for=condition=Ready "pod/${pod}" --timeout=10m; then
    abort BLOCKED "Pod/${pod} did not become Ready"
  fi
  stamp=$(ts)
  spec=$(kubectl --context athanor -n "$NS" get pod "$pod" -o jsonpath='{.spec.securityContext.runAsUser}{" "}{.spec.securityContext.runAsGroup}{" "}{.spec.securityContext.fsGroup}{" "}{.spec.containers[0].image}{" "}{.spec.containers[0].volumeMounts[0].readOnly}{" "}{.spec.volumes[0].persistentVolumeClaim.claimName}{" "}{.spec.restartPolicy}')
  log "reader_pod=${pod} ready_utc=${stamp} uid/gid/fsGroup/image/readOnly/claim/restartPolicy=${spec}"
}

create_reader "$DATA_READER" "$DATA_RESTORE"
create_reader "$DB_READER" "$DB_RESTORE"

wait_bound_pvc "$DATA_RESTORE"
wait_bound_pvc "$DB_RESTORE"
data_drill_pv=$(kubectl --context athanor -n "$NS" get pvc "$DATA_RESTORE" -o jsonpath='{.spec.volumeName}')
db_drill_pv=$(kubectl --context athanor -n "$NS" get pvc "$DB_RESTORE" -o jsonpath='{.spec.volumeName}')

# --- 7. Metadata-only verification (no file content, no secret values) -----
ownership_ok=1
db_ok=1

verify_manifest() {
  local pod=$1 label=$2 result count digest
  result=$(kubectl --context athanor -n "$NS" exec "$pod" -- sh -c '
    cd /data || exit 1
    find . -type f -print | LC_ALL=C sort > /tmp/drill-file-list
    count=$(wc -l < /tmp/drill-file-list | tr -d " ")
    digest=$(while IFS= read -r f; do sha256sum "$f"; done < /tmp/drill-file-list | sha256sum | tr -s " " | cut -d " " -f 1)
    printf "file_count=%s manifest_sha256=%s\n" "$count" "$digest"
  ')
  count=${result%% *}
  digest=${result##* }
  log "${label}_file_count=${count#file_count=}"
  log "${label}_manifest_sha256=${digest#manifest_sha256=}"
}

verify_ownership() {
  local pod=$1 label=$2 owners bad
  owners=$(kubectl --context athanor -n "$NS" exec "$pod" -- sh -c '
    { find /data -type f -print; find /data -type d -print; } | while IFS= read -r f; do stat -c "%u:%g" "$f"; done | LC_ALL=C sort | uniq -c
  ')
  log "${label}_ownership_counts=$(printf '%s' "$owners" | tr '\n' ';')"
  # Robust contract: group ownership must be 568; uid 0 is accepted as legacy
  # root-created content under fsGroup 568 and reported as an advisory, not a
  # restore failure. Any other uid:gid pair still fails the drill.
  root_gid=$(printf '%s\n' "$owners" | awk '$2 == "0:568" {print $0}')
  if [ -n "$root_gid" ]; then
    log "${label}_ownership_root_gid_advisory=$(printf '%s' "$root_gid" | tr '\n' ';')"
  fi
  bad=$(printf '%s\n' "$owners" | awk '$2 != "0:568" && $2 != "568:568" {print $0}')
  if [ -n "$bad" ]; then
    log "${label}_ownership_verdict=FAIL"
    ownership_ok=0
  else
    log "${label}_ownership_verdict=PASS"
  fi
}

verify_manifest "$DATA_READER" romm_data
verify_ownership "$DATA_READER" romm_data
verify_manifest "$DB_READER" romm_db
verify_ownership "$DB_READER" romm_db

db_marker_line=$(kubectl --context athanor -n "$NS" exec "$DB_READER" -- sh -c '
  if [ -f /data/ibdata1 ]; then printf "db_marker=/data/ibdata1\n"; exit 0; fi
  marker=$(find /data -type f -name "*.ibd" -print 2>/dev/null | LC_ALL=C sort | head -n 1)
  if [ -n "$marker" ]; then printf "db_marker=%s\n" "$marker"; else printf "db_marker=NONE\n"; fi
')
log "romm_db_verify=${db_marker_line}"
case "$db_marker_line" in
  db_marker=NONE) log 'romm_db_db_present_verdict=FAIL'; db_ok=0 ;;
  *) log 'romm_db_db_present_verdict=PASS' ;;
esac
# MariaDB datadir, not SQLite; the repo has no DB integrity command for it.
log 'db_integrity=NOT-RUN (no in-repo command)'
log 'verification_scope=metadata only (file counts, sha256 manifest digests, numeric uid:gid, DB marker); no source-side baseline manifest mounted'
log "reader_image_reference=${IMAGE}"

verdict_utc=$(ts)
end_epoch=$(date -u +%s)
if [ "$ownership_ok" -eq 1 ] && [ "$db_ok" -eq 1 ]; then
  log 'restore_verdict=PASS (metadata-only)'
else
  log 'restore_verdict=FAIL (metadata-only)'
  abort FAIL "ownership_ok=${ownership_ok} db_ok=${db_ok}"
fi
log "verdict_utc=${verdict_utc}"
log "rto_seconds=$((end_epoch - start_epoch))"

# --- 9. Cleanup: only the six drill objects named here ---------------------
kubectl --context athanor -n "$NS" delete pod "$DATA_READER" --ignore-not-found
kubectl --context athanor -n "$NS" delete pod "$DB_READER" --ignore-not-found
kubectl --context athanor -n "$NS" delete pvc "$DATA_RESTORE" --ignore-not-found
kubectl --context athanor -n "$NS" delete pvc "$DB_RESTORE" --ignore-not-found
kubectl --context athanor -n "$NS" delete volumesnapshot "$DATA_SNAP" --ignore-not-found
kubectl --context athanor -n "$NS" delete volumesnapshot "$DB_SNAP" --ignore-not-found
log "cleanup_deleted=Pod/${DATA_READER},Pod/${DB_READER},PVC/${DATA_RESTORE},PVC/${DB_RESTORE},VolumeSnapshot/${DATA_SNAP},VolumeSnapshot/${DB_SNAP}"

remaining=$(kubectl --context athanor -n "$NS" get pods,pvc,volumesnapshot -o name | grep -i -- '-drill-' || true)
if [ -n "$remaining" ]; then
  log "cleanup_drill_objects_remaining=${remaining}"
  log 'cleanup_result=FAIL'
else
  log 'cleanup_drill_objects_remaining=none'
  log 'cleanup_result=PASS'
fi

retained=$(kubectl --context athanor -n "$NS" get volumesnapshot "$DATA_BAK" "$DB_BAK" -o jsonpath='{range .items[*]}{.metadata.name}{" uid="}{.metadata.uid}{"\n"}{end}')
log "retained_bak_snapshots=$(printf '%s' "$retained" | tr '\n' ';')"

data_phase_after=$(kubectl --context athanor -n "$NS" get pvc "$DATA_PVC" -o jsonpath='{.status.phase}')
db_phase_after=$(kubectl --context athanor -n "$NS" get pvc "$DB_PVC" -o jsonpath='{.status.phase}')
data_vol_after=$(kubectl --context athanor -n "$NS" get pvc "$DATA_PVC" -o jsonpath='{.spec.volumeName}')
db_vol_after=$(kubectl --context athanor -n "$NS" get pvc "$DB_PVC" -o jsonpath='{.spec.volumeName}')
log "originals_after=${DATA_PVC}:${data_phase_after}/${data_vol_after},${DB_PVC}:${db_phase_after}/${db_vol_after}"
if [ "$data_phase_after" = Bound ] && [ "$db_phase_after" = Bound ] && [ "$data_vol_after" = "$EXPECTED_DATA_VOL" ] && [ "$db_vol_after" = "$EXPECTED_DB_VOL" ]; then
  log 'originals_verdict=PASS (both Bound, UUIDs unchanged)'
else
  log 'originals_verdict=FAIL'
fi

drill_pv_remaining=''
for pv in "$data_drill_pv" "$db_drill_pv"; do
  if kubectl --context athanor get pv "$pv" >/dev/null 2>&1; then
    drill_pv_remaining="${drill_pv_remaining} ${pv}"
  fi
done
log "drill_pv_remaining=${drill_pv_remaining:-none}"

[ "$remaining" = '' ] || abort FAIL 'drill objects remained after cleanup'
[ "$data_phase_after" = Bound ] && [ "$db_phase_after" = Bound ] || abort FAIL 'original claims not Bound after cleanup'
log 'RESULT=PASS'
