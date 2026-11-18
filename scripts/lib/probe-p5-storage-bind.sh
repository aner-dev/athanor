#!/usr/bin/env bash
# probe-p5-storage-bind.sh — the behavioural half of the `P5 storage` probe in
# scripts/check-testing-contract.sh, run on a DECLARED k3d lane.
#
# WHAT IT PROVES (one PASS/FAIL line per step)
#   P5.1 target    the kubeconfig's current context is a disposable lane
#                  (`k3d-*`); anything else is refused before a single write
#   P5.2 class     the storage class the LANE provides exists
#   P5.3 bound     a PVC requesting that class reaches `Bound` (bounded wait)
#   P5.4 write     a throwaway Pod mounts the claim and writes known content
#   P5.5 read-back a SECOND Pod — different pod, same claim — reads the same
#                  bytes back, byte for byte (persistence, not page cache)
#   P5.6 teardown  the PVC and both Pods are gone
#
# WHAT A PASS DOES NOT PROVE — read this before quoting it
#   * The class asserted here is the LANE's class (`local-path`,
#     rancher.io/local-path: one node, no replicas, no data locality). It is
#     NOT the class the live cluster uses. The live cluster's classes are the
#     Longhorn ones — `longhorn-strict-local`, `longhorn-media-xfs`,
#     `longhorn-distributed`, ... declared in
#     infrastructure/crds/system/storage-classes/storage-classes.yaml. A green
#     here means "this lane can bind a claim, write it and read it back"; it
#     says NOTHING about Longhorn replica scheduling, `strict-local` data
#     locality, expansion or snapshot behaviour, and it must never be read as
#     a live storage verdict.
#   * The second statement in the P5 row — "the class the workloads actually
#     declare exists" (`longhorn-strict-local` is declared and referenced,
#     never bare `longhorn`) — is a STATIC claim, decidable from the repo with
#     no cluster. It belongs to the static half of this probe, which is NOT
#     this script. Do not read this PASS as covering it.
#   * A full reconcile also creates the `longhorn-*` StorageClass OBJECTS in
#     the lane, with no Longhorn driver behind them. That is exactly why this
#     probe names its class explicitly (`PROBE_P5_STORAGE_CLASS`) instead of
#     taking whatever the lane marks default: a claim on the default would
#     prove which class the lane defaults to, not the class this probe is
#     about.
#
# SAFETY
#   This script MUTATES the target cluster: it creates a namespace, a claim and
#   two pods, and deletes them again. The target is therefore DECLARED as a
#   lane and handed to the shared guard scripts/cluster-target-guard.sh, which
#   refuses any context whose name does not start with `k3d-` and never falls
#   back to a default kubeconfig. There is no override flag: a live target is a
#   mistake, not an option. Same precedent, same reason as
#   scripts/zero-trust-smoke.sh — measured 2026-11-16, a lane run resolved to
#   the live context `athanor` and only that guard stopped it.
#   Every object lives in the namespace `probe-p5-<pid>` and is removed by the
#   teardown step, and again by an EXIT trap if an earlier step failed.
#
# BUDGET
#   Total wall clock is bounded at PROBE_P5_BUDGET=180 s. It is a constant, not
#   a knob: an unbounded wait is how a probe becomes a hang. Every wait asks the
#   remaining budget for its own cap.
#
# No secret values are read, printed or stored: the payload is a public probe
# string and the cluster is a disposable lane.
#
# USAGE
#   K3D_KUBECONFIG=<lane file> scripts/lib/probe-p5-storage-bind.sh
#   Optional environment:
#     PROBE_P5_STORAGE_CLASS  class under test (default: local-path)
#     PROBE_P5_IMAGE          io pod image (default: busybox:1.36, the image
#                             mise/tasks/k3d/instant already uses for its smoke)
#     PROBE_KUBECTL           kubectl binary (default: kubectl)
#
# EXIT
#   0  every step passed
#   1  an assertion failed (the FAIL line names which)
#   3  usage/environment error: no lane, refused context, missing tool

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

PROBE_P5_BUDGET=180
WAIT_PVC_CAP=90
WAIT_POD_CAP=60
WAIT_TEARDOWN_CAP=30

CLASS="${PROBE_P5_STORAGE_CLASS:-local-path}"
IMAGE="${PROBE_P5_IMAGE:-busybox:1.36}"
KUBECTL="${PROBE_KUBECTL:-kubectl}"

PREFIX="probe-p5-storage-bind"
NS="${PREFIX}-$$"
PVC="probe-p5-data"
WRITER="probe-p5-writer"
READER="probe-p5-reader"
PAYLOAD="${PREFIX}-$$"

err() { printf '%s: %s\n' "$PREFIX" "$*" >&2; }
step_pass() { printf 'PASS %s\n' "$1"; }
step_fail() { printf 'FAIL %s\n' "$1"; }

DEADLINE=$(( $(date +%s) + PROBE_P5_BUDGET ))
budget_left() {
  local left=$(( DEADLINE - $(date +%s) ))
  [ "$left" -lt 0 ] && left=0
  printf '%s' "$left"
}

# wait_cap <cap> — the timeout this wait may use: its own cap, or whatever is
# left of the global budget, whichever is smaller. Returns 1 when the budget is
# gone, so a caller fails instead of waiting forever.
wait_cap() {
  local cap="$1" left
  left="$(budget_left)"
  if [ "$left" -lt 5 ]; then
    return 1
  fi
  if [ "$left" -lt "$cap" ]; then printf '%s' "$left"; else printf '%s' "$cap"; fi
}

# wait_until <timeout-seconds> <what> <command...> — polls the predicate every
# 3 s. Bounded: it never outlives its timeout, and the timeout never outlives
# the global budget.
wait_until() {
  local timeout="$1" what="$2"
  shift 2
  local start now
  start="$(date +%s)"
  while :; do
    if "$@" >/dev/null 2>&1; then
      return 0
    fi
    now="$(date +%s)"
    if [ $(( now - start )) -ge "$timeout" ]; then
      err "timed out after ${timeout}s waiting for ${what}"
      return 1
    fi
    sleep 3
  done
}

pod_phase() { # <pod> -> phase, empty when the object is absent
  "${KUBECTL}" -n "$NS" get pod "$1" -o jsonpath='{.status.phase}' 2>/dev/null || true
}
pvc_phase() { # <pvc> -> phase, empty when the object is absent
  "${KUBECTL}" -n "$NS" get pvc "$1" -o jsonpath='{.status.phase}' 2>/dev/null || true
}
# The four predicates below are called BY NAME by wait_until, so shellcheck
# cannot see their call sites.
# shellcheck disable=SC2329
# object_absent <resource> <name> — a teardown assertion must not read "gone" out
# of an unreachable API server. `--ignore-not-found -o name` prints nothing and
# exits 0 only for a real NotFound; a connection/auth failure exits non-zero, so
# this returns 1 and the teardown FAILs instead of claiming a clean lane.
# shellcheck disable=SC2329
object_absent() {
  local out
  out="$("${KUBECTL}" -n "$NS" get "$1" "$2" --ignore-not-found -o name 2>/dev/null)" || return 1
  [ -z "$out" ]
}
# shellcheck disable=SC2329
pod_gone() { object_absent pod "$1"; }
# shellcheck disable=SC2329
pvc_gone() { object_absent pvc "$1"; }
# shellcheck disable=SC2329
pvc_bound() { [ "$(pvc_phase "$1")" = "Bound" ]; }
# shellcheck disable=SC2329
pod_succeeded() { [ "$(pod_phase "$1")" = "Succeeded" ]; }

# pod_state <pod> — the container states, for a FAIL line that names why the
# pod never ran (ErrImagePull, CreateContainerConfigError, ...). Names and
# states only; a lane pod holds no secret here.
pod_state() {
  "${KUBECTL}" -n "$NS" get pod "$1" \
    -o jsonpath='{range .status.containerStatuses[*]}{.name}{"="}{.state}{" "}{end}' \
    2>/dev/null || true
}

# --------------------------------------------------------------------- cleanup
# CLEANED guards the trap: the teardown step runs the deletions and proves them,
# so the trap is a second chance for an earlier failure, not a third deletion.
# NS_CREATED guards something else, and it is load-bearing: the trap is only
# installed AFTER the guard accepted a lane, and it touches no cluster while
# this script has created nothing. Without that, a refused run (exit 3) would
# still delete a namespace through whatever kubeconfig the calling shell held —
# exactly the ambient-live redirection the guard exists to refuse.
CLEANED=0
NS_CREATED=0
# Invoked by the EXIT trap, which shellcheck does not follow.
# shellcheck disable=SC2329
cleanup() {
  if [ "${NS_CREATED}" -eq 0 ]; then
    return 0
  fi
  if [ "${CLEANED}" -eq 0 ]; then
    err "cleanup: removing namespace ${NS} after an early exit"
    "${KUBECTL}" -n "$NS" delete pod "$READER" "$WRITER" --ignore-not-found >/dev/null 2>&1 || true
    "${KUBECTL}" -n "$NS" delete pvc "$PVC" --ignore-not-found >/dev/null 2>&1 || true
    "${KUBECTL}" delete namespace "$NS" --ignore-not-found >/dev/null 2>&1 || true
  fi
}

# ------------------------------------------------------------------ preconditions
command -v "$KUBECTL" >/dev/null 2>&1 || { err "missing required tool: ${KUBECTL}"; exit 3; }

# ---- P5.1 target guard: one declaration, one shared helper -------------------
# This script mutates the target, so the target it declares is a lane. The
# helper resolves the kubeconfig (K3D_KUBECONFIG ahead of the ambient
# KUBECONFIG), reads the current context locally — no API call — and refuses
# anything that is not a `k3d-*` context. Exit 3 is this script's own
# usage/environment convention; the helper's message names both sides.
KCFG="$("${SCRIPTS_DIR}/cluster-target-guard.sh" --expect lane --print-kubeconfig)" || exit 3
export KUBECONFIG="$KCFG"
CTX="$("${KUBECTL}" config current-context 2>/dev/null || true)"
[ -n "$CTX" ] || { err "could not re-read the current context from ${KCFG}"; exit 3; }
step_pass "P5 storage 1/6 target — lane context '${CTX}' accepted by scripts/cluster-target-guard.sh (kubeconfig ${KCFG})"
trap cleanup EXIT

# ---- P5.2 the class the lane provides ---------------------------------------
SC_SPEC=""
if SC_SPEC="$("${KUBECTL}" get storageclass "$CLASS" -o jsonpath='{.provisioner}|{.volumeBindingMode}|{.reclaimPolicy}' 2>&1)"; then
  SC_PROVISIONER="${SC_SPEC%%|*}"
  SC_REST="${SC_SPEC#*|}"
  SC_BINDING="${SC_REST%%|*}"
  SC_RECLAIM="${SC_REST##*|}"
  step_pass "P5 storage 2/6 class — '${CLASS}' exists in the lane (provisioner ${SC_PROVISIONER}, volumeBindingMode ${SC_BINDING:-Immediate}, reclaimPolicy ${SC_RECLAIM:-Delete})"
else
  step_fail "P5 storage 2/6 class — '${CLASS}' is not available in the lane — ${SC_SPEC}"
  printf '      the lane provides what its k3s install ships (local-path); the longhorn-* classes belong to the live cluster and have no driver here\n'
  exit 1
fi

# ---- P5.3 a claim on that class reaches Bound --------------------------------
# The claim is created BEFORE the pod on purpose: a WaitForFirstConsumer class
# legitimately leaves it Pending until a consumer exists, so the assertion
# covers both the claim and its scheduler+provisioner outcome.
if ! "${KUBECTL}" create namespace "$NS" >/dev/null; then
  step_fail "P5 storage 3/6 bound — could not create lane namespace '${NS}'"
  exit 1
fi
NS_CREATED=1

if ! "${KUBECTL}" apply -f - <<YAML
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: ${PVC}
  namespace: ${NS}
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: ${CLASS}
  resources:
    requests:
      storage: 16Mi
YAML
then
  step_fail "P5 storage 3/6 bound — pvc/${PVC} could not be created in ${NS} (${KUBECTL} apply exited non-zero)"
  exit 1
fi

if ! "${KUBECTL}" apply -f - <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: ${WRITER}
  namespace: ${NS}
spec:
  restartPolicy: Never
  containers:
    - name: io
      image: ${IMAGE}
      command:
        - sh
        - -c
        - "printf '%s' '${PAYLOAD}' > /data/probe.txt && wc -c < /data/probe.txt"
      volumeMounts:
        - name: data
          mountPath: /data
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: ${PVC}
YAML
then
  step_fail "P5 storage 3/6 bound — pod/${WRITER} could not be created in ${NS} (${KUBECTL} apply exited non-zero)"
  exit 1
fi

if ! CAP="$(wait_cap "$WAIT_PVC_CAP")"; then
  step_fail "P5 storage 3/6 bound — no budget left in the ${PROBE_P5_BUDGET}s probe budget"
  exit 1
fi
if wait_until "$CAP" "pvc ${PVC} to reach Bound" pvc_bound "$PVC"; then
  PV_NAME="$("${KUBECTL}" -n "$NS" get pvc "$PVC" -o jsonpath='{.spec.volumeName}' 2>/dev/null || true)"
  step_pass "P5 storage 3/6 bound — pvc/${PVC} Bound on class '${CLASS}' (volume ${PV_NAME:-<dynamic>})"
else
  step_fail "P5 storage 3/6 bound — pvc/${PVC} did not reach Bound within ${CAP}s (phase '$(pvc_phase "$PVC")')"
  exit 1
fi

# ---- P5.4 a throwaway pod writes known content ------------------------------
if ! CAP="$(wait_cap "$WAIT_POD_CAP")"; then
  step_fail "P5 storage 4/6 write — no budget left in the ${PROBE_P5_BUDGET}s probe budget"
  exit 1
fi
if ! wait_until "$CAP" "pod ${WRITER} to succeed" pod_succeeded "$WRITER"; then
  step_fail "P5 storage 4/6 write — pod/${WRITER} did not succeed within ${CAP}s (phase '$(pod_phase "$WRITER")', state $(pod_state "$WRITER"))"
  exit 1
fi
WRITER_BYTES="$("${KUBECTL}" -n "$NS" logs "$WRITER" 2>/dev/null | tr -d '[:space:]' || true)"
if [ "$WRITER_BYTES" = "${#PAYLOAD}" ]; then
  step_pass "P5 storage 4/6 write — pod/${WRITER} Succeeded and wrote ${WRITER_BYTES} bytes to /data/probe.txt"
else
  step_fail "P5 storage 4/6 write — pod/${WRITER} reported '${WRITER_BYTES}' bytes written, expected ${#PAYLOAD}"
  exit 1
fi

# ---- P5.5 a SECOND pod reads the same bytes back ----------------------------
# A different pod, not a re-exec: this is what separates "persisted on the
# claim" from "the first container still had the file in its own filesystem".
if ! "${KUBECTL}" apply -f - <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: ${READER}
  namespace: ${NS}
spec:
  restartPolicy: Never
  containers:
    - name: io
      image: ${IMAGE}
      command:
        - sh
        - -c
        - "cat /data/probe.txt"
      volumeMounts:
        - name: data
          mountPath: /data
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: ${PVC}
YAML
then
  step_fail "P5 storage 5/6 read-back — pod/${READER} could not be created in ${NS} (${KUBECTL} apply exited non-zero)"
  exit 1
fi

if ! CAP="$(wait_cap "$WAIT_POD_CAP")"; then
  step_fail "P5 storage 5/6 read-back — no budget left in the ${PROBE_P5_BUDGET}s probe budget"
  exit 1
fi
if ! wait_until "$CAP" "pod ${READER} to succeed" pod_succeeded "$READER"; then
  step_fail "P5 storage 5/6 read-back — pod/${READER} did not succeed within ${CAP}s (phase '$(pod_phase "$READER")', state $(pod_state "$READER"))"
  exit 1
fi
READ_BACK="$("${KUBECTL}" -n "$NS" logs "$READER" 2>/dev/null || true)"
if [ "$READ_BACK" = "$PAYLOAD" ]; then
  step_pass "P5 storage 5/6 read-back — pod/${READER} read back identical content (${#PAYLOAD} bytes, byte for byte) — the write survived the claim, not just the writer pod"
else
  step_fail "P5 storage 5/6 read-back — pod/${READER} read '${READ_BACK}' where '${PAYLOAD}' was written"
  exit 1
fi

# ---- P5.6 teardown removes both objects -------------------------------------
# Pods first: a claim cannot be released while a pod still mounts it.
"${KUBECTL}" -n "$NS" delete pod "$READER" "$WRITER" --ignore-not-found >/dev/null 2>&1 || true
"${KUBECTL}" -n "$NS" delete pvc "$PVC" --ignore-not-found >/dev/null 2>&1 || true

if ! CAP="$(wait_cap "$WAIT_TEARDOWN_CAP")"; then
  step_fail "P5 storage 6/6 teardown — no budget left in the ${PROBE_P5_BUDGET}s probe budget"
  exit 1
fi
PODS_GONE=0
if wait_until "$CAP" "both pods to be removed" pod_gone "$WRITER" \
  && wait_until "$CAP" "the reader pod to be removed" pod_gone "$READER" \
  && wait_until "$CAP" "pvc ${PVC} to be removed" pvc_gone "$PVC"; then
  PODS_GONE=1
fi
if [ "$PODS_GONE" -ne 1 ]; then
  step_fail "P5 storage 6/6 teardown — pvc/${PVC} or a pod is still present in ${NS} (pvc phase '$(pvc_phase "$PVC")', writer phase '$(pod_phase "$WRITER")', reader phase '$(pod_phase "$READER")')"
  exit 1
fi

if ! "${KUBECTL}" delete namespace "$NS" --ignore-not-found --timeout=25s >/dev/null 2>&1; then
  step_fail "P5 storage 6/6 teardown — objects are gone but namespace '${NS}' could not be deleted"
  exit 1
fi
CLEANED=1
step_pass "P5 storage 6/6 teardown — pvc/${PVC} and both pods removed, namespace '${NS}' deleted"

echo "PASS P5 storage — class '${CLASS}' bound, ${#PAYLOAD} bytes written and read back from a second pod, every object removed."
echo "    NOT MEASURED: the live cluster's Longhorn classes (longhorn-strict-local and friends), and the static 'the class the workloads declare exists' claim — that half is not this script."
exit 0
