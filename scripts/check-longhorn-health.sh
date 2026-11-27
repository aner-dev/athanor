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
#   4. SNAPSHOT-STALE: a volume that HAS snapshots but whose NEWEST snapshot is
#      older than LONGHORN_SNAPSHOT_MAX_AGE_DAYS. This is the shape a dead
#      RecurringJob hides behind: the job still renders as `Scheduled`, its
#      group still exists as an object, and nothing turns red — the only
#      observable is that the snapshots stopped arriving. The floor defaults to
#      the repo norm's retain horizon (daily snapshot, retain 7 —
#      docs/conventions/longhorn-recurring-jobs.md), so one missed week is the
#      finding. Volumes with ZERO snapshots are counted in the inventory but are
#      deliberately NOT a verdict: fleet-wide coverage is the S3 lane's standing
#      census, and a watcher that pages for it every run is permanently loud and
#      stops being read.
#   5. BACKUP-STALE: the same age test on `backups.longhorn.io`, floor
#      LONGHORN_BACKUP_MAX_AGE_DAYS (default 21 = three missed weeks against the
#      weekly/retain-4 norm). A backup that stopped shipping is worse than a
#      stale snapshot: the offsite copy is the only one that survives the disk.
#   6. ATTACHED-INVENTORY + GROUP-DRIFT (informational, delta-pushed): how many
#      volumes are attached vs detached (by `state` and `robustness`), how many
#      snapshots/backups exist per volume, and where membership stands.
#      Membership truth is the `recurring-job-group.longhorn.io/<group>=enabled`
#      label on the LIVE Volume CR — a PVC label or annotation does NOT enroll
#      the volume (docs/conventions/longhorn-recurring-jobs.md §Wiring step 2,
#      measured 2026-11-13). Reported: volumes whose only group is `default`
#      (uncovered — every job group targets `<app>`, and a `default`-group job is
#      forbidden because it would snapshot the whole fleet), declared groups with
#      ZERO members (a job that schedules forever and protects nothing, silently),
#      and group labels with no matching job. Drift is a DELTA push, never a
#      standing verdict: a NEW uncovered volume is the event worth a buzz (a fresh
#      volume was born without protection), while the standing ~42-volume backlog
#      is the S3 lane's census and would page the same person forever.
#
# WHY IT LIVES ON THE WORKSTATION
#   docs/conventions/watcher-scripts.md: reporters, never gates; workstation cron
#   against the long-lived checkout, never a worktree, never in-cluster. The push
#   goes to an EXTERNAL ntfy topic so the alert survives a gateway outage.
#   Snapshot/backup age and group membership have NO verified per-object series in
#   Longhorn 1.12 `longhorn-manager` /metrics (see the N/A notes in
#   infrastructure/controllers/core/storage/longhorn/base/observability/rule.yaml),
#   so this script — reading the CRs — is the only source for those signals.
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
#   LONGHORN_SNAPSHOT_MAX_AGE_DAYS  newest-snapshot age floor per volume (default 7).
#   LONGHORN_BACKUP_MAX_AGE_DAYS    newest-backup age floor per volume (default 21).
#   LONGHORN_HEALTH_STATE_FILE      override the state file location (tests use a temp file).
# State file (line 1 is the verdict):
#   <VERDICT>
#   faulted=<n> unschedulable=<n> headroom_bytes=<n> attached=<n> … group_orphans=<n>
#   default_only=<volume>,<volume>,…
# Exit codes (watcher standard): 0 = check completed (any verdict); 2 = state
# could not be determined (kubectl missing, API unreachable, output unparsable).

set -euo pipefail

NS="${LONGHORN_NAMESPACE:-longhorn-system}"
NODE="${LONGHORN_NODE:-athanor-node-01}"
MIN_HEADROOM="${LONGHORN_HEADROOM_MIN_BYTES:-64424509440}"
SNAP_MAX_AGE_DAYS="${LONGHORN_SNAPSHOT_MAX_AGE_DAYS:-7}"
BACKUP_MAX_AGE_DAYS="${LONGHORN_BACKUP_MAX_AGE_DAYS:-21}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${LONGHORN_HEALTH_STATE_FILE:-$STATE_DIR/longhorn-health.state}"
NTFY_URL="${NTFY_URL:-}"

for v in "$MIN_HEADROOM" "$SNAP_MAX_AGE_DAYS" "$BACKUP_MAX_AGE_DAYS"; do
  [[ "$v" =~ ^[0-9]+$ ]] || { echo "ERROR: numeric env var expected, got '$v'."; exit 2; }
done
SNAP_MAX_AGE_S=$((SNAP_MAX_AGE_DAYS * 86400))
BACKUP_MAX_AGE_S=$((BACKUP_MAX_AGE_DAYS * 86400))

CRON=0
if [[ "${1:-}" == "--cron" ]]; then CRON=1; fi
if [[ "$CRON" == 1 && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode."
  exit 2
fi
command -v kubectl >/dev/null 2>&1 || { echo "ERROR: kubectl missing."; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "ERROR: python3 missing."; exit 2; }

say() { if [[ "$CRON" == 0 ]]; then echo "$*"; fi; }

# csv_count <csv> — number of entries in a comma-separated list (0 when empty).
csv_count() {
  local csv="$1"
  if [[ -z "$csv" ]]; then echo 0; else tr ',' '\n' <<<"$csv" | wc -l | tr -d ' '; fi
}
# fmt_age <seconds> — compact human age; -1/empty means "none".
fmt_age() {
  local s="${1:--1}"
  if [[ ! "$s" =~ ^[0-9]+$ ]]; then echo "none"; return; fi
  local d=$((s / 86400)) h=$(((s % 86400) / 3600)) m=$(((s % 3600) / 60))
  if ((d > 0)); then echo "${d}d${h}h"; elif ((h > 0)); then echo "${h}h${m}m"; else echo "${m}m"; fi
}

SNAP="$(mktemp)"; NODE_JSON="$(mktemp)"; SNAPSHOTS_JSON="$(mktemp)"
BACKUPS_JSON="$(mktemp)"; REJOBS_JSON="$(mktemp)"; INV_FILE="$(mktemp)"
trap 'rm -f "$SNAP" "$NODE_JSON" "$SNAPSHOTS_JSON" "$BACKUPS_JSON" "$REJOBS_JSON" "$INV_FILE"' EXIT

if ! kubectl -n "$NS" get volumes.longhorn.io -o json > "$SNAP" 2>/dev/null; then
  echo "ERROR: Longhorn volumes unreachable."
  exit 2
fi

# shellcheck disable=SC2016
if ! python3 - "$SNAP" > "$INV_FILE" 2>/dev/null <<'PY'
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
then
  echo "ERROR: Longhorn volumes unparsable."
  exit 2
fi
readarray -t PROBE < "$INV_FILE"
if [[ "${#PROBE[@]}" -lt 2 ]]; then
  echo "ERROR: Longhorn volume probe incomplete."
  exit 2
fi
FAULTED="${PROBE[0]#FAULTED:}"; UNSCHED="${PROBE[1]#UNSCHED:}"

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

# Snapshots / backups / recurring jobs. Each is its own incident class, so each
# unreachable source is reported by name instead of folding into one silence.
if ! kubectl -n "$NS" get snapshots.longhorn.io -o json > "$SNAPSHOTS_JSON" 2>/dev/null; then
  echo "ERROR: Longhorn snapshots unreachable."
  exit 2
fi
if ! kubectl -n "$NS" get backups.longhorn.io -o json > "$BACKUPS_JSON" 2>/dev/null; then
  echo "ERROR: Longhorn backups unreachable."
  exit 2
fi
if ! kubectl -n "$NS" get recurringjobs.longhorn.io -o json > "$REJOBS_JSON" 2>/dev/null; then
  echo "ERROR: Longhorn recurring jobs unreachable."
  exit 2
fi

declare -A INV=()
# Written to a file first: process substitution does not propagate python's exit
# status, and a crashed inventory would otherwise report zeros as health.
if ! python3 - "$SNAP" "$SNAPSHOTS_JSON" "$BACKUPS_JSON" "$REJOBS_JSON" \
       "$SNAP_MAX_AGE_S" "$BACKUP_MAX_AGE_S" > "$INV_FILE" 2>/dev/null <<'PY'
import json,sys
from datetime import datetime, timezone

vol_p, snap_p, bk_p, rj_p = sys.argv[1:5]
snap_floor = float(sys.argv[5]); bk_floor = float(sys.argv[6])
now = datetime.now(timezone.utc).timestamp()
GROUP_PREFIX = "recurring-job-group.longhorn.io/"

def items(path):
    with open(path) as fh:
        return json.load(fh).get("items") or []

def age_seconds(obj):
    """Age of the object from metadata.creationTimestamp (never a guessed status field)."""
    ts = (obj.get("metadata") or {}).get("creationTimestamp")
    if not ts:
        return None
    for fmt in ("%Y-%m-%dT%H:%M:%S%z", "%Y-%m-%dT%H:%M:%S.%f%z"):
        try:
            return now - datetime.strptime(ts.replace("Z", "+0000"), fmt).timestamp()
        except ValueError:
            continue
    return None

def obj_volume(obj):
    """Owning volume of a Snapshot/Backup: spec first, then the Longhorn label.

    Unresolvable objects are counted under `unknown` rather than dropped, so an
    attribution change downstream shows up as a number instead of a silent loss.
    """
    spec = obj.get("spec") or {}
    status = obj.get("status") or {}
    labels = (obj.get("metadata") or {}).get("labels") or {}
    for cand in (spec.get("volume"), status.get("volumeName"), labels.get("longhornvolume")):
        if cand:
            return cand
    return "unknown"

out = []
def emit(key, val):
    out.append("%s=%s" % (key, val))

def csv(seq):
    return ",".join(str(x) for x in seq)

vols = items(vol_p)
state_counts = {}
rob_counts = {}
group_members = {}
default_only = []
for v in vols:
    status = v.get("status") or {}
    state = status.get("state") or "unknown"
    rob = status.get("robustness") or "unknown"
    state_counts[state] = state_counts.get(state, 0) + 1
    rob_counts[rob] = rob_counts.get(rob, 0) + 1
    labels = (v.get("metadata") or {}).get("labels") or {}
    groups = sorted(k[len(GROUP_PREFIX):] for k in labels if k.startswith(GROUP_PREFIX))
    for g in groups:
        group_members[g] = group_members.get(g, 0) + 1
    if not groups or groups == ["default"]:
        default_only.append((v.get("metadata") or {}).get("name", ""))

emit("volumes_total", len(vols))
emit("state_attached", state_counts.get("attached", 0))
emit("state_detached", state_counts.get("detached", 0))
fmt_counts = lambda d: csv("%s:%d" % (k, d[k]) for k in sorted(d, key=lambda k: (-d[k], k)))
emit("state_counts", fmt_counts(state_counts))
emit("robustness_counts", fmt_counts(rob_counts))

# --- snapshot / backup inventory + freshness (per volume) --------------------
def human_age(seconds):
    if seconds is None:
        return "none"
    s = int(seconds)
    d, h, m = s // 86400, (s % 86400) // 3600, (s % 3600) // 60
    if d:
        return "%dd%dh" % (d, h)
    if h:
        return "%dh%dm" % (h, m)
    return "%dm" % m

def inventory(path, prefix, floor):
    """Per-volume count + newest/oldest age for one object kind.

    Age comes from metadata.creationTimestamp only (the same field every k8s
    object carries), never a guessed Longhorn status field. `stale` is the
    finding that matters: a volume that HAS these objects but whose newest one
    is older than the floor has silently stopped being protected.
    """
    per_vol = {}
    newest_per_vol = {}
    oldest_per_vol = {}
    unattributed = 0
    for obj in items(path):
        vol = obj_volume(obj)
        if vol == "unknown":
            unattributed += 1
            continue
        per_vol[vol] = per_vol.get(vol, 0) + 1
        age = age_seconds(obj)
        if age is not None:
            cur_min = newest_per_vol.get(vol)
            newest_per_vol[vol] = age if cur_min is None else min(cur_min, age)
            cur_max = oldest_per_vol.get(vol)
            oldest_per_vol[vol] = age if cur_max is None else max(cur_max, age)
    stale = sorted(v for v, a in newest_per_vol.items() if a > floor)
    emit(prefix + "_total", sum(per_vol.values()))
    emit(prefix + "_volumes", len(per_vol))
    emit(prefix + "_unattributed", unattributed)
    emit(prefix + "_newest_age",
         int(min(newest_per_vol.values())) if newest_per_vol else -1)
    emit(prefix + "_oldest_age",
         int(max(oldest_per_vol.values())) if oldest_per_vol else -1)
    emit(prefix + "_stale_n", len(stale))
    emit(prefix + "_stale", csv(stale))
    emit(prefix + "_per_volume",
         csv("%s:%d" % (v, per_vol[v]) for v in sorted(per_vol, key=lambda k: (-per_vol[k], k))))
    emit(prefix + "_table",
         " ".join("%s(%d, newest %s, oldest %s)" % (
             v, per_vol[v],
             human_age(newest_per_vol.get(v)), human_age(oldest_per_vol.get(v)))
             for v in sorted(per_vol, key=lambda k: (-per_vol[k], k))))

inventory(snap_p, "snapshot", snap_floor)
inventory(bk_p, "backup", bk_floor)

# --- group membership (volume label truth vs declared RecurringJob groups) ---
declared = set()
for rj in items(rj_p):
    for g in ((rj.get("spec") or {}).get("groups") or []):
        declared.add(g)
declared.discard("default")  # a default-group job is forbidden (whole-fleet snapshots)
labelled = sorted(g for g in group_members if g != "default")
orphans = sorted(g for g in declared if group_members.get(g, 0) == 0)
label_orphans = sorted(g for g in labelled if g not in declared)

emit("group_default_only_n", len(default_only))
emit("group_default_only", csv(sorted(default_only)))
emit("group_declared_n", len(declared))
emit("group_members_n", len(labelled))
emit("group_orphans_n", len(orphans))
emit("group_orphans", csv(orphans))
emit("group_label_orphans_n", len(label_orphans))
emit("group_label_orphans", csv(label_orphans))

print("\n".join(out))
PY
then
  echo "ERROR: Longhorn inventory unparsable."
  exit 2
fi
while IFS='=' read -r key val; do
  [[ -n "$key" ]] && INV["$key"]="$val"
done < "$INV_FILE"
if [[ -z "${INV[volumes_total]:-}" ]]; then
  echo "ERROR: Longhorn inventory incomplete (no volume count)."
  exit 2
fi

SNAP_STALE_N="${INV[snapshot_stale_n]:-0}"
BACKUP_STALE_N="${INV[backup_stale_n]:-0}"

VERDICT="GREEN"
[[ -n "$FAULTED" ]] && VERDICT="FAULTED"
[[ "$VERDICT" == "GREEN" && -n "$UNSCHED" ]] && VERDICT="UNSCHEDULABLE"
if [[ "$VERDICT" == "GREEN" && "$HEADROOM" -lt "$MIN_HEADROOM" ]]; then VERDICT="HEADROOM-LOW"; fi
if [[ "$VERDICT" == "GREEN" && "$SNAP_STALE_N" -gt 0 ]]; then VERDICT="SNAPSHOT-STALE"; fi
if [[ "$VERDICT" == "GREEN" && "$BACKUP_STALE_N" -gt 0 ]]; then VERDICT="BACKUP-STALE"; fi

DETAIL="faulted=$(csv_count "$FAULTED") unschedulable=$(csv_count "$UNSCHED") headroom_bytes=$HEADROOM"
DETAIL="$DETAIL attached=${INV[state_attached]:-0} detached=${INV[state_detached]:-0}"
DETAIL="$DETAIL snapshots=${INV[snapshot_total]:-0} snapshot_volumes=${INV[snapshot_volumes]:-0} snapshot_stale=$SNAP_STALE_N"
DETAIL="$DETAIL backups=${INV[backup_total]:-0} backup_volumes=${INV[backup_volumes]:-0} backup_stale=$BACKUP_STALE_N"
DETAIL="$DETAIL group_default_only=${INV[group_default_only_n]:-0} group_orphans=${INV[group_orphans_n]:-0} group_label_orphans=${INV[group_label_orphans_n]:-0}"

say "Longhorn health: $VERDICT"
say "  $DETAIL"
[[ -n "$FAULTED" ]] && say "  faulted: $FAULTED"
[[ -n "$UNSCHED" ]] && say "  unschedulable: $UNSCHED"
say "  volumes by state: ${INV[state_counts]:-none} | by robustness: ${INV[robustness_counts]:-none}"
say "  snapshots: ${INV[snapshot_total]:-0} across ${INV[snapshot_volumes]:-0} volume(s), newest $(fmt_age "${INV[snapshot_newest_age]:--1}") oldest $(fmt_age "${INV[snapshot_oldest_age]:--1}") (floor ${SNAP_MAX_AGE_DAYS}d, unattributed ${INV[snapshot_unattributed]:-0})"
say "  backups: ${INV[backup_total]:-0} across ${INV[backup_volumes]:-0} volume(s), newest $(fmt_age "${INV[backup_newest_age]:--1}") oldest $(fmt_age "${INV[backup_oldest_age]:--1}") (floor ${BACKUP_MAX_AGE_DAYS}d, unattributed ${INV[backup_unattributed]:-0})"
[[ -n "${INV[snapshot_table]:-}" ]] && say "  snapshots per volume: ${INV[snapshot_table]}"
[[ -n "${INV[backup_table]:-}" ]] && say "  backups per volume: ${INV[backup_table]}"
say "  groups: default-only=${INV[group_default_only_n]:-0}/${INV[volumes_total]:-0} labelled=${INV[group_members_n]:-0} declared=${INV[group_declared_n]:-0} orphan-groups=${INV[group_orphans_n]:-0} label-orphans=${INV[group_label_orphans_n]:-0}"
[[ -n "${INV[group_orphans]:-}" ]] && say "  orphan groups (no volume member): ${INV[group_orphans]}"
[[ -n "${INV[group_label_orphans]:-}" ]] && say "  group labels with no job: ${INV[group_label_orphans]}"
[[ -n "${INV[snapshot_stale]:-}" ]] && say "  snapshot-stale volumes: ${INV[snapshot_stale]}"
[[ -n "${INV[backup_stale]:-}" ]] && say "  backup-stale volumes: ${INV[backup_stale]}"

PREV=""
PREV_DEFAULT_ONLY=""
if [[ -f "$STATE_FILE" ]]; then
  PREV="$(head -n 1 "$STATE_FILE" 2>/dev/null || true)"
  PREV_DEFAULT_ONLY="$(awk 'NR==3' "$STATE_FILE" 2>/dev/null || true)"
fi

# Drift = a volume that is uncovered NOW and was not in the previous state file.
NEW_UNCOVERED=""
if [[ -n "${INV[group_default_only]:-}" ]]; then
  declare -A PREV_SEEN=()
  IFS=',' read -r -a prev_vols <<<"${PREV_DEFAULT_ONLY#default_only=}"
  for p in "${prev_vols[@]}"; do [[ -n "$p" ]] && PREV_SEEN["$p"]=1; done
  IFS=',' read -r -a cur_vols <<<"${INV[group_default_only]}"
  for c in "${cur_vols[@]}"; do
    if [[ -n "$c" && -z "${PREV_SEEN[$c]:-}" ]]; then NEW_UNCOVERED+="$c,"; fi
  done
  NEW_UNCOVERED="${NEW_UNCOVERED%,}"
fi

mkdir -p "$(dirname "$STATE_FILE")" 2>/dev/null || true
{
  echo "$VERDICT"
  echo "$DETAIL"
  echo "default_only=${INV[group_default_only]:-}"
} > "$STATE_FILE"

if [[ "$CRON" == 1 ]]; then
  MSG=""
  if [[ "$VERDICT" != "$PREV" ]]; then
    MSG="Longhorn $PREV->$VERDICT: $DETAIL"
    [[ -n "$FAULTED" ]] && MSG="$MSG faulted: $FAULTED"
    [[ -n "$UNSCHED" ]] && MSG="$MSG unschedulable: $UNSCHED"
    [[ -n "${INV[snapshot_stale]:-}" ]] && MSG="$MSG snapshot_stale: ${INV[snapshot_stale]}"
    [[ -n "${INV[backup_stale]:-}" ]] && MSG="$MSG backup_stale: ${INV[backup_stale]}"
  elif [[ -n "$NEW_UNCOVERED" ]]; then
    MSG="Longhorn $VERDICT (group drift): $DETAIL new-uncovered: $NEW_UNCOVERED"
  fi
  if [[ -n "$MSG" ]]; then
    curl -sS --max-time 15 -d "$MSG" -H "Title: longhorn-health $VERDICT" -H "Tags: warning,longhorn" "$NTFY_URL" >/dev/null
    echo "$MSG"
  fi
  exit 0
fi

exit 0
