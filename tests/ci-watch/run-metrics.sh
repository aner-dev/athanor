#!/usr/bin/env bash
# run-metrics.sh — offline, falsable suite for scripts/ci-run-metrics.sh.
#
# Convention: `bash tests/ci-watch/run-metrics.sh` (no credentials, no network).
# Drives the report-only watcher through the gt-metrics-fake and a deliberately
# malformed runs fixture; writes state only to a fresh system temp directory.
#
# Covers odd/tasks/ci-observability-hardening.md T8 + T10:
#   1. happy path exits 0, reports runs=4 and nonzero run-minutes
#   2. exactly one JSONL row with all required keys is appended
#   2b. three capability verdicts are INCOMPLETE with exact missing fields
#   2c. capability fields present in the fetched payload flip to MEASURABLE
#   3. missing timestamp exits 2 INCOMPLETE without appending a bogus row
#   4. API failure / unparsable payload also exit 2 INCOMPLETE, no row
#   5. read-only: no trigger/rerun/cancel/dispatch/mutate argv reaches the fake
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/ci-run-metrics.sh"
FAKE="$ROOT/tests/ci-watch/fakes/gt-metrics-fake"
REPO="forgejo_admin/athanor"
NOW=1763664000
SCRATCH="$(mktemp -d /tmp/ci-run-metrics.XXXXXX)"
trap 'rm -rf "$SCRATCH"' EXIT
GT_LOG="$SCRATCH/gt.log"
: >"$GT_LOG"

pass=0
fail=0
ok() { echo "  PASS: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1 (got: $2)"; fail=$((fail + 1)); }

run_metrics() {
  local mode="$1" state="$2" out rc
  out="$(cd "$ROOT" && env -i PATH="$PATH" CI_RUN_METRICS_GT="$FAKE" \
    GT_METRICS_CASE="$mode" GT_LOG="$GT_LOG" CI_RUN_METRICS_NOW="$NOW" \
    bash "$SCRIPT" --once --repo "$REPO" --state-file "$state" --window-hours 72 2>&1)"
  rc=$?
  printf '%s\n' "$out"
  return "$rc"
}

echo "=== ci-run-metrics suite (offline) ==="

# RED guard: before implementation the suite must fail loudly, never green.
if [ ! -f "$SCRIPT" ]; then
  echo "  FAIL: script exists (missing: $SCRIPT)"
  echo
  echo "=== Results: Pass=0 Fail=1 ==="
  echo "SOME RED"
  exit 1
fi

# --- 1: happy path ---
echo "--- 1: happy path, tolerant parsing of malformed event_payload ---"
STATE1="$SCRATCH/case1.jsonl"
out1="$(run_metrics fixture "$STATE1")"; rc1=$?
echo "$out1" | tail -4
[ "$rc1" = 0 ] && ok "1 exit 0" || bad "1 exit" "$rc1"
printf '%s' "$out1" | grep -q 'runs=4' && ok "1 summary runs=4" || bad "1 runs line" "$out1"
printf '%s' "$out1" | grep -q 'total_run_minutes=' && ok "1 summary has total_run_minutes" || bad "1 minutes line" "$out1"
minutes1="$(python3 -c 'import json,sys; print(json.loads(open(sys.argv[1]).readline())["total_run_minutes"])' "$STATE1" 2>/dev/null)" || minutes1="MISSING"
[ -n "$minutes1" ] && [ "$minutes1" != "0" ] && [ "$minutes1" != "MISSING" ] && ok "1 nonzero total_run_minutes ($minutes1)" || bad "1 minutes value" "$minutes1"

# --- 2: one JSONL row, exact required keys and computed values ---
echo "--- 2: state file row shape ---"
rows2="$(wc -l <"$STATE1" | tr -d ' ')"; [ "$rows2" = "1" ] && ok "2 exactly one row" || bad "2 row count" "$rows2"
python3 -c '
import json, sys
row = json.loads(open(sys.argv[1]).readline())
want = ["ts","window_hours","runs","runs_per_day","total_run_minutes","mean_minutes","p95_minutes","max_minutes","max_concurrent_runs","status_success","status_failure","status_cancelled","other_status","fallback_started_count","missing_timestamps","capabilities"]
assert sorted(row) == sorted(want), sorted(row)
checks = {"ts":1763664000,"runs":4,"total_run_minutes":130,"mean_minutes":32.5,"p95_minutes":50,"max_minutes":50,"max_concurrent_runs":2,"status_success":2,"status_failure":1,"status_cancelled":1,"other_status":0,"fallback_started_count":1,"missing_timestamps":0}
for key, value in checks.items(): assert row[key] == value, (key, row[key], value)
assert abs(row["runs_per_day"] - 1.333) < 0.001, row["runs_per_day"]
print("row ok")
' "$STATE1" >"$SCRATCH/row2.out" 2>&1
rc2=$?
[ "$rc2" = 0 ] && ok "2 all required keys and values" || bad "2 row validation" "$(tail -2 "$SCRATCH/row2.out")"
tail -1 "$SCRATCH/row2.out"

# --- 2b: T10 capability verdicts when the fetched payload lacks the fields ---
echo "--- 2b: capability verdicts (absent fields) ---"
python3 -c '
import json, sys
row = json.loads(open(sys.argv[1]).readline())
caps = row.get("capabilities")
assert isinstance(caps, dict), caps
want = {
    "billed_minutes": ["duration", "runner_id"],
    "cache_hit": ["cache", "cache_hit"],
    "step_failure": ["steps"],
}
assert sorted(caps) == sorted(want), sorted(caps)
for name, missing in want.items():
    assert caps[name] == {"status": "INCOMPLETE", "missing_fields": missing}, (name, caps.get(name))
blob = json.dumps(caps, separators=(",", ":"))
for forbidden in ("0", "null", "OK"):
    assert forbidden not in blob, (forbidden, blob)
print("capabilities exact")
' "$STATE1" >"$SCRATCH/caps2b.out" 2>&1
rc2b=$?
[ "$rc2b" = 0 ] && ok "2b three INCOMPLETE verdicts with exact missing fields" || bad "2b verdicts" "$(tail -2 "$SCRATCH/caps2b.out")"
tail -1 "$SCRATCH/caps2b.out"

lines2b=0
for expected in \
  'capability billed_minutes=INCOMPLETE missing=duration,runner_id' \
  'capability cache_hit=INCOMPLETE missing=cache,cache_hit' \
  'capability step_failure=INCOMPLETE missing=steps'; do
  printf '%s' "$out1" | grep -Fq -- "$expected" && lines2b=$((lines2b + 1))
done
[ "$lines2b" = 3 ] && ok "2b one compact human line per capability" || bad "2b human lines" "$lines2b/3"

# --- 2c: T10 fields present in the fetched payload -> MEASURABLE ---
echo "--- 2c: capability fields present -> MEASURABLE ---"
STATE2C="$SCRATCH/case2c.jsonl"
out2c="$(run_metrics with-capabilities "$STATE2C")"; rc2c=$?
echo "$out2c" | tail -3
[ "$rc2c" = 0 ] && ok "2c exit 0" || bad "2c exit" "$rc2c"
python3 -c '
import json, sys
row = json.loads(open(sys.argv[1]).readline())
caps = row["capabilities"]
for name in ("billed_minutes", "cache_hit", "step_failure"):
    assert caps[name] == {"status": "MEASURABLE", "missing_fields": []}, (name, caps[name])
print("all measurable")
' "$STATE2C" >"$SCRATCH/caps2c.out" 2>&1
rc2crow=$?
[ "$rc2crow" = 0 ] && ok "2c fields flip verdicts to MEASURABLE" || bad "2c verdicts" "$(tail -2 "$SCRATCH/caps2c.out")"
tail -1 "$SCRATCH/caps2c.out"
printf '%s' "$out2c" | grep -Fq 'capability billed_minutes=MEASURABLE missing=' && ok "2c human line MEASURABLE" || bad "2c human line" "$out2c"

# --- 3: missing timestamps -> INCOMPLETE, no bogus row ---
echo "--- 3: missing started/stopped is absence, not zero ---"
STATE3="$SCRATCH/case3.jsonl"
printf '%s\n' '{"sentinel": true}' >"$STATE3"
before3="$(cat "$STATE3")"
out3="$(run_metrics missing-ts "$STATE3")"; rc3=$?
echo "$out3" | tail -2
[ "$rc3" = 2 ] && ok "3 exit 2" || bad "3 exit" "$rc3"
printf '%s' "$out3" | grep -q 'INCOMPLETE' && ok "3 INCOMPLETE visible" || bad "3 INCOMPLETE" "$out3"
printf '%s' "$out3" | grep -q 'required timestamp/status fields absent' && ok "3 absence reason names missing fields" || bad "3 absence reason" "$out3"
after3="$(cat "$STATE3")"
[ "$after3" = "$before3" ] && ok "3 no zero row appended (state unchanged)" || bad "3 state changed" "$after3"

# --- 4: API failure -> INCOMPLETE, no state file ---
echo "--- 4a: API failure ---"
STATE4="$SCRATCH/case4.jsonl"
out4="$(run_metrics fail "$STATE4")"; rc4=$?
echo "$out4" | tail -1
[ "$rc4" = 2 ] && ok "4a exit 2" || bad "4a exit" "$rc4"
printf '%s' "$out4" | grep -q 'INCOMPLETE' && ok "4a INCOMPLETE visible" || bad "4a INCOMPLETE" "$out4"
[ ! -e "$STATE4" ] && ok "4a no state file created" || bad "4a state file exists" "present"

# --- 4b: unparsable payload -> INCOMPLETE, no state file ---
echo "--- 4b: unparsable payload ---"
STATE4B="$SCRATCH/case4b.jsonl"
out4b="$(run_metrics garbage "$STATE4B")"; rc4b=$?
echo "$out4b" | tail -1
[ "$rc4b" = 2 ] && ok "4b exit 2" || bad "4b exit" "$rc4b"
printf '%s' "$out4b" | grep -q 'INCOMPLETE' && ok "4b INCOMPLETE visible" || bad "4b INCOMPLETE" "$out4b"
printf '%s' "$out4b" | grep -q 'payload unparsable' && ok "4b unparsable reason" || bad "4b parse reason" "$out4b"
[ ! -e "$STATE4B" ] && ok "4b no state file created" || bad "4b state file exists" "present"

# --- 5: read-only argv, including the exact read route ---
echo "--- 5: read-only ---"
if grep -qiE 'trigger|rerun|retry|cancel|dispatch|mutat|queue|delete|update|edit' "$GT_LOG"; then
  bad "5 read-only" "$(tail -3 "$GT_LOG")"
else
  ok "5 read-only (no mutation argv reached fake)"
fi
grep -q 'api repos/forgejo_admin/athanor/actions/runs?limit=100' "$GT_LOG" && ok "5 read route logged" || bad "5 read route" "$(tail -3 "$GT_LOG")"

# --- 6: --help documents all accepted options ---
echo "--- 6: help text ---"
help6="$(cd "$ROOT" && bash "$SCRIPT" --help 2>&1)"; rc6=$?
if [ "$rc6" = 0 ]; then ok "6 --help exit 0"; else bad "6 --help exit" "$rc6"; fi
missing6=""
for flag in --once --repo --state-file --window-hours --help; do
  printf '%s' "$help6" | grep -q -- "$flag" || missing6="$missing6 $flag"
done
if [ -z "$missing6" ]; then ok "6 all options documented"; else bad "6 help flags" "$missing6"; fi

echo
echo "=== Results: Pass=$pass Fail=$fail ==="
if [ "$fail" -eq 0 ]; then echo "ALL GREEN"; exit 0; else echo "SOME RED"; exit 1; fi
