#!/usr/bin/env bash
# Durable self-test for tests/scripts/lib/contract-assert.sh.
# Proves key-indexed env assertions cannot be fooled by the same value under
# another key, and that counters/summary stay exact. No cluster or secrets.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
LIB="$ROOT/tests/scripts/lib/contract-assert.sh"

if [[ ! -f "$LIB" ]]; then
  printf 'FAIL assertion library missing: %s\n' "$LIB" >&2
  exit 1
fi

# shellcheck source=tests/scripts/lib/contract-assert.sh
source "$LIB"

TMP="$(mktemp -d /tmp/contract-assert-test-XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
FIXTURE="$TMP/env.yaml"
printf '%s\n' \
  'env:' \
  '  - name: HTTP_PROXY' \
  '    value: "http://proxy:8888"' \
  '  - name: OTHER_KEY' \
  '    value: "localhost"' \
  '  - name: NO_PROXY' \
  '    value: "http://proxy:8888"' >"$FIXTURE"

PREFIX_FIXTURE="$TMP/prefix-env.yaml"
printf '%s\n' \
  'env:' \
  '  - name: NO_PROXY_EXTRA' \
  '    value: "prefix-value"' \
  '  - name: NO_PROXY' \
  '    value: "target-value"' >"$PREFIX_FIXTURE"

failures=0
check() {
  if [[ "$2" == "$3" ]]; then
    printf 'PASS %s\n' "$1"
  else
    printf 'FAIL %s (got <%s>, want <%s>)\n' "$1" "$2" "$3" >&2
    failures=$((failures + 1))
  fi
}

contract_reset
assert_env_value 'exact match' HTTP_PROXY 'value: "http://proxy:8888"' "$FIXTURE" >"$TMP/out"
PASS_LINES="$(cat "$TMP/out")"
check 'exact match prints PASS' "$PASS_LINES" 'PASS exact match'
check 'exact match counter' "$CONTRACT_TOTAL" '1'
check 'exact match failure counter' "$CONTRACT_FAILURES" '0'

contract_reset
assert_env_value 'no false green' NO_PROXY 'value: "localhost"' "$FIXTURE" >"$TMP/out"
FALSE_GREEN="$(cat "$TMP/out")"
check 'value under another key cannot pass' \
  "$FALSE_GREEN" 'FAIL no false green (got value: "http://proxy:8888")'
check 'false-green run counts one failure' "$CONTRACT_FAILURES" '1'

contract_reset
assert_env_value 'exact key match' NO_PROXY 'value: "target-value"' "$PREFIX_FIXTURE" >"$TMP/out"
check 'prefixed key cannot supply value' "$(cat "$TMP/out")" 'PASS exact key match'
check 'prefixed key counters stay green' "$CONTRACT_FAILURES" '0'

contract_reset
assert_env_value 'missing key' ABSENT 'value: "x"' "$FIXTURE" >"$TMP/out"
MISSING="$(cat "$TMP/out")"
check 'missing key reports missing' "$MISSING" 'FAIL missing key (got <missing>)'

contract_reset
assert_has 'broad has' 'http://proxy:8888' "$FIXTURE" >/dev/null
assert_absent 'broad absent' 'docker.io/ginuerzh/gost' "$FIXTURE" >/dev/null
check 'broad helpers keep counting' "$CONTRACT_TOTAL" '2'
check 'broad helpers stay green' "$CONTRACT_FAILURES" '0'

contract_reset
assert_env_value 'planned fail' NO_PROXY 'value: "localhost"' "$FIXTURE" >"$TMP/out"
assert_summary 'contract-test' >>"$TMP/out" || true
SUMMARY="$(cat "$TMP/out")"
check 'summary exact' \
  "$SUMMARY" $'FAIL planned fail (got value: "http://proxy:8888")\ncontract-test: 1 assertions, 1 FAIL'

if [[ "$failures" -ne 0 ]]; then
  printf 'contract-assert lib self-test: %d FAIL\n' "$failures" >&2
  exit 1
fi
printf 'contract-assert lib self-test: PASS\n'
