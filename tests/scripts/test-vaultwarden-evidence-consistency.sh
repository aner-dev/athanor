#!/usr/bin/env bash
# Static consistency guard for post-merge Vaultwarden evidence.
# Contract: odd/tasks/vaultwarden-verify-harness.md S1/S5/S6/S11/S12.
# Reads Markdown only: no cluster, no secret material, no live calls.
set -uo pipefail
cd "$(dirname "$0")/../.."

PLAN='odd/vaultwarden/testing-plan.md'
TRACKER='odd/tasks/vaultwarden-verify-harness.md'
fail=0

ok() { printf 'PASS %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fail=1; }

# W12 is closed by the post-merge re-read: a residual FAIL/UNAVAILABLE claim
# contradicts the measured host identity and must fail the guard.
if grep -Eq 'W12 stays FAIL|W12 holds a measured FAIL|W12 is a measured FAIL|W12 FAIL until|W12 failed on the measured|NOT-RUN/UNAVAILABLE pending Hubble|rows needing Hubble' "$PLAN"; then
  bad 'residual W12 FAIL/UNAVAILABLE claim in plan'
else
  ok 'no residual W12 FAIL/UNAVAILABLE claim'
fi
if grep -Fq 'gateway hop is `reserved:host`, admitted by the workload CNP on 8080/TCP; not `world`' "$PLAN"; then
  ok 'W12 records the measured host identity'
else
  bad 'W12 host identity missing'
fi
if grep -q '4470 bytes / 50 packets' "$PLAN"; then
  ok 'W12 measured packet counts recorded'
else
  bad 'W12 packet counts missing'
fi
if grep -Eq '^\| W12 .*\*\*PASS\*\*' "$PLAN"; then
  ok 'W12 assertion row is PASS'
else
  bad 'W12 assertion row is not PASS'
fi
if grep -Eq '^\| F10 \|' "$PLAN"; then
  ok 'F10 post-merge fetch row present'
else
  bad 'F10 post-merge fetch row missing'
fi

# W10 stays measured and the census counts W12 as passed.
if grep -q 'W10-W16 keep their previous not-run' "$PLAN"; then bad 'W10 stale not-run'; else ok 'W10 not stale'; fi
if grep -q '| W10 .*403' "$PLAN"; then ok 'W10 measured 403 in plan'; else bad 'W10 evidence missing from plan'; fi
if grep -q '10 passed / 0 failed / 6 not-run' "$PLAN"; then ok 'assertion census matches'; else bad 'assertion census stale'; fi
if grep -q '9 passed / 1 failed / 6 not-run' "$PLAN"; then bad 'old assertion census still present'; else ok 'old assertion census absent'; fi

if sed -n '/^- L10 /,/^- L11 /p' "$TRACKER" | grep -qi 'rollback'; then ok 'L10 names rollback'; else bad 'L10 rollback missing'; fi
if sed -n '/^- L11 /,/^- L12 /p' "$TRACKER" | grep -q '403'; then ok 'L11 records W10'; else bad 'L11 W10 evidence missing'; fi

exit "$fail"
