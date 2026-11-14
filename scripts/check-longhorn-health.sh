#!/usr/bin/env bash
# check-longhorn-health.sh — report-only watcher for the Longhorn single-disk plane.
#
# WHAT IT WATCHES (incident classes it distinguishes, because the fixes differ):
#   1. FAULTED: volume `state=detached robustness=faulted` (e.g. 2026-11-12
#      `pvc-bf273f81…` qbittorrent-data 60Gi). Cause class: replica set lost
#      with no backup to restore from — recreate empty (if authorized) or
#      restore, never "wait for attach".
#   2. UNSCHEDULABLE: `Scheduled=False ReplicaSchedulingFailure insufficient
#      storage` on a fresh volume (e.g. 2026-11-13 `pvc-81e01195…` born
#      faulted 26s after reprovision). Cause class: disk headroom, not volume
#      corruption — pruning or capacity, never volume surgery alone.
#   3. HEADROOM-LOW (predictive): `(max − reserved) − scheduled` below the
#      smallest media claim (default 60Gi). This fired ~30GB before the
#      incident above: headroom ~35GB < 64GB needed, while kubelet reported
#      `DiskPressure False` and Longhorn `available` showed ~337GB. The
#      `available` number and kubelet pressure do NOT decide replica
#      scheduling; the headroom arithmetic does.
#
# WHY IT LIVES ON THE WORKSTATION
#   docs/conventions/watcher-scripts.md: reporters, never gates; workstation cron
#   against the long-lived checkout, never a worktree, never in-cluster. The push
#   goes to an EXTERNAL ntfy topic so the alert survives a gateway outage.
#
# Usage:
#   ./scripts/check-longhorn-health.sh          # verbose human report
#   ./scripts/check-longhorn-health.sh --cron   # quiet: output only on transition/error
#
# Automation (weekly workstation cron, Monday 11:00 house slot):
#   0 11 * * 1 NTFY_URL=https://ntfy.sh/<long-random-topic> /home/aner/workspaces/homelab/scripts/check-longhorn-health.sh --cron >> /home/aner/.local/state/longhorn-health.log 2>&1
# NTFY_URL is mandatory for scheduled runs (exits 2 without it). Topic minting
# is a human ritual (watcher-scripts.md); the URL never lands in the repo.
#
# Environment:
#   NTFY_URL                        REQUIRED in --cron mode (external topic URL).
#   LONGHORN_NAMESPACE              Longhorn system namespace (default longhorn-system).
#   LONGHORN_NODE                   Longhorn node name (default athanor-node-01).
#   LONGHORN_HEADROOM_MIN_BYTES     headroom floor (default 64424509440 = 60Gi).
#   LONGHORN_HEALTH_STATE_FILE      override the state file location (tests use a temp file).
# State file (line 1 is the verdict):
#   <VERDICT>
#   faulted=<n> unschedulable=<n> headroom_bytes=<n>
#
# Exit codes (watcher standard): 0 = check completed (any verdict); 2 = state
# could not be determined (kubectl missing, API unreachable, output unparsable).

set -euo pipefail

NS="${LONGHORN_NAMESPACE:-longhorn-system}"
NODE="${LONGHORN_NODE:-athanor-node-01}"
MIN_HEADROOM="${LONGHORN_HEADROOM_MIN_BYTES:-64424509440}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${LONGHORN_HEALTH_STATE_FILE:-$STATE_DIR/longhorn-health.state}"
NTFY_URL="${NTFY_URL:-}"

CRON=0
if [[ "${1:-}" == "--cron" ]]; then CRON=1; fi
if [[ "$CRON" == 1 && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode."
  exit 2
fi
command -v kubectl >/dev/null 2>&1 || { echo "ERROR: kubectl missing."; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "ERROR: python3 missing."; exit 2; }

say() { if [[ "$CRON" == 0 ]]; then echo "$*"; fi; }

SNAP="$(mktemp)"; trap 'rm -f "$SNAP"' EXIT

if ! kubectl -n "$NS" get volumes.longhorn.io -o json > "$SNAP" 2>/dev/null; then
  echo "ERROR: Longhorn volumes unreachable."
  exit 2
fi

# shellcheck disable=SC2016
readarray -t PROBE < <(python3 - "$SNAP" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
faulted=[]; unsched=[]
for v in d.get('items',[]):
    m=v['metadata']['name']; s=v.get('status',{})
    conds={c.get('type'):(c.get('status'),c.get('reason',''),c.get('message','')) for c in s.get('conditions',[])}
    if s.get('robustness')=='faulted':
        faulted.append(m)
    sc=conds.get('Scheduled',(None,'',''))
    if sc[0]=='False' and 'insufficient storage' in (sc[2] or ''):
        unsched.append(m)
print('FAULTED:'+','.join(sorted(faulted)))
print('UNSCHED:'+','.join(sorted(unsched)))
PY
)
FAULTED="${PROBE[0]#FAULTED:}"; UNSCHED="${PROBE[1]#UNSCHED:}"

NODE_JSON="$(mktemp)"; trap 'rm -f "$SNAP" "$NODE_JSON"' EXIT
if ! kubectl -n "$NS" get "node.longhorn.io/$NODE" -o json > "$NODE_JSON" 2>/dev/null; then
  echo "ERROR: Longhorn node unreachable."
  exit 2
fi
HEADROOM="$(python3 - "$NODE_JSON" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
ds=list(d['status']['diskStatus'].values())[0]
mx=int(ds.get('storageMaximum',0)); av=int(ds.get('storageAvailable',0)); sc=int(ds.get('storageScheduled',0))
rs=int(ds.get('storageReserved',0) or 0)
if not rs:
    import os
    rs=int(os.environ.get('LONGHORN_RESERVED_FALLBACK','0') or 0)
print((mx-rs)-sc)
PY
)" || { echo "ERROR: node diskStatus unparsable."; exit 2; }

VERDICT="GREEN"
[[ -n "$FAULTED" ]] && VERDICT="FAULTED"
[[ "$VERDICT" == "GREEN" && -n "$UNSCHED" ]] && VERDICT="UNSCHEDULABLE"
if [[ "$VERDICT" == "GREEN" && "$HEADROOM" -lt "$MIN_HEADROOM" ]]; then VERDICT="HEADROOM-LOW"; fi

DETAIL="faulted=$(echo "$FAULTED" | tr ',' ' ' | wc -w | tr -d ' ') unschedulable=$(echo "$UNSCHED" | tr ',' ' ' | wc -w | tr -d ' ') headroom_bytes=$HEADROOM"

say "Longhorn health: $VERDICT"
say "  $DETAIL"
[[ -n "$FAULTED" ]] && say "  faulted: $FAULTED"
[[ -n "$UNSCHED" ]] && say "  unschedulable: $UNSCHED"

PREV=""
[[ -f "$STATE_FILE" ]] && PREV="$(head -n 1 "$STATE_FILE" 2>/dev/null || true)"
{
  echo "$VERDICT"
  echo "$DETAIL"
} > "$STATE_FILE"

if [[ "$CRON" == 1 ]]; then
  if [[ "$VERDICT" != "$PREV" ]]; then
    MSG="Longhorn $PREV->$VERDICT: $DETAIL"
    [[ -n "$FAULTED" ]] && MSG="$MSG faulted: $FAULTED"
    curl -sS --max-time 15 -d "$MSG" -H "Title: longhorn-health $VERDICT" -H "Tags: warning,longhorn" "$NTFY_URL" >/dev/null
    echo "$MSG"
  fi
  exit 0
fi

exit 0
