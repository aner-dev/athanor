#!/bin/bash
# Refresh vendored CRD JSON schemas for hermetic kubeconform validation.
# Extracts every (group, kind, version) from rendered overlays, downloads the
# matching datree CRDs-catalog file into schemas/<group>/<kind>_<version>.json.
# Floating upstreams: committed content is the pin. Re-run + review the diff.
# Core (group-less) kinds stay on kubeconect default location; VMProbe/VMSingle
# are intentionally skipped (stale catalog, see validate-kubeconform.sh).
set -euo pipefail

if [ $# -eq 0 ]; then set -- apps clusters infrastructure; fi
ROOTS=("$@")
SCHEMA_ROOT="schemas"
CATALOG="https://raw.githubusercontent.com/datreeio/CRDs-catalog/main"
SKIP_KINDS="VMProbe VMSingle"
# Native/built-in API groups: kubeconform -schema-location=default (yannh)
# covers these. Vendoring them would shadow natives with catalog gaps.
NATIVE_GROUPS="rbac.authorization.k8s.io storage.k8s.io apps batch apiextensions.k8s.io admissionregistration.k8s.io scheduling.k8s.io"

mkdir -p "$SCHEMA_ROOT"

command -v python3 &>/dev/null || { echo "Error: python3 is not installed."; exit 1; }
python3 -c "import yaml" 2>/dev/null || { echo "Error: python3 yaml module (pyyaml) is not installed."; exit 1; }

# NOTE: yq eval-all aggregates multi-doc streams inconsistently depending on the
# expression (verified 2026-10-03: apiVersion pinned while kinds cross-product).
# Extraction below uses python yaml.safe_load_all — deterministic per document.
export SKIP_KINDS SCHEMA_ROOT CATALOG

PAIRS="$(for r in "${ROOTS[@]}"; do echo "$r"; done | while read -r root; do
  find "$root" -path '*/charts/*' -prune -o -path '*/templates/*' -prune -o -type f -name 'kustomization.yaml' -print0 2>/dev/null
done | while IFS= read -r -d '' kust; do
  dir="$(dirname "$kust")"
  [ -s "$kust" ] || continue
  kustomize build "$dir" 2>/dev/null || continue
done | python3 -c "
import sys, yaml
seen = set()
for doc in yaml.safe_load_all(sys.stdin):
    if not isinstance(doc, dict):
        continue
    api, kind = doc.get('apiVersion'), doc.get('kind')
    if api and kind and '/' in api:
        key = f'{api}|{kind}'
        if key not in seen:
            seen.add(key)
            print(key)
")"

FETCHED=0
MISSING=()
while IFS='|' read -r api kind; do
  [ -n "$api" ] && [ -n "$kind" ] || continue
  skip=0
  for s in $SKIP_KINDS; do [ "$kind" = "$s" ] && skip=1; done
  [ "$skip" = "1" ] && continue
  group="${api%%/*}"; ver="${api##*/}"
  native=0
  for g in $NATIVE_GROUPS; do [ "$group" = "$g" ] && native=1; done
  [ "$native" = "1" ] && continue
  lkind="$(echo "$kind" | tr '[:upper:]' '[:lower:]')"
  dest="$SCHEMA_ROOT/$group/${lkind}_${ver}.json"
  if [ -f "$dest" ]; then FETCHED=$((FETCHED + 1)); continue; fi
  mkdir -p "$(dirname "$dest")"
  if curl -sSL --fail "$CATALOG/$group/${lkind}_${ver}.json" -o "$dest" 2>/dev/null; then
    echo "FETCHED $group/${lkind}_${ver}.json"
    FETCHED=$((FETCHED + 1))
  else
    rm -f "$dest"
    MISSING+=("$group/${lkind}_${ver}.json")
  fi
done <<< "$PAIRS"

echo "---"
echo "FETCHED/present: $FETCHED"
if [ "${#MISSING[@]}" -gt 0 ]; then
  echo "MISSING from catalog (remote fallback or -ignore-missing-schemas covers):"
  printf '  - %s\n' "${MISSING[@]}"
fi
