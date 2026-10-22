#!/bin/bash
# Guardrail for scripts/check-odd-plan.sh: a large '## Log' section must not
# make the shape check race.
#
# Bug background: under `set -euo pipefail`, `printf '%s\n' "$VAR" | grep -q`
# lets the early-exiting `grep -q` SIGPIPE the `printf` producer once $VAR is
# large enough (a tracker with a big ## Log). pipefail turns that into rc=141
# and the `!` inverts it into a FALSE shape failure. The failure is a race on
# pipe buffer volume, not content: the same file stubbed to a 40-char Log entry
# passes, the same content split over 3 lines fails, and `grep -c` shows the
# rule itself matches.
#
# This fixture builds a plan whose '## Log' is >= 8 KB (larger than the default
# 64 KB pipe buffer is NOT needed: SIGPIPE races occur as soon as the writer
# outlives the reader's early exit, and 8 KB comfortably triggers flapping on
# this machine), runs the shape check ~20 consecutive times, and fails if ANY
# single run disagrees with the others. A guardrail's red must be a fact, not
# a race.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CHECK="$REPO_ROOT/scripts/check-odd-plan.sh"
RUNS="${RUNS:-20}"
MIN_LOG_BYTES="${MIN_LOG_BYTES:-131072}"

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

plan="$tmpdir/plan.md"
{
  echo "Fix the ODD plan-shape gate SIGPIPE."
  echo ""
  echo "Branch \`ci/odd-plan-gate-sigpipe\`."
  echo ""
  echo "## Specs (verbatim, user)"
  echo ""
  echo "- **S1** remove the producer PROCESS from every pipeline so no writer can be SIGPIPE'd"
  echo ""
  echo "## Tasks"
  echo ""
  echo "- T1 S1 Route: inline — fix the gate"
  echo ""
  echo "## Log"
  echo ""
  echo "- L1 Fix a bug in the ODD plan-shape gate. Direct mode: short work."
  # Pad the Log well past $MIN_LOG_BYTES so the pipe write in the gate can
  # outlive grep -q's early exit.
  filler="Log filler line for SIGPIPE race coverage: 0123456789abcdefghijklmnopqrstuvwxyz"
  bytes=0
  i=0
  while [ "$bytes" -lt "$MIN_LOG_BYTES" ]; do
    i=$((i + 1))
    line="- L2 filler $i $filler"
    echo "$line"
    bytes=$((bytes + ${#line} + 1))
  done
} > "$plan"

# Sanity: the Log really is >= $MIN_LOG_BYTES.
logsize="$(awk '/^## /{s=1; next} s' "$plan" | wc -c)"
if [ "$logsize" -lt "$MIN_LOG_BYTES" ]; then
  echo "FAIL: fixture built a Log of only ${logsize} bytes (need >= $MIN_LOG_BYTES)" >&2
  exit 1
fi

# Baseline run decides the expected verdict; every other run must agree.
expected=""
flaps=0
for i in $(seq 1 "$RUNS"); do
  rc=0
  out="$(bash "$CHECK" "$plan" 2>&1)" || rc=$?
  verdict="pass"
  [ "$rc" -eq 0 ] || verdict="fail"
  if [ -z "$expected" ]; then
    expected="$verdict"
    if [ "$verdict" = "fail" ]; then
      echo "FAIL: run 1 of $RUNS failed on a shape-valid plan (rc=$rc):" >&2
      echo "$out" >&2
      echo "FAIL: the gate is SIGPIPE-racy on a large '## Log' (this is the RED state)" >&2
      exit 1
    fi
  elif [ "$verdict" != "$expected" ]; then
    flaps=$((flaps + 1))
    echo "FAIL: run $i of $RUNS disagreed with run 1 (expected $expected, got $verdict, rc=$rc):" >&2
    echo "$out" >&2
  fi
done

if [ "$flaps" -gt 0 ]; then
  echo "FAIL: $flaps of $RUNS runs disagreed with the others on a shape-valid plan" >&2
  exit 1
fi

echo "test-check-odd-plan-sigpipe: PASS ($RUNS/$RUNS runs agree, Log ${logsize} bytes)"
