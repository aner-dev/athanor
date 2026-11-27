#!/bin/bash
set -euo pipefail

# validate-render-once.sh — single-pass L2+L3 render gate (perf/ci-render-once).
#
# One walker, ONE `kustomize build` per overlay, three consumers in streaming:
#   (1) layer-2 verdict  — PASS/FAIL/SKIP lines identical to validate-kustomize.sh
#   (2) kubeconform      — bundle on DISK (never in memory) + single invocation,
#                          flags/strip/phase-2 identical to validate-kubeconform.sh
#   (3) schema-coverage  — pairs to file, GAP lines identical to
#                          check-schema-coverage.sh, WARN-only (SIGNAL semantics:
#                          never fails the job — the workflow used `|| true` plus
#                          continue-on-error for this content before the merge)
#
# Memory doctrine (from check-schema-coverage.sh, OOM 2026-10-12 on 27G):
# never materialize the full bundle in memory. One overlay at a time lives in
# a shell variable; bundle and pairs accumulate in mktemp FILES on disk.
#
# Walker semantics are validate-kustomize.sh's (semantic is_parked + Flux-CR
# misplacement check), which is a superset of validate-kubeconform.sh's
# `[ ! -s ]` size test: a comments-only file reports SKIP (empty placeholder)
# here instead of SKIP (kustomize build fails) — both are SKIP, exit 0 either
# way; the classification fixtures in tests/scripts/ keep pinning the exact
# per-script lines on the untouched originals.
#
# Exit 1 iff layer-2 or kubeconform fail. Coverage gaps print the same GAP
# lines but exit 0 (SIGNAL preserved).
#
# Usage:
#   scripts/validate-render-once.sh [dir...]
#   No args = apps clusters infrastructure.
#   SCHEMAS_DIR overrides the vendored tree (default: schemas).
#
# Requires: kustomize, kubeconform, python3 (stdlib only) on PATH.

if [ $# -eq 0 ]; then set -- apps clusters infrastructure; fi
ROOTS=("$@")
SCHEMAS_DIR="${SCHEMAS_DIR:-schemas}"

for cmd in kustomize kubeconform python3; do
  if ! command -v "$cmd" &>/dev/null; then
    echo "Error: $cmd is not installed (the CI setup-mise step guarantees it)."
    exit 1
  fi
done
[ -d "$SCHEMAS_DIR" ] || { echo "Error: schemas dir not found: $SCHEMAS_DIR"; exit 2; }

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

NATIVE_GROUPS="rbac.authorization.k8s.io storage.k8s.io apps batch apiextensions.k8s.io admissionregistration.k8s.io scheduling.k8s.io"
SKIP_KINDS="VMProbe VMSingle"
# D3 allowlist, "group|Kind" form. Rationale in scripts/vendor-crd-schemas.sh.
EXPECTED_ABSENT="cilium.io|CiliumGatewayClassConfig headscale.infrado.cloud|Headscale headscale.infrado.cloud|HeadscaleUser"

# True when the file declares no resources (verbatim from validate-kustomize.sh).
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

# Drop a top-level `sops:` block (verbatim from validate-kubeconform.sh).
strip_sops() {
  awk '
    skip && /^[^[:space:]]/ { skip = 0 }
    !skip && /^sops:[[:space:]]*$/ { skip = 1; next }
    !skip && /^sops:/ { next }
    skip { next }
    { print }
  '
}

# kubeconform only validates positional files with a YAML/JSON suffix.
BUNDLE="$(mktemp "${TMPDIR:-/tmp}/render-bundle.XXXXXX.yaml")"
PAIRS="$(mktemp)"
trap 'rm -f "$BUNDLE" "$PAIRS"' EXIT

# ---- layer-2 counters (same names as validate-kustomize.sh) ----
PASS=0
FAIL=0
SKIPPED_EMPTY=0
FAILED_DIRS=()
# ---- kubeconform counters (same names as validate-kubeconform.sh) ----
RENDERED=()
BUILD_FAILED=0
EMPTY=0
FIRST=1
# ---- coverage counters (same names as check-schema-coverage.sh) ----
RENDERED_N=0
SKIPPED_BUILD=0
SKIPPED_DIRS=()

while IFS= read -r -d '' kust; do
  dir="$(dirname "$kust")"
  # Flux-CR misplacement check (verbatim line format from validate-kustomize.sh).
  if grep -Eq '^[[:space:]]*apiVersion:[[:space:]]*kustomize\.toolkit\.fluxcd\.io/' "$kust"; then
    echo "FAIL: $dir"
    echo "      a Flux Kustomization CR named kustomization.yaml shadows the kustomize config and can never be built from this path: rename it or move it to clusters/"
    FAIL=$((FAIL + 1))
    FAILED_DIRS+=("$dir")
    echo "SKIP (kustomize build fails, see layer 2): $dir"
    BUILD_FAILED=$((BUILD_FAILED + 1))
    SKIPPED_BUILD=$((SKIPPED_BUILD + 1))
    SKIPPED_DIRS+=("$dir")
    continue
  fi
  if is_parked "$kust"; then
    # Layer-2 line always (mirrors validate-kustomize.sh, which never builds
    # parked files). For the other two consumers, mirror their exact probes:
    # 0-byte files are skipped everywhere; non-empty-but-parked files
    # (comments-only, bare `resources:`) are still probed once — kubeconform
    # and coverage build them today, so skipping them would change the bundle
    # and the SKIP counters. One extra build only for such edge files.
    echo "SKIP (empty placeholder): $dir"
    SKIPPED_EMPTY=$((SKIPPED_EMPTY + 1))
    if [ ! -s "$kust" ]; then
      EMPTY=$((EMPTY + 1))
      continue
    fi
    if out="$(kustomize build "$dir" 2>&1)"; then
      [ "$FIRST" = "1" ] || printf '\n---\n' >> "$BUNDLE"
      FIRST=0
      printf '%s\n' "$out" | strip_sops >> "$BUNDLE"
      RENDERED+=("$dir")
      if printf '%s\n' "$out" | python3 -c 'import sys
api = kind = None
def emit():
    global api, kind
    if api and kind:
        print(f"{api}|{kind}")
    api = kind = None
for raw in sys.stdin:
    line = raw.rstrip("\n")
    s = line.strip()
    if s == "---" or s == "...":
        emit()
        continue
    if line.startswith("apiVersion:"):
        api = line.split(":", 1)[1].strip()
    elif line.startswith("kind:"):
        kind = line.split(":", 1)[1].strip()
emit()
' >>"$PAIRS" 2>/dev/null; then
        RENDERED_N=$((RENDERED_N + 1))
      else
        SKIPPED_BUILD=$((SKIPPED_BUILD + 1))
        SKIPPED_DIRS+=("$dir")
      fi
    else
      echo "SKIP (kustomize build fails, see layer 2): $dir"
      BUILD_FAILED=$((BUILD_FAILED + 1))
      SKIPPED_BUILD=$((SKIPPED_BUILD + 1))
      SKIPPED_DIRS+=("$dir")
    fi
    continue
  fi
  # Single build per overlay; all three consumers read this one output.
  if out="$(kustomize build "$dir" 2>&1)"; then
    PASS=$((PASS + 1))
    [ "$FIRST" = "1" ] || printf '\n---\n' >> "$BUNDLE"
    FIRST=0
    printf '%s\n' "$out" | strip_sops >> "$BUNDLE"
    RENDERED+=("$dir")
    if printf '%s\n' "$out" | python3 -c 'import sys
api = kind = None
def emit():
    global api, kind
    if api and kind:
        print(f"{api}|{kind}")
    api = kind = None
for raw in sys.stdin:
    line = raw.rstrip("\n")
    s = line.strip()
    if s == "---" or s == "...":
        emit()
        continue
    if line.startswith("apiVersion:"):
        api = line.split(":", 1)[1].strip()
    elif line.startswith("kind:"):
        kind = line.split(":", 1)[1].strip()
emit()
' >>"$PAIRS" 2>/dev/null; then
      RENDERED_N=$((RENDERED_N + 1))
    else
      SKIPPED_BUILD=$((SKIPPED_BUILD + 1))
      SKIPPED_DIRS+=("$dir")
    fi
  else
    echo "FAIL: $dir"
    printf '%s\n' "$out" | head -5 | sed 's/^/      /' || true
    FAIL=$((FAIL + 1))
    FAILED_DIRS+=("$dir")
    echo "SKIP (kustomize build fails, see layer 2): $dir"
    BUILD_FAILED=$((BUILD_FAILED + 1))
    SKIPPED_BUILD=$((SKIPPED_BUILD + 1))
    SKIPPED_DIRS+=("$dir")
  fi
done < <(find "${ROOTS[@]}" -path '*/charts/*' -prune -o -path '*/templates/*' -prune -o -type f -name 'kustomization.yaml' -print0 2>/dev/null)

echo "---"
echo "PASS: $PASS | FAIL: $FAIL | SKIP (empty): $SKIPPED_EMPTY"

if [ "$FAIL" -gt 0 ]; then
  echo "Failed overlays:"
  printf '  - %s\n' "${FAILED_DIRS[@]}"
fi

echo "---"
echo "Rendered ${#RENDERED[@]} overlays into one bundle."

L3_RC=0
# kubeconform stdin streaming of this large multi-doc bundle is nondeterministic
# in 0.8.0 (4/6 failures on an identical bundle that passed 6/6 by file path).
if kubeconform "${KUBECONFORM_FLAGS[@]}" "$BUNDLE"; then
  echo "PASS: ${#RENDERED[@]} overlays | SKIP (build): $BUILD_FAILED | SKIP (empty): $EMPTY"
else
  L3_RC=1
  # Phase 2: attribute failures per overlay (cache-warm, fast) — verbatim.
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
fi

echo "---"
if [ "$SKIPPED_BUILD" -gt 0 ]; then
  echo "SKIP (unrendered overlays — excluded from comparison; layer 2's job):"
  printf '  - %s\n' "${SKIPPED_DIRS[@]}"
fi

export NATIVE_GROUPS SKIP_KINDS EXPECTED_ABSENT RENDERED_N SKIPPED_BUILD
COVERAGE_RC=0
python3 - "$PAIRS" "$SCHEMAS_DIR" <<'EOF' || COVERAGE_RC=$?
import os, sys
pairs_file, schemas_dir = sys.argv[1], sys.argv[2]
native = set(os.environ["NATIVE_GROUPS"].split())
skip = set(os.environ["SKIP_KINDS"].split())
absent = set(os.environ["EXPECTED_ABSENT"].split())
expected = {}
with open(pairs_file) as f:
    for line in f:
        line = line.strip()
        if not line or "|" not in line:
            continue
        api, kind = line.split("|", 1)
        if "/" not in api or not kind:
            continue
        if kind in skip:
            continue
        group, ver = api.split("/", 1)
        if group in native or not ver:
            continue
        expected[f"{group}/{kind.lower()}_{ver}.json"] = f"{group}|{kind}"
on_disk = set()
for root, _, fs in os.walk(schemas_dir):
    for name in fs:
        if name.endswith(".json"):
            on_disk.add(os.path.relpath(os.path.join(root, name), schemas_dir))
missing = sorted(set(expected) - on_disk)
unexpected = [m for m in missing if expected[m] not in absent]
accepted = [m for m in missing if expected[m] in absent]
orphans = sorted(on_disk - set(expected))
print(f"overlays rendered: {os.environ['RENDERED_N']} | "
      f"unrendered (layer-2 job, excluded): {os.environ['SKIPPED_BUILD']}")
print(f"rendered non-native pairs: {len(expected)} | vendored files: {len(on_disk)}")
for m in unexpected:
    print(f"GAP: {m}  <- {expected[m]}")
for m in accepted:
    print(f"accepted-absent (D3): {m}  <- {expected[m]}")
for o in orphans:
    print(f"orphan (notice only): {o}")
if unexpected:
    print(f"FAIL: {len(unexpected)} unexpected coverage gap(s) — "
          "run scripts/vendor-crd-schemas.sh and review the diff")
    sys.exit(1)
print(f"PASS: no unexpected gaps "
      f"({len(accepted)} D3-accepted, {len(orphans)} orphans)")
EOF

if [ "$COVERAGE_RC" -ne 0 ]; then
  echo "(coverage gaps are SIGNAL-only: visible above, never block this job)"
fi

if [ "$FAIL" -gt 0 ] || [ "$L3_RC" -ne 0 ]; then
  exit 1
fi
exit 0
