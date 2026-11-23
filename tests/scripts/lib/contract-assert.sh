#!/usr/bin/env bash
# Shared assertion counters for offline contract scripts.
# Usage: source this file, call contract_reset, assert_*, then assert_summary.
# Output stays compatible with existing contract scripts:
#   PASS <label> / FAIL <label> / <name>: N assertions, M FAIL
# No git history, cluster access or secret material is read here.

CONTRACT_TOTAL=0
CONTRACT_FAILURES=0

contract_reset() {
  CONTRACT_TOTAL=0
  CONTRACT_FAILURES=0
}

pass() {
  CONTRACT_TOTAL=$((CONTRACT_TOTAL + 1))
  printf 'PASS %s\n' "$1"
}

fail() {
  CONTRACT_TOTAL=$((CONTRACT_TOTAL + 1))
  CONTRACT_FAILURES=$((CONTRACT_FAILURES + 1))
  printf 'FAIL %s\n' "$1"
}

assert_has() { # label, fixed string, file
  if grep -Fq -- "$2" "$3"; then
    pass "$1"
  else
    fail "$1"
  fi
}

assert_absent() { # label, fixed string, file
  if grep -Fq -- "$2" "$3"; then
    fail "$1"
  else
    pass "$1"
  fi
}

assert_env_value() { # label, env name, expected trimmed value line, file
  local actual
  actual="$(awk -v key="$2" '
    $0 ~ "^[[:space:]]*- name: " key "[[:space:]]*$" { found = 1; next }
    found { sub(/^[[:space:]]*/, ""); print; exit }
  ' "$4")"
  if [[ "$actual" == "$3" ]]; then
    pass "$1"
  else
    fail "$1 (got ${actual:-<missing>})"
  fi
}

assert_summary() { # name
  printf '%s: %d assertions, %d FAIL\n' \
    "$1" "$CONTRACT_TOTAL" "$CONTRACT_FAILURES"
  [[ "$CONTRACT_FAILURES" -eq 0 ]]
}
