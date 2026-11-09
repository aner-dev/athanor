#!/usr/bin/env bash
# test-verdict — offline test for the Gateway L7 repro verdict table.
#
# WHAT it proves: the lane runner turns one captured observation (HTTP status,
# elapsed time, martian delta, src_valid_mark, guard presence) into exactly one
# verdict class, and it refuses to call a 503 "reproduced" unless the kernel
# counter moved with the trigger set. That refusal is the whole point: a 503
# with zero martians is a different bug and must never be reported as this one.
#
# WHY offline: CI has no cluster, and the verdict table is pure logic. The
# cluster half of the lane (tests/gateway-l7/run-k3d-l7.sh) stays a manual
# pre-merge lane; this test is the part that can be trusted mechanically.
#
# Usage: tests/gateway-l7/test-verdict.sh
# Exit: 0 all cases pass, 1 at least one failed.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RUNNER="$ROOT/scripts/gateway-l7-k3d-repro.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

passes=0
fails=0

# case <name> <expected-exit> <expected-stdout-substring> <stage> <observation>
case_() {
  local name="$1" want_rc="$2" want_out="$3" stage="$4" obs="$5"
  local obs_file="$TMP/obs.$RANDOM"
  printf '%s\n' "$obs" > "$obs_file"

  local out rc=0
  out="$("$RUNNER" --verdict-from "$obs_file" --stage "$stage" 2>&1)" || rc=$?

  if [ "$rc" -ne "$want_rc" ]; then
    printf 'FAIL %s: exit %s, want %s\n  output: %s\n' "$name" "$rc" "$want_rc" "$out"
    fails=$((fails + 1))
    return
  fi
  if ! printf '%s' "$out" | grep -qF -- "$want_out"; then
    printf 'FAIL %s: output missing %q\n  output: %s\n' "$name" "$want_out" "$out"
    fails=$((fails + 1))
    return
  fi
  printf 'PASS %s\n' "$name"
  passes=$((passes + 1))
}

# --- baseline: the lane's own health check must be green before any repro ---
case_ "baseline green expected" 0 "VERDICT: baseline_green" baseline \
"http_code=200
elapsed=0.01
martian_delta=0
src_valid_mark=0
guard_present=0"

case_ "baseline 503 fails the stage" 1 "VERDICT: red_reproduced" baseline \
"http_code=503
elapsed=5.00
martian_delta=4
src_valid_mark=1
guard_present=0"

# --- repro: the incident class is 503 + ~5s + martians + trigger present ---
case_ "repro requires trigger and martians" 1 "VERDICT: inconclusive" repro \
"http_code=503
elapsed=5.01
martian_delta=0
src_valid_mark=1
guard_present=0"

case_ "repro without trigger is not this bug" 1 "VERDICT: inconclusive" repro \
"http_code=503
elapsed=5.02
martian_delta=5
src_valid_mark=0
guard_present=0"

case_ "repro fast 4xx is not the 5s class" 1 "VERDICT: inconclusive" repro \
"http_code=404
elapsed=0.02
martian_delta=5
src_valid_mark=1
guard_present=0"

case_ "repro reproduced" 0 "VERDICT: red_reproduced" repro \
"http_code=503
elapsed=5.03
martian_delta=6
src_valid_mark=1
guard_present=0"

case_ "repro connection refused counts as the class" 0 "VERDICT: red_reproduced" repro \
"http_code=000
elapsed=5.00
martian_delta=3
src_valid_mark=1
guard_present=0"

# --- guard: recovery must be green AND the counter must stop moving ---
case_ "guard effective" 0 "VERDICT: guard_effective" guard \
"http_code=200
elapsed=0.02
martian_delta=0
src_valid_mark=1
guard_present=1"

case_ "guard that keeps dropping martians is not effective" 1 "VERDICT: inconclusive" guard \
"http_code=200
elapsed=0.02
martian_delta=2
src_valid_mark=1
guard_present=1"

case_ "guard absent cannot be declared effective" 1 "VERDICT: inconclusive" guard \
"http_code=200
elapsed=0.02
martian_delta=0
src_valid_mark=1
guard_present=0"

# --- cannot evaluate ---
case_ "missing field is unevaluable" 2 "VERDICT: cannot_evaluate" repro \
"http_code=503
elapsed=5.00"

case_ "garbage is unevaluable" 2 "VERDICT: cannot_evaluate" repro \
"not an observation"

empty="$TMP/missing"
rc=0
out="$("$RUNNER" --verdict-from "$empty" --stage repro 2>&1)" || rc=$?
if [ "$rc" -eq 2 ] && printf '%s' "$out" | grep -qF "VERDICT: cannot_evaluate"; then
  printf 'PASS missing observation file\n'; passes=$((passes + 1))
else
  printf 'FAIL missing observation file: exit %s output %s\n' "$rc" "$out"; fails=$((fails + 1))
fi

printf '\nPASS %s / FAIL %s\n' "$passes" "$fails"
[ "$fails" -eq 0 ]
