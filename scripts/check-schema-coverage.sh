#!/bin/bash
set -euo pipefail

# L3 coverage SIGNAL: every rendered (group, kind, version) must have a vendored
# schema in schemas/ — else kubeconform silently falls back to remote fetch or
# -ignore-missing-schemas. This job makes staleness VISIBLE instead of silent
# (event-driven D2: gaps surface exactly when a new kind enters the tree).
#
# Read-only: renders overlays (like layer 2) and compares filename sets. Writes
# only a mktemp pairs file (TMPDIR, never in-repo). Memory-bounded BY DESIGN:
# extraction streams PER OVERLAY (KBs) — it never materializes the full bundle.
# Piping all renders into one yq/sort invocation OOM-wedged a 27G workstation
# 2026-10-12; do not "simplify" this loop into a single pipeline. yq is also
# WRONG here, not just heavy: yq eval-all cross-products apiVersion/kind across
# docs in one stream (verified 2026-10-03, re-proven 2026-10-12 by 487 phantom
# trust.cert-manager.io pairs), so extraction is a python-STDLIB line scan.
#
# Exit 1 on UNEXPECTED gaps (a kind renders with no vendored file and no accepted
# reason). EXPECTED_ABSENT below is the D3 allowlist: catalog-404 kinds with no
# upstream JSON schema (verified 2026-10-12), permanently riding remote-fallback
# + -ignore-missing-schemas. Orphans (vendored but unrendered) are notice only.
# Empty placeholders and unbuildable overlays are layer 2's job (SKIP semantics,
# mirrors scripts/vendor-crd-schemas.sh) — never gaps. But unrendered overlays are
# ALSO how transient mise-shim failures (GitHub rate-limit windows) manifest:
# a PASS with skipped builds is PARTIAL, so the summary always prints the
# rendered/unrendered denominator — re-run on any skip; CI-baked runs (tools
# pre-installed, no fetching) are authoritative.
#
# Constants mirror scripts/vendor-crd-schemas.sh (extraction scope, NATIVE_GROUPS,
# SKIP_KINDS, lowercase filename mapping); keep both in sync by hand.
#
# Usage:
#   scripts/check-schema-coverage.sh [dir...]
#   No args = apps clusters infrastructure.
#   SCHEMAS_DIR overrides the vendored tree (default: schemas) — testability hook.
#
# Requires: kustomize, python3 (stdlib ONLY — deliberately no pyyaml and no yq:
# the CI image's system python3 is not guaranteed to carry pyyaml, and yq
# eval-all cross-products apiVersion/kind (see above); pairs are plain text).

if [ $# -eq 0 ]; then set -- apps clusters infrastructure; fi
ROOTS=("$@")
SCHEMAS_DIR="${SCHEMAS_DIR:-schemas}"

NATIVE_GROUPS="rbac.authorization.k8s.io storage.k8s.io apps batch apiextensions.k8s.io admissionregistration.k8s.io scheduling.k8s.io"
SKIP_KINDS="VMProbe VMSingle"
# D3 allowlist, "group|Kind" form. Rationale in scripts/vendor-crd-schemas.sh.
EXPECTED_ABSENT="cilium.io|CiliumGatewayClassConfig headscale.infrado.cloud|Headscale headscale.infrado.cloud|HeadscaleUser"

for cmd in kustomize python3; do
  if ! command -v "$cmd" &>/dev/null; then
    echo "Error: $cmd is not installed (the CI setup-mise step guarantees it)."
    exit 2
  fi
done
[ -d "$SCHEMAS_DIR" ] || { echo "Error: schemas dir not found: $SCHEMAS_DIR"; exit 2; }

PAIRS="$(mktemp)"
trap 'rm -f "$PAIRS"' EXIT

WARNED=()
RENDERED=0
SKIPPED_BUILD=0
SKIPPED_DIRS=()
# One render at a time, each streamed through a stdlib scanner that reads
# top-level apiVersion:/kind: lines only (col 0 — kustomize always emits them
# first and unindented; literal-block content is indented and can never
# false-match; a stray --- inside a block at worst re-emits an already-correct
# pair, deduped downstream by set).
while IFS= read -r -d '' kust; do
  dir="$(dirname "$kust")"
  [ -s "$kust" ] || continue
  if kustomize build "$dir" 2>/dev/null | python3 -c 'import sys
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
    RENDERED=$((RENDERED + 1))
  else
    SKIPPED_BUILD=$((SKIPPED_BUILD + 1))
    SKIPPED_DIRS+=("$dir")
  fi
  # Unrendered overlay (content bug OR transient shim/rate-limit flake):
  # layer 2's job to fix, but the denominator below keeps PASS honest.
done < <(find "${ROOTS[@]}" -path '*/charts/*' -prune -o -path '*/templates/*' -prune -o -type f -name 'kustomization.yaml' -print0 2>/dev/null)

if [ "${#WARNED[@]}" -gt 0 ]; then
  echo "WARN (extraction failed, excluded from comparison — investigate if persistent):"
  printf '  - %s\n' "${WARNED[@]}"
fi

if [ "$SKIPPED_BUILD" -gt 0 ]; then
  echo "SKIP (unrendered overlays — excluded from comparison; layer 2's job):"
  printf '  - %s\n' "${SKIPPED_DIRS[@]}"
fi

export NATIVE_GROUPS SKIP_KINDS EXPECTED_ABSENT RENDERED SKIPPED_BUILD
python3 - "$PAIRS" "$SCHEMAS_DIR" <<'EOF'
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
print(f"overlays rendered: {os.environ['RENDERED']} | "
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
