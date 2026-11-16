#!/usr/bin/env bash
set -euo pipefail

# zero-trust-smoke.sh — the behavioural half of the `P4 cnp-connectivity` probe
# in scripts/check-testing-contract.sh, run on a DECLARED lane cluster.
#
# WHAT IT PROVES
#   Every CiliumNetworkPolicy this repo ships under the scanned scopes compiles
#   AND is admitted by a live Cilium agent: the policies are applied to the
#   cluster under test, then the agent itself validates them
#   (`cilium-dbg preflight validate-cnp`, which reads the policies from the
#   cluster — that is why they must be applied for real first).
#   This is the gate that catches a policy the API server accepted but Cilium
#   rejects or lints: a lane that can never match, a selector key that resolves
#   to nothing, a `toFQDNs` + `toPorts` shape the agent refuses to compile.
#
# WHAT IT DOES NOT PROVE
#   That any specific packet is admitted or dropped by a family lane. That
#   differential — a matching pod MUST reach the target, a non-matching pod MUST
#   NOT — is still unwired, and this header says so on purpose: a gate must not
#   claim more than it measures (the failure mode this script was written to
#   end: the contract named a `zero-trust-smoke.sh` that did not exist, so its
#   behavioural half could never run and the verdict could never be PASS).
#   When the traffic differential lands, it lands HERE and the claim above grows.
#
# SAFETY
#   This script MUTATES the target cluster (it applies policies). It therefore
#   declares its target — a lane — and hands it to the shared guard
#   `scripts/cluster-target-guard.sh`, which refuses any context whose name does
#   not start with `k3d-` and never falls back to a default kubeconfig (S3).
#   There is no override flag: a prod target is a mistake, not an option.
#
# USAGE
#   K3D_KUBECONFIG=<lane file> scripts/zero-trust-smoke.sh [scope-dir ...]
#   Default scope: apps. Name the lane file with K3D_KUBECONFIG: the guard
#   resolves it ahead of the ambient KUBECONFIG and refuses anything that is not
#   a `k3d-*` lane, so a shell pointed at the live cluster cannot aim this at
#   prod by accident.
#
# EXIT
#   0  every policy compiled and was admitted by the agent
#   1  at least one policy was refused, or the preflight could not run
#   3  usage/environment error (wrong context, no cluster, no kubectl)

SCOPES=("$@")
if [ "${#SCOPES[@]}" -eq 0 ]; then
  SCOPES=(apps)
fi

err() { printf 'zero-trust-smoke: %s\n' "$*" >&2; }

for tool in kubectl; do
  command -v "$tool" >/dev/null 2>&1 || { err "missing required tool: $tool"; exit 3; }
done

# ---- target guard: one declaration, one shared helper (S3) -----------------
# This script MUTATES the target (it applies policies), so the target it declares
# is a lane: the helper refuses every context whose name does not start with
# `k3d-` before anything is applied. It also resolves the kubeconfig — a lane
# file (K3D_KUBECONFIG) wins over the ambient KUBECONFIG, because the ambient one
# is whatever the calling shell was pointed at — and prints the file it verified,
# which this script exports for every kubectl call below.
#   Measured 2026-11-16: a run the operator had pointed at the lane resolved to
#   context `athanor` (the live cluster) and this guard is the only reason no
#   policy was applied. There is no override flag: a live target is a mistake,
#   not an option.
# Exit 3 is this script's own convention for a usage/environment error; the
# helper's message names the context it found and the target declared here.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KCFG="$("$SCRIPT_DIR/cluster-target-guard.sh" --expect lane --print-kubeconfig)" || exit 3
export KUBECONFIG="$KCFG"
# The guard already accepted this context; re-read it for the log line.
CTX="$(kubectl config current-context 2>/dev/null || true)"
[ -n "$CTX" ] || { err "could not re-read the current context from $KCFG"; exit 3; }
echo "==> target context '$CTX' (lane cluster) — policies will be APPLIED here"

if ! kubectl -n kube-system get ds/cilium >/dev/null 2>&1; then
  err "no cilium agent DaemonSet in kube-system — cannot reach the semantic gate (is Cilium installed?)"
  exit 3
fi

# ---- policies under test ---------------------------------------------------
CNP_FILES=()
for scope in "${SCOPES[@]}"; do
  if [ ! -d "$scope" ]; then
    err "scope directory not found: $scope"
    exit 3
  fi
  while IFS= read -r f; do
    CNP_FILES+=("$f")
  done < <(find "$scope" -type f \( -name 'cnp.yaml' -o -name 'cnp.yml' -o -name 'networkpolicy.yaml' -o -name 'ccnp-*.yaml' \) | sort)
done

if [ "${#CNP_FILES[@]}" -eq 0 ]; then
  err "no policy files found under: ${SCOPES[*]}"
  exit 3
fi
echo "==> policies under test: ${#CNP_FILES[@]} file(s)"

# Namespaces must exist before a file that names one can be applied: on a bare
# lane cluster nothing has created them, and `apply` would fail on a reference
# that prod satisfies merely by running the apps.
while IFS= read -r ns; do
  [ -n "$ns" ] || continue
  kubectl get namespace "$ns" >/dev/null 2>&1 || {
    echo "==> creating namespace $ns (referenced by a policy under test)"
    kubectl create namespace "$ns" >/dev/null
  }
done < <(
  for f in "${CNP_FILES[@]}"; do
    awk '
      /^[[:space:]]*namespace:[[:space:]]+[^[:space:]#]+/ { sub(/^[[:space:]]*namespace:[[:space:]]+/, ""); sub(/[[:space:]#].*$/, ""); print; exit }
    ' "$f"
  done | sort -u
)

APPLY_ARGS=()
for f in "${CNP_FILES[@]}"; do APPLY_ARGS+=(-f "$f"); done
echo "==> applying (the API server accepting a policy is NOT the gate)"
kubectl apply "${APPLY_ARGS[@]}"

echo "==> agent-side validation: cilium-dbg preflight validate-cnp"
if ! kubectl -n kube-system exec ds/cilium -- cilium-dbg preflight validate-cnp; then
  err "the agent refused at least one policy — see its output above"
  exit 1
fi

echo
echo "zero-trust-smoke: PASS — every policy compiled and was admitted by the agent."
echo "zero-trust-smoke: NOT MEASURED — packet-level allow/deny per family lane (traffic differential unwired)."
