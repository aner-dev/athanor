#!/bin/bash
# Classification tests for scripts/validate-kustomize.sh (L2).
#
# Confirms the walker tells four states apart, not two:
#   - a buildable kustomization            -> PASS (no class line)
#   - a parked placeholder (empty/comment) -> SKIP (empty placeholder)
#   - a misplaced Flux Kustomization CR    -> FAIL with an actionable reason
#   - a genuinely broken kustomize config  -> FAIL with kustomize's own error
#
# Fixtures live in a fresh mktemp directory outside the repo; the script is
# always invoked with an explicit fixture root (never bare, never repo-wide).
#
# Usage: bash tests/scripts/test-validate-classification.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/validate-kustomize.sh"
TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

TOTAL_FAILURES=0
CASE_NAME=""
CASE_OK=1
OUT=""
RC=0

case_start() {
  CASE_NAME="$1"
  CASE_OK=1
}

case_end() {
  if [ "$CASE_OK" -eq 1 ]; then
    echo "PASS: $CASE_NAME"
  else
    echo "FAIL: $CASE_NAME"
    TOTAL_FAILURES=$((TOTAL_FAILURES + 1))
  fi
}

assert_eq() { # label expected actual
  if [ "$2" = "$3" ]; then
    return 0
  fi
  echo "  expected [$2]"
  echo "  actual   [$3]"
  CASE_OK=0
}

assert_contains() { # label needle haystack
  if printf '%s\n' "$3" | grep -Fq -- "$2"; then
    return 0
  fi
  echo "  expected to contain [$2]"
  CASE_OK=0
}

assert_not_contains() { # label needle haystack
  if printf '%s\n' "$3" | grep -Fq -- "$2"; then
    echo "  expected NOT to contain [$2]"
    CASE_OK=0
  fi
}

run_script() { # fixture-root
  OUT="$(bash "$SCRIPT" "$1" 2>&1)"
  RC=$?
}

# --- (a) a valid, buildable kustomization -> PASS -------------------------
case_start "a) buildable kustomization passes"
root="$TMP_ROOT/a"; dir="$root/workload"
mkdir -p "$dir"
cat >"$dir/configmap.yaml" <<'YAML'
apiVersion: v1
kind: ConfigMap
metadata:
  name: fixture
YAML
cat >"$dir/kustomization.yaml" <<'YAML'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - configmap.yaml
YAML
run_script "$root"
assert_eq "exit code" 0 "$RC"
assert_eq "stdout" "---
PASS: 1 | FAIL: 0 | SKIP (empty): 0" "$OUT"
case_end

# --- (b) a 0-byte kustomization.yaml -> SKIP ------------------------------
case_start "b) 0-byte kustomization is a parked placeholder"
root="$TMP_ROOT/b"; dir="$root/parked"
mkdir -p "$dir"
: >"$dir/kustomization.yaml"
run_script "$root"
assert_eq "exit code" 0 "$RC"
assert_eq "stdout" "SKIP (empty placeholder): $dir
---
PASS: 0 | FAIL: 0 | SKIP (empty): 1" "$OUT"
case_end

# --- (c) a comment-only kustomization.yaml -> SKIP ------------------------
case_start "c) comment-only kustomization is a parked placeholder"
root="$TMP_ROOT/c"; dir="$root/parked"
mkdir -p "$dir"
cat >"$dir/kustomization.yaml" <<'YAML'
# everything below is commented out on purpose
# resources:
#   - ./thing/production

   # indented comment
YAML
run_script "$root"
assert_eq "exit code" 0 "$RC"
assert_eq "stdout" "SKIP (empty placeholder): $dir
---
PASS: 0 | FAIL: 0 | SKIP (empty): 1" "$OUT"
case_end

# --- (c2) a placeholder that keeps keys but declares no resources -> SKIP -
# This is the real shape of infrastructure/controllers/extended/system
# (apiVersion + kind + `resources:` with every entry commented out).
case_start "c2) no-resources placeholder kustomization is parked"
root="$TMP_ROOT/c2"; dir="$root/system"
mkdir -p "$dir"
cat >"$dir/kustomization.yaml" <<'YAML'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

resources:
#  - ./atlas/production
#  - ./keda/production/
#TODO: deploy KEDA!
YAML
run_script "$root"
assert_eq "exit code" 0 "$RC"
assert_eq "stdout" "SKIP (empty placeholder): $dir
---
PASS: 0 | FAIL: 0 | SKIP (empty): 1" "$OUT"
case_end

# --- (d) a Flux Kustomization CR named kustomization.yaml -> targeted FAIL -
case_start "d) misplaced Flux Kustomization CR is an actionable FAIL"
root="$TMP_ROOT/d"; dir="$root/security/app"
mkdir -p "$dir"
cat >"$dir/kustomization.yaml" <<'YAML'
# yaml-language-server: $schema=https://raw.githubusercontent.com/fluxcd-community/flux2-schemas/main/kustomization-kustomize-v1.json
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: app-crds
  namespace: flux-system
spec:
  interval: 5m0s
  path: ./infrastructure/crds/app
  prune: true
  sourceRef:
    kind: GitRepository
    name: flux-system
YAML
run_script "$root"
assert_eq "exit code" 1 "$RC"
assert_eq "stdout" "FAIL: $dir
      a Flux Kustomization CR named kustomization.yaml shadows the kustomize config and can never be built from this path: rename it or move it to clusters/
---
PASS: 0 | FAIL: 1 | SKIP (empty): 0
Failed overlays:
  - $dir" "$OUT"
assert_not_contains "no kustomize unknown-field error" "unknown field" "$OUT"
case_end

# --- (e) a genuinely broken kustomize config -> FAIL (negative control) ---
case_start "e) broken kustomize config still fails"
root="$TMP_ROOT/e"; dir="$root/broken"
mkdir -p "$dir"
cat >"$dir/kustomization.yaml" <<'YAML'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - ./does-not-exist.yaml
YAML
run_script "$root"
assert_eq "exit code" 1 "$RC"
assert_eq "class line" "FAIL: $dir" "$(printf '%s\n' "$OUT" | head -1)"
assert_contains "summary" "PASS: 0 | FAIL: 1 | SKIP (empty): 0" "$OUT"
assert_contains "failed list" "  - $dir" "$OUT"
assert_not_contains "not mistaken for parking" "SKIP (empty placeholder)" "$OUT"
case_end

echo "---"
if [ "$TOTAL_FAILURES" -gt 0 ]; then
  echo "FAILED CASES: $TOTAL_FAILURES"
  exit 1
fi
echo "ALL CASES PASSED"
