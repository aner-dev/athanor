#!/usr/bin/env bash
# Static consistency guard for post-merge Vaultwarden evidence.
# Contract: odd/tasks/vaultwarden-verify-harness.md S1/S5/S6/S11.
# Reads Markdown only: no cluster, no secret material, no live calls.
set -uo pipefail
cd "$(dirname "$0")/../.."

PLAN='odd/vaultwarden/testing-plan.md'
TRACKER='odd/tasks/vaultwarden-verify-harness.md'
fail=0

ok() { printf 'PASS %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fail=1; }

if grep -q 'W12 stays FAIL' "$PLAN"; then ok 'W12 recorded as FAIL'; else bad 'W12 FAIL missing'; fi
if grep -Eq 'NOT-RUN/UNAVAILABLE pending Hubble|rows needing Hubble' "$PLAN"; then bad 'W12 downgraded to UNAVAILABLE'; else ok 'W12 not downgraded'; fi
if grep -q 'W10-W16 keep their previous not-run' "$PLAN"; then bad 'W10 stale not-run'; else ok 'W10 not stale'; fi
if grep -q '| W10 .*403' "$PLAN"; then ok 'W10 measured 403 in plan'; else bad 'W10 evidence missing from plan'; fi
if grep -q '9 passed / 1 failed / 6 not-run' "$PLAN"; then ok 'assertion census matches'; else bad 'assertion census stale'; fi
if sed -n '/^- L10 /,/^- L11 /p' "$TRACKER" | grep -qi 'rollback'; then ok 'L10 names rollback'; else bad 'L10 rollback missing'; fi
if sed -n '/^- L11 /,/^- L12 /p' "$TRACKER" | grep -q '403'; then ok 'L11 records W10'; else bad 'L11 W10 evidence missing'; fi

exit "$fail"
