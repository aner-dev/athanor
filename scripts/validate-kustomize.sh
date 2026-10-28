#!/bin/bash
set -euo pipefail

# Layer 2: kustomize build validation (render-only, read-only).
# Renders every Kustomization to catch bad resources, patches and paths
# before schema (kubeconform) and policy (kube-linter) validation.
# Never pipes to apply. No --dry-run here. No --load-restrictor override.
#
# NOTE: no --enable-helm on purpose. This repo delivers Helm via Flux
# HelmRelease, not via kustomize helmCharts (0 usages across 130
# kustomizations, verified 2026-10-02). Add the flag only if a
# helmCharts: block ever lands in a kustomization.yaml.
#
# Classification (why some files never reach kustomize):
#   - A kustomization.yaml that declares no resources is parking, not a
#     failure: report `SKIP (empty placeholder)` and count it in
#     SKIPPED_EMPTY. "Declares no resources" means 0 bytes, comments/blank
#     lines only, or only the apiVersion/kind boilerplate plus an empty
#     `resources:` key. The test is semantic, never size-based: a file whose
#     entries are all commented out is non-empty, yet kustomize rejects it as
#     "kustomization.yaml is empty". (`resources: []` still builds, so it is a
#     PASS, not a skip.)
#   - A kustomization.yaml whose content is a Flux Kustomization CR
#     (apiVersion: kustomize.toolkit.fluxcd.io/<version>) is misplaced: the
#     file shadows the kustomize config, and kustomize fails with
#     `json: unknown field "spec"`, which hides the real error. That is a
#     targeted FAIL naming the reason and the fix, detected before any build.
# Everything else is built: success is PASS, a kustomize error is FAIL with
# the first lines of the error indented underneath.
#
# Usage:
#   scripts/validate-kustomize.sh [dir...]
#   No args = validate apps clusters infrastructure.
#   With args = validate only those dirs (must contain kustomization.yaml).

ROOTS=("${@:-apps clusters infrastructure}")

if ! command -v kustomize &>/dev/null; then
  echo "Error: kustomize is not installed (mise.toml pins kustomize 5.7.0)."
  exit 1
fi

# shellcheck disable=SC2206
EXPANDED=()
for r in ${ROOTS[@]}; do
  EXPANDED+=("$r")
done

PASS=0
FAIL=0
SKIPPED_EMPTY=0
FAILED_DIRS=()

# True when the file declares no resources: comments/blank lines and the
# apiVersion/kind boilerplate do not count, nor does a bare `resources:` key.
# Any other line (including `resources: []`) means the file is not parking.
is_parked() {
  awk '
    {
      line = $0
      sub(/#.*/, "", line)
      gsub(/^[ \t]+/, "", line)
      gsub(/[ \t]+$/, "", line)
    }
    line == "" { next }
    line ~ /^apiVersion:/ { next }
    line ~ /^kind:/ { next }
    line ~ /^resources:[ \t]*$/ { next }
    { found = 1; exit }
    END { exit(found ? 1 : 0) }
  ' "$1"
}

while IFS= read -r -d '' kust; do
  dir="$(dirname "$kust")"
  if grep -Eq '^[[:space:]]*apiVersion:[[:space:]]*kustomize\.toolkit\.fluxcd\.io/' "$kust"; then
    echo "FAIL: $dir"
    echo "      a Flux Kustomization CR named kustomization.yaml shadows the kustomize config and can never be built from this path: rename it or move it to clusters/"
    FAIL=$((FAIL + 1))
    FAILED_DIRS+=("$dir")
    continue
  fi
  if is_parked "$kust"; then
    echo "SKIP (empty placeholder): $dir"
    SKIPPED_EMPTY=$((SKIPPED_EMPTY + 1))
    continue
  fi
  if kustomize build "$dir" >/dev/null 2>&1; then
    PASS=$((PASS + 1))
  else
    echo "FAIL: $dir"
    kustomize build "$dir" 2>&1 | head -5 | sed 's/^/      /' || true
    FAIL=$((FAIL + 1))
    FAILED_DIRS+=("$dir")
  fi
done < <(find "${EXPANDED[@]}" -path '*/charts/*' -prune -o -path '*/templates/*' -prune -o -type f -name 'kustomization.yaml' -print0 2>/dev/null)

echo "---"
echo "PASS: $PASS | FAIL: $FAIL | SKIP (empty): $SKIPPED_EMPTY"

if [ "$FAIL" -gt 0 ]; then
  echo "Failed overlays:"
  printf '  - %s\n' "${FAILED_DIRS[@]}"
  exit 1
fi
