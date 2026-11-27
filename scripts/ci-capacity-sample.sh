#!/usr/bin/env bash
# ci-capacity-sample.sh — report-only capacity evidence for the 48h window.
#
# `capacity: 2 -> 3` was reverted in d22f5ac6f after load 24/12. This script
# records the evidence needed to retry it and fixes the verdict rule BEFORE
# observing the window, so the decision cannot be retuned to fit the data.
#
# Verdict rule:
#   INCOMPLETE (exit 2): state missing, <48 samples, or span <48h.
#   NO-GO      (exit 1): p95(load1) >= 10 on a 12-core host, max(load1) > 12,
#                        or swap-in/out increasing in 2+ consecutive intervals.
#   GO         (exit 0): none of the above; a capacity=3 trial is now allowed,
#                        still with immediate rollback on load/swap regression.
#
# State is local JSONL under $XDG_STATE_HOME/ci-capacity/samples.jsonl.
# It never writes to the cluster, never mints credentials and never pages.
#
# Usage:
#   scripts/ci-capacity-sample.sh --sample
#   scripts/ci-capacity-sample.sh --verdict
#
# Test seams (CI_CAPACITY_*): state file, proc paths, cores, job series and now.

set -euo pipefail

STATE_FILE="${CI_CAPACITY_STATE_FILE:-${XDG_STATE_HOME:-$HOME/.local/state}/ci-capacity/samples.jsonl}"
VMUI_URL="${VMUI_URL:-https://vmui.athanor.local}"
MODE=""

usage() {
  printf 'usage: %s --sample | --verdict\n' "${0##*/}" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sample) MODE="sample"; shift ;;
    --verdict) MODE="verdict"; shift ;;
    -h|--help) usage ;;
    *) usage ;;
  esac
done

[[ -n "$MODE" ]] || usage
command -v python3 >/dev/null 2>&1 || { printf 'ERROR: python3 missing\n' >&2; exit 2; }

metric() {
  local query="$1"
  local resp value
  resp="$(curl -sk --max-time 20 -G "${VMUI_URL}/api/v1/query" --data-urlencode "query=${query}" 2>/dev/null)" \
    || { printf 'ERROR: vmui unreachable\n' >&2; exit 2; }
  [[ -n "$resp" ]] || { printf 'ERROR: vmui empty response\n' >&2; exit 2; }
  value="$(printf '%s' "$resp" | python3 -c '
import json,sys
try:
    d=json.load(sys.stdin)
    r=d.get("data",{}).get("result",[])
    print(float(r[0]["value"][1]) if r else 0.0)
except Exception:
    sys.exit(1)
')" || { printf 'ERROR: vmui response unparsable\n' >&2; exit 2; }
  printf '%s\n' "$value"
}

if [[ "$MODE" == "sample" ]]; then
  LOADAVG_FILE="${CI_CAPACITY_PROC_LOADAVG:-/proc/loadavg}"
  VMSTAT_FILE="${CI_CAPACITY_PROC_VMSTAT:-/proc/vmstat}"
  TS="${CI_CAPACITY_NOW:-$(date +%s)}"
  read -r LOAD1 LOAD5 LOAD15 _ < "$LOADAVG_FILE"
  CORES="${CI_CAPACITY_CORES:-$(nproc)}"
  SWAP_IN="$(awk '$1 == "pswpin" {print $2}' "$VMSTAT_FILE")"
  SWAP_OUT="$(awk '$1 == "pswpout" {print $2}' "$VMSTAT_FILE")"
  [[ -n "$SWAP_IN" && -n "$SWAP_OUT" ]] || { printf 'ERROR: vmstat counters missing\n' >&2; exit 2; }

  if [[ -n "${CI_CAPACITY_JOB_CORES:-}" ]]; then
    JOB_CORES="$CI_CAPACITY_JOB_CORES"
  else
    JOB_CORES="$(metric 'sum(forgejo_ci_job_cpu_cores)')"
  fi
  if [[ -n "${CI_CAPACITY_JOBS:-}" ]]; then
    JOBS="$CI_CAPACITY_JOBS"
  else
    JOBS="$(metric 'sum(forgejo_ci_sampler_jobs)')"
  fi

  mkdir -p "$(dirname "$STATE_FILE")"
  printf '{"ts":%s,"load1":%s,"load5":%s,"load15":%s,"cores":%s,"swap_in_total":%s,"swap_out_total":%s,"job_cores":%s,"jobs":%s}\n' \
    "$TS" "$LOAD1" "$LOAD5" "$LOAD15" "$CORES" "$SWAP_IN" "$SWAP_OUT" "$JOB_CORES" "$JOBS" \
    >> "$STATE_FILE"
  printf 'sample: ts=%s load1=%s cores=%s job_cores=%s jobs=%s\n' \
    "$TS" "$LOAD1" "$CORES" "$JOB_CORES" "$JOBS"
  exit 0
fi

[[ -f "$STATE_FILE" ]] || { printf 'INCOMPLETE\n'; exit 2; }
python3 - "$STATE_FILE" <<'PY'
import json
import math
import sys
from pathlib import Path

rows = []
for line in Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
    if line.strip():
        rows.append(json.loads(line))

if len(rows) < 48 or (rows[-1]["ts"] - rows[0]["ts"]) < 48 * 3600:
    print("INCOMPLETE")
    sys.exit(2)

loads = sorted(r["load1"] for r in rows)
p95 = loads[math.ceil(0.95 * len(loads)) - 1]
max_load = loads[-1]
swap_intervals = sum(
    1 for a, b in zip(rows, rows[1:])
    if b["swap_in_total"] > a["swap_in_total"] or b["swap_out_total"] > a["swap_out_total"]
)

if p95 >= 10 or max_load > 12 or swap_intervals >= 2:
    print("NO-GO")
    sys.exit(1)

print("GO")
PY
