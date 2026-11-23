#!/usr/bin/env bash
# Read-only x402 testnet reconciliation. No payment call, no secret read.
set -uo pipefail

NS=finance-hub
DEPLOY=x402-facilitator-testnet
PORT=18080
fail=0

check_cmd() {
  local label=$1
  shift
  if "$@" >/dev/null 2>&1; then
    printf 'PASS %s\n' "$label"
  else
    printf 'FAIL %s\n' "$label"
    fail=1
  fi
}

check_out() {
  local label=$1 pattern=$2 out
  shift 2
  out=$("$@" 2>/dev/null || true)
  if printf '%s' "$out" | grep -Eq "$pattern"; then
    printf 'PASS %s\n' "$label"
  else
    printf 'FAIL %s\n' "$label"
    fail=1
  fi
}

check_out 'eso_secrets_ready' '^True$' kubectl -n "$NS" get externalsecret x402-facilitator-testnet-secrets -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}'
check_out 'eso_registry_ready' '^True$' kubectl -n "$NS" get externalsecret x402-facilitator-testnet-config -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}'
check_out 'deployment_available' '^[1-9]' kubectl -n "$NS" get deployment "$DEPLOY" -o jsonpath='{.status.availableReplicas}'

pf=''
cleanup() { [ -z "$pf" ] || kill "$pf" >/dev/null 2>&1 || true; }
trap cleanup EXIT
kubectl -n "$NS" port-forward "deploy/$DEPLOY" "${PORT}:8080" >/dev/null 2>&1 &
pf=$!
sleep 2

check_cmd 'health' curl -fsS "http://127.0.0.1:${PORT}/health"
check_cmd 'supported' curl -fsS "http://127.0.0.1:${PORT}/api/supported"
check_cmd 'metrics' curl -fsS "http://127.0.0.1:${PORT}/metrics"

if [ "$fail" -eq 0 ]; then
  echo 'x402-reconcile: PASS'
else
  echo 'x402-reconcile: FAIL'
fi
exit "$fail"
