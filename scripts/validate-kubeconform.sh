#!/bin/bash
set -euo pipefail

# Layer 3: kubeconform schema validation (strict, read-only).
# Redesign: render each overlay ONCE, write one FILE per overlay, validate the
# whole set in a single kubeconform invocation. Eliminates double kustomize
# build and N process startups (the measured bottleneck: ~16s/overlay). One
# concatenated stream would also be one process, but a line-based splitter cuts
# documents mid-scalar — see the BUNDLE_DIR comment below.
# On bundle FAIL, phase 2 re-runs per-overlay (cache-warm) to attribute culprits.
# Never pipes to apply. No --dry-run here (layer 6, server-side).
#
# -strict: reject additional properties (typo detection).
# -ignore-missing-schemas: CRDs with no catalog coverage (FluxInstance,
#   CiliumGatewayClassConfig, ...) are skipped, not failed.
# -skip VMProbe: CRDs-catalog vmprobe_v1beta1.json is stale, it rejects
#   spec.targets.kubernetes which is valid per upstream docs
#   (docs.victoriametrics.com/operator/resources/vmprobe, "K8s targets").
# -skip VMSingle: CRDs-catalog vmsingle_v1beta1.json is stale, it rejects
#   spec.extraEnvs[].valueFrom (standard corev1.EnvVar field, valid in every
#   operator version) plus newer spec fields. Both skips are backlog:
#   TODO: unskip once schemas are generated from our own CRDs.
#
# -schema-location order: default (natives via yannh) -> schemas/ (vendored
#   CRDs, refreshed with scripts/vendor-crd-schemas.sh). Hermetic by design:
#   NO remote datree fallback — every rendered non-native pair is either
#   vendored (enforced by scripts/check-schema-coverage.sh, zero unexpected
#   gaps) or in the D3 allowlist riding -ignore-missing-schemas. Natives
#   still resolve via default (yannh) and warm the per-job KUBECONFORM_CACHE.
#
# sops envelope: FluxCD decrypts SOPS-encrypted manifests at reconcile
#   (spec.decryption.provider: sops on layers 02/03/05), so the top-level
#   `sops:` block in a rendered document is envelope metadata, not part of the
#   document Flux applies. Validating it with -strict rejects doctrine-required
#   SOPS Secrets (ADR-029, ADR-071 Option A) for a field that never reaches the
#   API server. The envelope is therefore removed textually, indentation-bounded
#   (key at column 0, children indented, block ends at the first non-indented
#   line or `---`), from each rendered document before validation -- both in the
#   bundle and in per-overlay attribution. Only the envelope is dropped: the
#   rest of the document (metadata, type, stringData) is still validated, so
#   -strict keeps rejecting every other unknown or invalid field. No YAML is
#   re-serialized and no new tool is required (awk only).
#
# Usage:
#   scripts/validate-kubeconform.sh [dir...]
#   No args = validate apps clusters infrastructure.
#   Dirs that fail kustomize build are reported as SKIP (layer 2's job).
#
# Requires: kustomize, kubeconform on PATH (mise toolchain).

if [ $# -eq 0 ]; then set -- apps clusters infrastructure; fi
ROOTS=("$@")

for cmd in kustomize kubeconform; do
  if ! command -v "$cmd" &>/dev/null; then
    echo "Error: $cmd is not installed."
    exit 1
  fi
done

KUBECONFORM_CACHE="${KUBECONFORM_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/kubeconform}"
mkdir -p "$KUBECONFORM_CACHE"

KUBECONFORM_FLAGS=(
  -strict
  -ignore-missing-schemas
  -summary
  -cache="$KUBECONFORM_CACHE"
  -skip=VMProbe,VMSingle
  -schema-location=default
  -schema-location='schemas/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
)

# Drop a top-level `sops:` block (envelope metadata) from stdin; emit the rest
# of the document unchanged. Textual and indentation-bounded on purpose: no
# re-serialization, no yq/python dependency (see header).
strip_sops() {
  awk '
    skip && /^[^[:space:]]/ { skip = 0 }
    !skip && /^sops:[[:space:]]*$/ { skip = 1; next }
    !skip && /^sops:/ { next }
    skip { next }
    { print }
  '
}

# One file per overlay, validated in a SINGLE kubeconform call.
#
# Why not one concatenated bundle (the previous shape): kubeconform splits a
# stream with its own line-based scanner, so a document containing `---` inside
# a block scalar (a shell script or embedded YAML in a ConfigMap) is cut in half
# and the damage is reported against whatever documents happen to FOLLOW it.
# That is why the failures named jellyfin resources while every overlay passed
# on its own (`FAIL overlays: 0 | PASS overlays: 293`), and why the blamed
# resources changed with the find() order. Passing the same concatenation as a
# FILE argument does not help either: it is the concatenation, not stdin, that a
# line-based splitter cannot survive. Separate files keep every document tree
# intact and give exact attribution for free, in one kubeconform invocation.
BUNDLE_DIR="$(mktemp -d)"
trap 'rm -rf "$BUNDLE_DIR"' EXIT
BUNDLE_FILES=()

RENDERED=()
BUILD_FAILED=0
EMPTY=0
FIRST=1
while IFS= read -r -d '' kust; do
  dir="$(dirname "$kust")"
  if [ ! -s "$kust" ]; then
    echo "SKIP (empty placeholder): $dir"
    EMPTY=$((EMPTY + 1))
    continue
  fi
  if out="$(kustomize build "$dir" 2>/dev/null)"; then
    f="$BUNDLE_DIR/$(printf '%03d' "${#RENDERED[@]}")-$(printf '%s' "$dir" | tr '/' '_').yaml"
    printf '%s\n' "$out" | strip_sops > "$f"
    BUNDLE_FILES+=("$f")
    RENDERED+=("$dir")
  else
    echo "SKIP (kustomize build fails, see layer 2): $dir"
    BUILD_FAILED=$((BUILD_FAILED + 1))
  fi
done < <(find "${ROOTS[@]}" -path '*/charts/*' -prune -o -path '*/templates/*' -prune -o -type f -name 'kustomization.yaml' -print0 2>/dev/null)

echo "---"
# The first sentence of this line is a PINNED STRING, not decoration:
# tests/scripts/test-validate-kubeconform-sops.sh cases (a) and (b) assert it
# verbatim (grep -F) to prove the script reached validation with a rendered
# fixture, and that test is a GATE step in pr-gate.yaml's render job. Appending
# text after it is safe; rewording it is not — doing so turns the GATE red on
# main for every open PR (measured 2026-11-26 on PRs #1011 and #1016).
# "one bundle" names the SET of per-overlay files handed to a single kubeconform
# invocation; the concatenation was the defect, never the single pass.
echo "Rendered ${#RENDERED[@]} overlays into one bundle. One file per overlay, one kubeconform invocation."

if kubeconform "${KUBECONFORM_FLAGS[@]}" ${BUNDLE_FILES[@]+"${BUNDLE_FILES[@]}"}; then
  echo "PASS: ${#RENDERED[@]} overlays | SKIP (build): $BUILD_FAILED | SKIP (empty): $EMPTY"
  exit 0
fi

# Phase 2: attribute failures per overlay (cache-warm, fast).
echo "Bundle FAILED — attributing per overlay:"
FAILED=()
for dir in "${RENDERED[@]}"; do
  if kustomize build "$dir" 2>/dev/null | strip_sops | kubeconform "${KUBECONFORM_FLAGS[@]}" -summary >/dev/null 2>&1; then
    :
  else
    echo "FAIL: $dir"
    kustomize build "$dir" 2>/dev/null | strip_sops | kubeconform "${KUBECONFORM_FLAGS[@]}" 2>&1 | head -8 | sed 's/^/      /' || true
    FAILED+=("$dir")
  fi
done
echo "---"
echo "FAIL overlays: ${#FAILED[@]} | PASS overlays: $((${#RENDERED[@]} - ${#FAILED[@]})) | SKIP (build): $BUILD_FAILED | SKIP (empty): $EMPTY"
exit 1
