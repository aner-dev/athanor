#!/usr/bin/env bash
set -euo pipefail

# Layer 3 (pilot, report-only): flux-schema validation signal.
# Odd task: odd/tasks/flux-schema-migration-pilot.md (FSP-2). kubeconform stays
# the authoritative gate; this harness is SIGNAL, never gate — it ALWAYS exits 0,
# including validator failures and missing tooling (degrades to SKIP with reason).
#
# Roots, discovery, and bundle approach mirror scripts/validate-kubeconform.sh:
# same default roots (apps clusters infrastructure), same kustomization.yaml
# discovery (pruning charts/ and templates/), same SKIP semantics for empty
# placeholders and overlays whose kustomize build fails (layer 2's job).
#
# Invocation chosen: `flux-schema validate --config .fluxschema.yml -o json -`
# with the kustomize-rendered bundle on stdin (documented pipe form:
# `flux-schema build ./manifests | flux-schema validate -`).
# Rationale:
# - `validate`, not `build`: rendering stays with kustomize so discovery, SKIP
#   semantics, and rendered bytes match the kubeconform harness exactly; the
#   `build` subcommand would re-implement root discovery with different
#   empty/unbuildable-overlay behavior and break parity.
# - Bundle on stdin (`-`), not paths: one validator invocation (same
#   single-invocation speed rationale as the kubeconform redesign), read-only,
#   no cluster contact. Per-document detail lives in the JSON report; the
#   stdout summary carries PASS/FAIL/SKIP counters.
# - Flags come from .fluxschema.yml (--config); `-o json` is repeated on the
#   CLI so the report stays JSON even if the config default changes (CLI wins).
# - Binary is invoked as `flux-schema` (mise toolchain, 0.15.0); NEVER via
#   `flux plugin install` indirection.
#
# Usage:
#   scripts/validate-fluxschema.sh [dir...]
#   No args = validate apps clusters infrastructure.
#   FLUXSCHEMA_REPORT overrides the JSON report path (default: mktemp under /tmp,
#   deliberately NOT in-repo so `git status --porcelain` stays clean).
#
# Requires: kustomize, flux-schema on PATH (mise toolchain), python3 for counters.
# Missing any of them -> SKIP report, still exit 0.

if [ $# -eq 0 ]; then set -- apps clusters infrastructure; fi
ROOTS=("$@")

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$REPO_ROOT"

CONFIG=".fluxschema.yml"
REPORT="${FLUXSCHEMA_REPORT:-$(mktemp "${TMPDIR:-/tmp}/fluxschema-report-XXXXXX.json")}"

# Minimal Report-envelope JSON for harness-level SKIP paths (no validator run).
emit_skip_report() {
  reason="$1"
  python3 - "$REPORT" "$reason" <<'EOF'
import json, sys
path, reason = sys.argv[1], sys.argv[2]
with open(path, "w") as f:
    json.dump({
        "kind": "Report",
        "apiVersion": "schema.plugin.fluxcd.io/v1beta1",
        "harness": "scripts/validate-fluxschema.sh",
        "status": "SKIP",
        "reason": reason,
        "report": None,
    }, f, indent=2)
    f.write("\n")
EOF
  echo "SKIP: $reason"
  echo "JSON report: $REPORT"
}

for cmd in kustomize flux-schema python3; do
  if ! command -v "$cmd" &>/dev/null; then
    emit_skip_report "$cmd is not installed"
    exit 0
  fi
done

CONFIG_ARGS=()
if [ -f "$CONFIG" ]; then
  CONFIG_ARGS=(--config "$CONFIG")
else
  echo "WARN: $CONFIG not found, running with CLI defaults" >&2
fi

BUNDLE="$(mktemp)"
trap 'rm -f "$BUNDLE"' EXIT

RENDERED=0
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
    [ "$FIRST" = "1" ] || printf '\n---\n' >> "$BUNDLE"
    FIRST=0
    printf '%s\n' "$out" >> "$BUNDLE"
    RENDERED=$((RENDERED + 1))
  else
    echo "SKIP (kustomize build fails, see layer 2): $dir"
    BUILD_FAILED=$((BUILD_FAILED + 1))
  fi
done < <(find "${ROOTS[@]}" -path '*/charts/*' -prune -o -path '*/templates/*' -prune -o -type f -name 'kustomization.yaml' -print0 2>/dev/null)

echo "---"
echo "Rendered $RENDERED overlays into one bundle."

if [ "$FIRST" = "1" ]; then
  emit_skip_report "no renderable overlays under: $*"
  exit 0
fi

# Report-only: validator exit code is signal, never gate. Capture it without
# tripping `set -e`, then derive counters from the JSON report.
VALIDATOR_RC=0
flux-schema validate "${CONFIG_ARGS[@]}" -o json - < "$BUNDLE" > "$REPORT" 2>/tmp/fluxschema-stderr.log || VALIDATOR_RC=$?
if [ -s /tmp/fluxschema-stderr.log ]; then
  sed 's/^/      /' /tmp/fluxschema-stderr.log
fi
rm -f /tmp/fluxschema-stderr.log

counters="$(python3 - "$REPORT" <<'EOF'
import json, sys
with open(sys.argv[1]) as f:
    doc = json.load(f)
summary = (doc.get("report") or {}).get("summary", {})
print("%d %d %d %d" % (
    summary.get("total", 0),
    summary.get("valid", 0),
    summary.get("invalid", 0),
    summary.get("skipped", 0),
))
EOF
)"
read -r TOTAL PASS FAIL SKIP <<< "$counters"

echo "---"
if [ "$VALIDATOR_RC" -eq 0 ]; then
  echo "flux-schema: CLEAN (validator exit 0)"
else
  echo "flux-schema: FINDINGS (validator exit $VALIDATOR_RC) — signal only, not a gate"
fi
echo "PASS (valid): $PASS | FAIL (invalid): $FAIL | SKIP (schema): $SKIP | SKIP (build): $BUILD_FAILED | SKIP (empty): $EMPTY | documents: $TOTAL"
echo "JSON report: $REPORT"

# Report-only harness: always exit 0.
exit 0
