#!/usr/bin/env bash
# Offline contract tests for the OpenBao payload tooling.
#
# Usage: bash tests/secrets/run.sh [converge|audit|live]

set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUBSET="${1:-all}"
status=0

run_one() {
  bash "${DIR}/$1" || status=1
}

case "${SUBSET}" in
  all)
    [[ -f "${DIR}/converge.sh" ]] && run_one converge.sh
    [[ -f "${DIR}/audit.sh" ]] && run_one audit.sh
    [[ -f "${DIR}/live.sh" ]] && run_one live.sh
    ;;
  converge)
    run_one converge.sh
    ;;
  audit)
    run_one audit.sh
    ;;
  live)
    run_one live.sh
    ;;
  *)
    printf 'usage: bash tests/secrets/run.sh [converge|audit|live]\n' >&2
    exit 2
    ;;
esac

if [[ "${status}" -eq 0 ]]; then
  printf '\n== overall: PASS ==\n'
else
  printf '\n== overall: FAIL ==\n'
fi
exit "${status}"
