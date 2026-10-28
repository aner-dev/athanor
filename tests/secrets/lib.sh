#!/usr/bin/env bash
# Shared offline test harness for the OpenBao payload tooling.
#
# No cluster, no real credentials, no secret material. The fake `bao` keeps
# values in a throwaway directory; assertions inspect names and lengths only.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FIXTURES="${ROOT}/tests/secrets/fixtures"
CONVERGE="${ROOT}/mise/tasks/cluster/bao-converge"
AUDIT="${ROOT}/mise/tasks/cluster/bao-audit"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/secrets-contract-tests.XXXXXX")"
FAKE_BAO_STATE="${TMP}/state"
FAKE_BAO_LOG="${TMP}/bao.log"
export FAKE_BAO_STATE FAKE_BAO_LOG

cleanup() { rm -rf "${TMP}"; }
trap cleanup EXIT

mkdir -p "${FAKE_BAO_STATE}" "${TMP}/bin"
: > "${FAKE_BAO_LOG}"

cat > "${TMP}/bin/bao" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail

state="${FAKE_BAO_STATE:?}"
log="${FAKE_BAO_LOG:?}"
mkdir -p "${state}"

file_for() {
  local path="$1"
  printf '%s/%s.kv' "${state}" "${path//\//_}"
}

[[ $# -ge 2 && "$1" == "kv" ]] || { echo "fake bao: unsupported: $*" >&2; exit 3; }
sub="$2"
shift 2

case "${sub}" in
  get)
    format="table"
    path=""
    mount=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        -format=*) format="${1#-format=}"; shift ;;
        -format) format="$2"; shift 2 ;;
        -mount=*) mount="${1#-mount=}"; shift ;;
        -mount) mount="$2"; shift 2 ;;
        *) path="$1"; shift ;;
      esac
    done
    [[ -n "${path}" ]] || { echo "fake bao: missing path" >&2; exit 3; }
    if [[ -n "${mount}" && "${path}" != "${mount}/"* ]]; then path="${mount}/${path}"; fi
    f="$(file_for "${path}")"
    [[ -f "${f}" ]] || { echo "No value found at ${path}" >&2; exit 2; }
    if [[ "${format}" == "json" ]]; then
      json='{}'
      while IFS=$'\t' read -r k v; do
        [[ -n "${k}" ]] || continue
        json="$(jq -c --arg k "${k}" --arg v "${v}" '. + {($k): $v}' <<<"${json}")"
      done < "${f}"
      jq -n --argjson data "${json}" '{data:{data:$data,metadata:{version:1}}}'
    else
      # Names only: this fake never prints a value.
      cut -f1 "${f}"
    fi
    ;;
  put)
    path=""
    mount=""
    while [[ $# -gt 0 && "$1" == -* ]]; do
      case "$1" in
        -mount=*) mount="${1#-mount=}"; shift ;;
        -mount) mount="$2"; shift 2 ;;
        *) break ;;
      esac
    done
    path="$1"
    shift
    if [[ -n "${mount}" && "${path}" != "${mount}/"* ]]; then path="${mount}/${path}"; fi
    f="$(file_for "${path}")"
    : > "${f}"
    for pair in "$@"; do
      printf '%s\t%s\n' "${pair%%=*}" "${pair#*=}" >> "${f}"
    done
    printf 'put %s keys=%s\n' "${path}" "$(cut -f1 "${f}" | paste -sd, -)" >> "${log}"
    ;;
  *)
    echo "fake bao: unsupported kv subcommand: ${sub}" >&2
    exit 3
    ;;
esac
FAKE
chmod +x "${TMP}/bin/bao"
export PATH="${TMP}/bin:${PATH}"

pass=0
fail=0

ok() { printf 'PASS  %s\n' "$1"; pass=$((pass + 1)); }
no() {
  printf 'FAIL  %s\n' "$1"
  fail=$((fail + 1))
  if [[ -n "${2:-}" ]]; then
    printf '      %s\n' "$2"
  fi
}

section() { printf '\n== %s ==\n' "$1"; }

summary() {
  printf '\n== %s summary ==\n%d passed, %d failed\n' "$1" "${pass}" "${fail}"
  [[ "${fail}" -eq 0 ]]
}

state_file() {
  local path="$1"
  printf '%s/%s.kv' "${FAKE_BAO_STATE}" "${path//\//_}"
}

reset_state() {
  rm -rf "${FAKE_BAO_STATE}"
  mkdir -p "${FAKE_BAO_STATE}"
  : > "${FAKE_BAO_LOG}"
}

seed_prop() {
  local path="$1" key="$2" value="$3"
  printf '%s\t%s\n' "${key}" "${value}" >> "$(state_file "${path}")"
}

prop_value() {
  local path="$1" key="$2"
  awk -F'\t' -v k="${key}" '$1 == k { print $2; exit }' "$(state_file "${path}")"
}

prop_len() {
  local path="$1" key="$2"
  awk -F'\t' -v k="${key}" '$1 == k { print length($2); exit }' "$(state_file "${path}")"
}

has_prop() {
  local path="$1" key="$2"
  awk -F'\t' -v k="${key}" '$1 == k { found = 1 } END { exit found ? 0 : 1 }' "$(state_file "${path}")"
}

put_count() { grep -c '^put ' "${FAKE_BAO_LOG}" 2>/dev/null || true; }

expect_status() {
  local name="$1" expected="$2" actual="$3"
  if [[ "${actual}" -eq "${expected}" ]]; then
    ok "${name}"
  else
    no "${name}" "expected exit ${expected}, got ${actual}"
  fi
}

expect_contains() {
  local name="$1" needle="$2" text="$3"
  if [[ "${text}" == *"${needle}"* ]]; then
    ok "${name}"
  else
    no "${name}" "missing '${needle}'"
  fi
}

expect_not_contains() {
  local name="$1" needle="$2" text="$3"
  if [[ "${text}" != *"${needle}"* ]]; then
    ok "${name}"
  else
    no "${name}" "forbidden '${needle}' present"
  fi
}

expect_equal() {
  local name="$1" expected="$2" actual="$3"
  if [[ "${expected}" == "${actual}" ]]; then
    ok "${name}"
  else
    no "${name}" "expected '${expected}', got '${actual}'"
  fi
}

expect_puts() {
  local name="$1" expected="$2"
  expect_equal "${name}" "${expected}" "$(put_count)"
}

DEMO_TOKEN_VALUE='demo-token-not-a-real-secret'
