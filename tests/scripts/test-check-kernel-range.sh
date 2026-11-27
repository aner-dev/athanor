#!/usr/bin/env bash
# test-check-kernel-range.sh — fixtures-only test for scripts/check-kernel-range.sh.
# Everything happens in mktemp dirs; no repo writes.
set -euo pipefail

CHECK="scripts/check-kernel-range.sh"
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); echo "  ok: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

REPO="$(pwd)"
if [ ! -x "$REPO/$CHECK" ]; then bad "checker missing at $CHECK"; echo "RESULT: $FAIL failed, $PASS passed"; exit 1; fi

FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT

mkbase() { # $1 = file; $2 = accepted block (may be empty)
  cat > "$1" <<YAML
ranges:
  - cve: CVE-2026-98432
    introduced: "6.19"
    fixed: "7.2.10"
accepted:
$2
YAML
}

# $1 = description, $2 = expected exit, $3 = kernel, $4 = baseline
expect() {
  local desc="$1" want="$2" kernel="$3" base="$4" got=0
  ( bash "$REPO/$CHECK" --baseline "$base" --kernel "$kernel" >/dev/null 2>&1 ) || got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc (exit $got)"; else bad "$desc (want $want, got $got)"; fi
}

mkbase "$FIX/plain.yaml" ""
mkbase "$FIX/acc.yaml" '  - kernel: "7.1.9-artix1-2"
    cve: CVE-2026-98432
    reason: "pending"'

# 1. RED probe: vulnerable kernel, nothing accepted -> NEW
expect "vulnerable kernel without baseline entry is NEW" 1 "7.1.9-artix1-2" "$FIX/plain.yaml"
# 2. vulnerable kernel matching accepted entry -> clean
expect "accepted vulnerable kernel passes" 0 "7.1.9-artix1-2" "$FIX/acc.yaml"
# 3. fixed kernel, no accepted entries -> clean
expect "fixed kernel passes" 0 "7.3.4-arch1-2" "$FIX/plain.yaml"
# 4. fixed kernel with leftover accepted entry -> STALE
expect "leftover accepted entry after fix is STALE" 1 "7.3.4-arch1-2" "$FIX/acc.yaml"
# 5. range boundaries: introduced inclusive, fixed exclusive
expect "introduced boundary 6.19 is in range" 1 "6.19" "$FIX/plain.yaml"
expect "fixed boundary 7.2.10 is out of range" 0 "7.2.10" "$FIX/plain.yaml"
# 6. sarif artifact carries the rule id on NEW
( bash "$REPO/$CHECK" --baseline "$FIX/plain.yaml" --kernel "7.1.9-artix1-2" --sarif "$FIX/out.sarif" >/dev/null 2>&1 ) || true
if grep -q "kernel-cve-range" "$FIX/out.sarif" 2>/dev/null; then ok "sarif artifact carries rule id"; else bad "sarif artifact carries rule id"; fi
# 7. repo baseline documents the PENDING node state
if bash "$REPO/$CHECK" --baseline "$REPO/tests/security/kernel-range.yaml" --kernel "7.1.9-artix1-2" >/dev/null 2>&1; then
  ok "repo baseline accepts the PENDING node kernel"
else
  bad "repo baseline accepts the PENDING node kernel"
fi

# 8. regex chars in the measured kernel must not false-accept (exact-match guard:
#    old grep interpolated $MEASURED as regex, so '.' matched 'X'/'Y')
mkbase "$FIX/regex.yaml" '  - kernel: "7X1Y9-artix1-2"
    cve: CVE-2026-98432
    reason: "regex guard"'
expect "regex-char kernel does not false-accept" 1 "7.1.9-artix1-2" "$FIX/regex.yaml"

echo "RESULT: $FAIL failed, $PASS passed"
[ "$FAIL" -eq 0 ]
