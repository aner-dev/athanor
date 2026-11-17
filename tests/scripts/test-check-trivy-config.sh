#!/usr/bin/env bash
# test-check-trivy-config.sh — fixtures-only test for scripts/check-trivy-config.sh.
# Everything happens in mktemp dirs; no repo writes, trivy never invoked (--input).
set -euo pipefail

CHECK="scripts/check-trivy-config.sh"
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); echo "  ok: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

REPO="$(pwd)"
if [ ! -x "$REPO/$CHECK" ]; then bad "checker missing at $CHECK"; echo "RESULT: $FAIL failed, $PASS passed"; exit 1; fi

FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT

mkjson() { # $1 = file; $2 = Target; $3 = Misconfigurations array JSON (empty = no Results)
  if [ -z "${3:-}" ]; then
    printf '{"Results":[]}' > "$FIX/$1"
  else
    printf '{"Results":[{"Target":"%s","Misconfigurations":[%s]}]}' "$2" "$3" > "$FIX/$1"
  fi
}

HI='{"ID":"DS-0002","Severity":"HIGH","Title":"root user"}'
MED='{"ID":"KSV-0001","Severity":"MEDIUM","Title":"read-only fs"}'

cat > "$FIX/plain.yaml" <<'YAML'
scope:
  dir: apps
  severity: HIGH,CRITICAL
accepted:
YAML
cat > "$FIX/acc.yaml" <<'YAML'
scope:
  dir: apps
  severity: HIGH,CRITICAL
accepted:
  - id: DS-0002
    target: "forgejo-runner/Containerfile"
    severity: HIGH
    reason: "test"
YAML

mkjson "one-high.json" "apps/forgejo-runner/Containerfile" "$HI"
mkjson "one-med.json" "apps/forgejo-runner/Containerfile" "$MED"
mkjson "empty.json" ""

# $1 = description, $2 = expected exit, rest = checker args
expect() {
  local desc="$1" want="$2"; shift 2
  local got=0
  ( bash "$REPO/$CHECK" "$@" >/dev/null 2>&1 ) || got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc (exit $got)"; else bad "$desc (want $want, got $got)"; fi
}

# 1. RED probe: HIGH finding, nothing accepted -> NEW
expect "unaccepted HIGH finding is NEW" 1 --baseline "$FIX/plain.yaml" --input "$FIX/one-high.json"
# 2. accepted finding (suffix match: Target has apps/ prefix, baseline does not) -> clean
expect "accepted finding passes via suffix match" 0 --baseline "$FIX/acc.yaml" --input "$FIX/one-high.json"
# 3. MEDIUM finding filtered by default severity -> clean
expect "MEDIUM finding ignored under HIGH,CRITICAL" 0 --baseline "$FIX/plain.yaml" --input "$FIX/one-med.json"
# 4. empty report, no accepted entries -> clean
expect "empty report passes" 0 --baseline "$FIX/plain.yaml" --input "$FIX/empty.json"
# 5. leftover accepted entry after fix -> STALE
expect "leftover accepted entry is STALE" 1 --baseline "$FIX/acc.yaml" --input "$FIX/empty.json"
# 6. sarif artifact carries the rule id on NEW
( bash "$REPO/$CHECK" --baseline "$FIX/plain.yaml" --input "$FIX/one-high.json" --sarif "$FIX/out.sarif" >/dev/null 2>&1 ) || true
if grep -q "trivy-DS-0002" "$FIX/out.sarif" 2>/dev/null; then ok "sarif artifact carries rule id"; else bad "sarif artifact carries rule id"; fi
# 7. usage errors
expect "missing baseline is usage error" 2 --baseline "$FIX/nope.yaml" --input "$FIX/empty.json"
expect "unknown arg is usage error" 2 --baseline "$FIX/plain.yaml" --input "$FIX/empty.json" --bogus 1
# 8. repo baseline accepts both real trial findings (DS-0002 + KSV-0053)
cat > "$FIX/trial.json" <<'JSON'
{"Results":[{"Target":"forgejo-runner/Containerfile","Misconfigurations":[{"ID":"DS-0002","Severity":"HIGH","Title":"root user"}]},{"Target":"forgejo-runner/base/security/rbac.yaml","Misconfigurations":[{"ID":"KSV-0053","Severity":"HIGH","Title":"exec"}]}]}
JSON
expect "repo baseline accepts trial findings" 0 --baseline "$REPO/tests/security/trivy-config-accepted.yaml" --input "$FIX/trial.json"

echo "RESULT: $FAIL failed, $PASS passed"
[ "$FAIL" -eq 0 ]
