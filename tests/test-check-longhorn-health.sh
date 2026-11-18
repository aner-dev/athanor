#!/usr/bin/env bash
# tests/test-check-longhorn-health.sh — stubbed-source tests for the Longhorn
# plane watcher (scripts/check-longhorn-health.sh, odd/tasks/longhorn-plane-review.md
# T2 / S2).
#
# Convention: `bash tests/test-check-longhorn-health.sh` (same shape and
# placement as tests/test-check-runner-path.sh).
#
# Offline by construction: kubectl and curl are stubbed via a PATH override in a
# per-run mktemp dir, so no cluster and no network are touched. Every fixture is
# generated with json.dump in that same temp dir — never a committed JSON blob
# whose timestamps would age and flip the freshness verdicts. State isolation
# follows the script's LONGHORN_HEALTH_STATE_FILE override, one temp state file
# per case.
#
# What is pinned, one case per watcher contract rule
# (docs/conventions/watcher-scripts.md, watcher-author skill Hard Rules 2-6):
#   1. steady state (GREEN over GREEN) in --cron -> silent, exit 0, no push
#   2. verdict transition GREEN -> FAULTED -> loud ONCE (transition push + the
#      faulted volume name), then silent on the next identical run
#   3. source unreachable -> exit 2 with the named source (never a silent green)
#   4. SNAPSHOT-STALE on a volume that HAS a snapshot older than the floor
#   5. BACKUP-STALE on the same age test over backups
#   6. group drift: a NEW uncovered volume is pushed as a delta while the
#      standing ~42-volume backlog stays quiet (L4/L5 census)
#   7. NTFY_URL missing in --cron -> exit 2 (no topic, no push)
#   8. HEADROOM-LOW is the scheduling gate, not the `available` number
#   9. verbose mode still reports the verdict for a human
#
# Exit codes under test are the watcher standard: 0 = check completed (any
# verdict), 2 = state undetermined.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/check-longhorn-health.sh"

[[ -f "$SCRIPT" ]] || { echo "FAIL: watcher missing at $SCRIPT"; exit 1; }

SB="$(mktemp -d)"
trap 'rm -rf "$SB"' EXIT
mkdir -p "$SB/bin" "$SB/fix"

# ---- stubs: answer from fixtures, never touch a cluster or the network ------
cat > "$SB/bin/kubectl" <<'STUB'
#!/usr/bin/env bash
args="$*"
case "$args" in
  *volumes.longhorn.io*)
    [[ "${STUB_FAIL:-}" == "volumes" ]] && exit 1
    cat "${STUB_VOLUMES:?STUB_VOLUMES unset}"
    ;;
  *node.longhorn.io*)
    [[ "${STUB_FAIL:-}" == "node" ]] && exit 1
    cat "${STUB_NODE:?STUB_NODE unset}"
    ;;
  *snapshots.longhorn.io*)
    [[ "${STUB_FAIL:-}" == "snapshots" ]] && exit 1
    cat "${STUB_SNAPSHOTS:?STUB_SNAPSHOTS unset}"
    ;;
  *backups.longhorn.io*)
    [[ "${STUB_FAIL:-}" == "backups" ]] && exit 1
    cat "${STUB_BACKUPS:?STUB_BACKUPS unset}"
    ;;
  *recurringjobs.longhorn.io*)
    [[ "${STUB_FAIL:-}" == "recurringjobs" ]] && exit 1
    cat "${STUB_REJOBS:?STUB_REJOBS unset}"
    ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$SB/bin/kubectl"

cat > "$SB/bin/curl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${CURL_LOG:-/dev/null}"
exit 0
STUB
chmod +x "$SB/bin/curl"

export PATH="$SB/bin:$PATH"
export NTFY_URL="https://ntfy.sh/dummy-longhorn-topic"
export CURL_LOG="$SB/curl.log"
: > "$CURL_LOG"

# ---- fixture generators (no committed timestamps: they would age) ----------
gen_volumes() { # gen_volumes <file> <name:state:robustness:group> ...
  python3 - "$@" <<'PY'
import json, sys
out, specs = sys.argv[1], sys.argv[2:]
items = []
for spec in specs:
    name, state, rob, group = spec.split(":")
    labels = {}
    if group:
        labels["recurring-job-group.longhorn.io/%s" % group] = "enabled"
    items.append({"metadata": {"name": name, "labels": labels},
                  "status": {"state": state, "robustness": rob}})
json.dump({"items": items}, open(out, "w"))
PY
}

gen_node() { # gen_node <file> <maximum> <reserved> <scheduled> <available>
  python3 - "$@" <<'PY'
import json, sys
out, mx, rs, sc, av = sys.argv[1:6]
json.dump({"status": {"diskStatus": {"disk-1": {
    "storageMaximum": mx, "storageReserved": rs,
    "storageScheduled": sc, "storageAvailable": av}}}}, open(out, "w"))
PY
}

gen_objects() { # gen_objects <file> <age_days> <volume> ...
  python3 - "$@" <<'PY'
import json, sys
from datetime import datetime, timedelta, timezone
out, age, vols = sys.argv[1], float(sys.argv[2]), sys.argv[3:]
ts = (datetime.now(timezone.utc) - timedelta(days=age)).strftime("%Y-%m-%dT%H:%M:%SZ")
json.dump({"items": [{"metadata": {"name": "%s-%d" % (v, i), "creationTimestamp": ts},
                      "spec": {"volume": v}} for i, v in enumerate(vols)]}, open(out, "w"))
PY
}

gen_rejobs() { # gen_rejobs <file> <group> ...
  python3 - "$@" <<'PY'
import json, sys
out, groups = sys.argv[1], sys.argv[2:]
json.dump({"items": [{"metadata": {"name": "rj-%d" % i}, "spec": {"groups": [g]}}
                     for i, g in enumerate(groups)]}, open(out, "w"))
PY
}

# ---- shared steady-state fixture: 2 healthy volumes, fresh snapshots ------
FIX="$SB/fix"
gen_node    "$FIX/node-green.json" 500000000000 50000000000 10000000000 400000000000
gen_volumes "$FIX/vols-green.json" \
  "vol-a:attached:healthy:app-a" "vol-b:detached:healthy:app-a"
gen_objects "$FIX/snap-fresh.json" 0.5 vol-a vol-b
gen_objects "$FIX/bk-fresh.json"   1   vol-a vol-b
gen_rejobs  "$FIX/rj-app-a.json"   app-a

export STUB_VOLUMES="$FIX/vols-green.json"
export STUB_NODE="$FIX/node-green.json"
export STUB_SNAPSHOTS="$FIX/snap-fresh.json"
export STUB_BACKUPS="$FIX/bk-fresh.json"
export STUB_REJOBS="$FIX/rj-app-a.json"
unset STUB_FAIL

pass=0
check() { # check <label> <needle> <haystack>
  if grep -qF -- "$2" <<<"$3"; then
    pass=$((pass + 1)); echo "ok: $1"
  else
    echo "FAIL: $1 (missing [$2] in: $3)"; exit 1
  fi
}
check_absent() { # check_absent <label> <needle> <haystack>
  if grep -qF -- "$2" <<<"$3"; then
    echo "FAIL: $1 (unexpected [$2] in: $3)"; exit 1
  fi
  pass=$((pass + 1)); echo "ok: $1"
}
check_eq() { # check_eq <label> <expected> <actual>
  if [[ "$2" == "$3" ]]; then
    pass=$((pass + 1)); echo "ok: $1"
  else
    echo "FAIL: $1 (expected [$2], got [$3])"; exit 1
  fi
}

# seed_state <file> <verdict> [<default_only-csv>] — a state file as the watcher
# itself writes it (line 1 verdict, line 3 the uncovered-volume census).
seed_state() {
  printf '%s\nfaulted=0 unschedulable=0 headroom_bytes=400000000000\n' "$2" > "$1"
  printf 'default_only=%s\n' "${3:-}" >> "$1"
}
push_count() { grep -c "Title: longhorn-health" "${CURL_LOG:-/dev/null}" 2>/dev/null || true; }

run_watcher() { # run_watcher <state-file> [args...] -> OUT, RC
  local state="$1"; shift
  export LONGHORN_HEALTH_STATE_FILE="$state"
  if OUT="$(bash "$SCRIPT" "$@" 2>&1)"; then RC=0; else RC=$?; fi
}

# --- case 1: GREEN over GREEN in --cron -> silent, exit 0, no push ----------
S1="$SB/state1"; seed_state "$S1" GREEN ""
: > "$CURL_LOG"
run_watcher "$S1" --cron
check_eq "case1 exit 0 on a completed check" 0 "$RC"
check_eq "case1 silent on steady state in --cron" "" "$OUT"
check_eq "case1 no push on steady state" 0 "$(push_count)"
check "case1 state file records the verdict" "GREEN" "$(head -n 1 "$S1")"

# --- case 2: same run again (still GREEN) -> still silent -------------------
run_watcher "$S1" --cron
check_eq "case2 still silent on GREEN->GREEN" "" "$OUT"
check_eq "case2 still no push" 0 "$(push_count)"

# --- case 3: GREEN -> FAULTED -> loud once ----------------------------------
gen_volumes "$FIX/vols-faulted.json" \
  "vol-a:detached:faulted:app-a" "vol-b:detached:healthy:app-a"
S3="$SB/state3"; seed_state "$S3" GREEN ""
: > "$CURL_LOG"
export STUB_VOLUMES="$FIX/vols-faulted.json"
run_watcher "$S3" --cron
check_eq "case3 exit 0 on a completed check" 0 "$RC"
check "case3 pushes the transition" "Longhorn GREEN->FAULTED" "$OUT"
check "case3 names the faulted volume" "faulted: vol-a" "$OUT"
check_eq "case3 pushes exactly once" 1 "$(push_count)"
check "case3 state file records FAULTED" "FAULTED" "$(head -n 1 "$S3")"

# the identical next run must not re-push: alert once per transition
: > "$CURL_LOG"
run_watcher "$S3" --cron
check_eq "case3 second run silent (loud once)" "" "$OUT"
check_eq "case3 second run pushes nothing" 0 "$(push_count)"
export STUB_VOLUMES="$FIX/vols-green.json"

# --- case 4: source unreachable -> exit 2, named source ---------------------
S4="$SB/state4"; seed_state "$S4" GREEN ""
export STUB_FAIL=volumes
run_watcher "$S4" --cron
unset STUB_FAIL
check_eq "case4 exit 2 when the source is undetermined" 2 "$RC"
check "case4 names the unreachable source" "ERROR: Longhorn volumes unreachable." "$OUT"

# --- case 5: SNAPSHOT-STALE — snapshots exist but newest is past the floor --
gen_objects "$FIX/snap-old.json" 30 vol-a vol-b
S5="$SB/state5"; seed_state "$S5" GREEN ""
: > "$CURL_LOG"
export STUB_SNAPSHOTS="$FIX/snap-old.json"
run_watcher "$S5" --cron
check "case5 stale snapshots are a verdict" "SNAPSHOT-STALE" "$OUT"
check "case5 names the stale volume" "snapshot_stale: vol-a" "$OUT"
export STUB_SNAPSHOTS="$FIX/snap-fresh.json"

# --- case 6: BACKUP-STALE — same age test over backups ----------------------
gen_objects "$FIX/bk-old.json" 30 vol-a vol-b
S6="$SB/state6"; seed_state "$S6" GREEN ""
export STUB_BACKUPS="$FIX/bk-old.json"
export LONGHORN_BACKUP_MAX_AGE_DAYS=21
run_watcher "$S6" --cron
check "case6 stale backups are a verdict" "BACKUP-STALE" "$OUT"
check "case6 names the stale volume" "backup_stale: vol-a" "$OUT"
export STUB_BACKUPS="$FIX/bk-fresh.json"
unset LONGHORN_BACKUP_MAX_AGE_DAYS

# --- case 7: group drift is a DELTA, not a standing verdict -----------------
# prev census already knew vol-old as uncovered; vol-new is born uncovered now.
gen_volumes "$FIX/vols-drift.json" \
  "vol-a:attached:healthy:app-a" "vol-b:detached:healthy:app-a" \
  "vol-new:detached:healthy:" 
S7="$SB/state7"; seed_state "$S7" GREEN "vol-old"
: > "$CURL_LOG"
export STUB_VOLUMES="$FIX/vols-drift.json"
run_watcher "$S7" --cron
check "case7 new uncovered volume is pushed" "group drift" "$OUT"
check "case7 push names only the new volume" "new-uncovered: vol-new" "$OUT"
check_absent "case7 standing backlog does not become a verdict" "->" "$OUT"
check_eq "case7 exit 0 (drift is informational)" 0 "$RC"
export STUB_VOLUMES="$FIX/vols-green.json"

# --- case 8: NTFY_URL missing in --cron -> exit 2, no push ------------------
S8="$SB/state8"; seed_state "$S8" GREEN ""
: > "$CURL_LOG"
if OUT="$(env -u NTFY_URL bash "$SCRIPT" --cron 2>&1)"; then RC=0; else RC=$?; fi
check_eq "case8 exit 2 without NTFY_URL" 2 "$RC"
check "case8 says why" "NTFY_URL is required in --cron mode." "$OUT"
check_eq "case8 pushes nothing" 0 "$(push_count)"

# --- case 9: HEADROOM-LOW — (max - reserved) - scheduled under the floor ----
# 3GB of schedulable headroom while `available` alone looks like 100GB-ish.
gen_node "$FIX/node-tight.json" 100000000000 50000000000 47000000000 60000000000
S9="$SB/state9"; seed_state "$S9" GREEN ""
export STUB_NODE="$FIX/node-tight.json"
run_watcher "$S9"
check_eq "case9 exit 0 on a completed check" 0 "$RC"
check "case9 headroom arithmetic is the verdict" "Longhorn health: HEADROOM-LOW" "$OUT"
check_absent "case9 available bytes alone do not decide it" "Longhorn health: GREEN" "$OUT"
export STUB_NODE="$FIX/node-green.json"

# --- case 10: verbose mode still reports for a human ------------------------
S10="$SB/state10"
run_watcher "$S10"
check "case10 verbose reports the verdict" "Longhorn health: GREEN" "$OUT"
check "case10 verbose reports the volume census" "volumes by state:" "$OUT"

echo "PASS: $pass checks green"
