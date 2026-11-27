#!/usr/bin/env bash
# Regression: the bundle must reach kubeconform as a non-vacuous file argument.
# Stdin streaming of the large multi-doc bundle triggers nondeterministic YAML
# parse errors in kubeconform 0.8.0; an extensionless positional file is silently
# skipped, so the suffix is part of the contract.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
script="$repo/scripts/validate-render-once.sh"

fail() { echo "validate-render-once: $*" >&2; exit 1; }

grep -Fq 'kubeconform "${KUBECONFORM_FLAGS[@]}" "$BUNDLE"' "$script" \
  || fail "bundle is not passed as a file argument"
if grep -Fq 'kubeconform "${KUBECONFORM_FLAGS[@]}" < "$BUNDLE"' "$script"; then
  fail "stdin bundle invocation still present"
fi
grep -Fq 'kubeconform stdin' "$script" || fail "missing rationale comment for file input"
grep -Fq 'render-bundle.XXXXXX.yaml' "$script" || fail "bundle temp file lacks .yaml suffix"

tmp="$(mktemp -d /tmp/render-once-input-test.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT

valid="$tmp/valid"; mkdir -p "$valid"
printf '%s\n' 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources:' '  - configmap.yaml' > "$valid/kustomization.yaml"
printf '%s\n' 'apiVersion: v1' 'kind: ConfigMap' 'metadata:' '  name: render-once-valid' 'data:' '  ok: value' > "$valid/configmap.yaml"

invalid="$tmp/invalid"; mkdir -p "$invalid"
printf '%s\n' 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources:' '  - configmap.yaml' > "$invalid/kustomization.yaml"
printf '%s\n' 'apiVersion: v1' 'kind: ConfigMap' 'metadata:' '  name: render-once-invalid' 'data:' '  bad: [one, two]' > "$invalid/configmap.yaml"

cd "$repo"
set +e
valid_out="$(bash scripts/validate-render-once.sh "$valid" 2>&1)"
valid_rc=$?
bash scripts/validate-render-once.sh "$invalid" > "$tmp/invalid.out" 2>&1
invalid_rc=$?
set -e

[ "$valid_rc" -eq 0 ] || fail "valid overlay failed: $valid_out"
printf '%s\n' "$valid_out" | grep -Eq 'Valid: [1-9][0-9]*' \
  || fail "gate validated zero resources: $valid_out"
[ "$invalid_rc" -ne 0 ] || fail "invalid overlay passed (vacuous gate)"
grep -q 'Invalid: 1' "$tmp/invalid.out" || fail "invalid overlay was not rejected by kubeconform"

echo "validate-render-once: non-vacuous file input contract OK"
