#!/usr/bin/env bash
# Secret payload contract gate (CI + local).
#
# Proves the contract is coherent before a PR can merge:
#   1. the offline contract tooling tests (converge + audit + live audit),
#   2. the in-cluster audit script is valid POSIX sh,
#   3. the contract still renders as the ConfigMap the CronJob mounts,
#   4. the repository audit finds no drift between contract, manifests and
#      naming rules.
#
# Read-only: renders and compares only. No cluster, no values, no network.
#
# Usage: bash scripts/validate-secrets-contract.sh

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT}"

AUDIT_SCRIPT="infrastructure/controllers/core/security/external-secrets/base/audit/payload-audit.sh"
FAIL=0

fail() { printf 'FAIL: %s\n' "$1"; FAIL=$((FAIL + 1)); }
ok() { printf 'PASS: %s\n' "$1"; }

for tool in yq jq kustomize; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    printf 'ERROR: %s is required (mise.toml pins it; run inside `mise exec --`)\n' "${tool}" >&2
    exit 1
  fi
done

printf '\n== 1. offline contract tests ==\n'
if bash tests/secrets/run.sh; then
  ok "offline contract tests"
else
  fail "offline contract tests"
fi

printf '\n== 2. in-cluster audit script ==\n'
if sh -n "${AUDIT_SCRIPT}"; then
  ok "payload-audit.sh is valid POSIX sh"
else
  fail "payload-audit.sh is not valid POSIX sh"
fi

printf '\n== 3. contract ConfigMap render ==\n'
if ! rendered="$(kustomize build contracts 2>&1)"; then
  fail "kustomize build contracts"
  printf '%s\n' "${rendered}" | head -5 | sed 's/^/      /'
elif ! grep -q '^kind: ConfigMap$' <<<"${rendered}" \
  || ! grep -q 'name: secret-payload-contract' <<<"${rendered}"; then
  fail "contract ConfigMap is not rendered from the contract file"
else
  ok "contract renders as ConfigMap secret-payload-contract"
fi

printf '\n== 4. payload contract audit ==\n'
if bash mise/tasks/cluster/bao-audit --root .; then
  ok "payload contract audit"
else
  fail "payload contract audit"
fi

printf '\n---\n'
if [ "${FAIL}" -gt 0 ]; then
  printf 'payload contract gate: FAIL (%d)\n' "${FAIL}"
  exit 1
fi
printf 'payload contract gate: PASS\n'
