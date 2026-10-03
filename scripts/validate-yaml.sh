#!/usr/bin/env bash
set -euo pipefail

# Layer-1 YAML validation harness (ODD pilot, report-only, advisory).
# Wraps yamllint (syntax/style) + yayamlls (schema) as SIGNAL, never gate:
# this script ALWAYS exits 0, even when a validator reports findings or a
# validator binary is missing (that phase degrades to SKIP with a warning).
# Enforcement is a separate task; promotion to a gate needs its own change.
#
# Scope is SOURCE files only: default roots `apps clusters infrastructure`,
# honoring the .yamllint ignore list. yamllint applies .yamllint on its own;
# yayamlls has no ignore flag (only -render and -root), so the harness passes
# it the same explicit pre-filtered file list instead of directories. This
# keeps vendored chart/template noise (e.g. **/charts/**, **/templates/**)
# out of both phases.
#
# yayamlls runs raw `validate` WITHOUT --render (render shells out to
# git/helm -- explicitly out of scope) and WITHOUT JSON output: no
# machine-readable flag exists, so text diagnostics (path:line:col: message)
# are JSON-wrapped by this harness. --root is pinned to the repo root.
# yamllint comes from the global mise config; if it is missing the harness
# warns on stderr and continues (never fails).
#
# Usage:
#   scripts/validate-yaml.sh [dir...]   (no args = apps clusters infrastructure)
#   scripts/validate-yaml.sh -h|--help
#   Unknown flags are a usage error (exit 2); everything else exits 0.
#
# Requires: yamllint on PATH, yayamlls on PATH (mise shims) with a
# `mise x github:home-operations/yayamlls@0.3.2` fallback, python3 for the
# JSON summary block (minimal fallback without findings if absent).

usage() {
  echo "Usage: scripts/validate-yaml.sh [dir...]"
  echo "  No args = validate apps clusters infrastructure (source files only)."
  echo "  -h, --help = print this help."
}

for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
    -*) echo "error: unknown flag: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

if [ $# -eq 0 ]; then set -- apps clusters infrastructure; fi
ROOTS=("$@")

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$REPO_ROOT"

# Discovery: enumerate *.yaml/*.yml under the roots, pruning subtrees the
# .yamllint ignore list excludes (vendor/charts/templates/.terraform plus
# repo-level .git/.forgejo/mirrors and infrastructure/crds).
declare -a SEARCH_DIRS=()
declare -a EXTRA_FILES=()
for root in "${ROOTS[@]}"; do
  if [ -f "$root" ]; then
    case "$root" in
      *.yaml|*.yml) EXTRA_FILES+=("$root") ;;
      *) echo "WARN: not a YAML file, skipping: $root" >&2 ;;
    esac
  elif [ -d "$root" ]; then
    SEARCH_DIRS+=("$root")
  else
    echo "WARN: path not found, skipping: $root" >&2
  fi
done

declare -a FILES=()
if [ "${#SEARCH_DIRS[@]}" -gt 0 ]; then
  mapfile -d '' FILES < <(find "${SEARCH_DIRS[@]}" \
    -path '*/.git/*' -prune -o \
    -path '*/.forgejo/*' -prune -o \
    -path '*/mirrors/*' -prune -o \
    -path '*/vendor/*' -prune -o \
    -path '*/charts/*' -prune -o \
    -path '*/templates/*' -prune -o \
    -path '*/.terraform/*' -prune -o \
    -path '*/infrastructure/crds/*' -prune -o \
    -type f \( -name '*.yaml' -o -name '*.yml' \) -print0 2>/dev/null \
    | sort -zu) || true
fi
FILES+=("${EXTRA_FILES[@]}")

LINT_RAW="$(mktemp)"
YAYA_RAW="$(mktemp)"
trap 'rm -f "$LINT_RAW" "$YAYA_RAW"' EXIT

echo "[validate-yaml] Layer-1 advisory harness (report-only, always exits 0)"
echo "[validate-yaml] Root: $REPO_ROOT | Scope: $* | Files: ${#FILES[@]}"

if [ "${#FILES[@]}" -eq 0 ]; then
  echo "SKIP: no source YAML files under: $*"
fi

# Phase 1: yamllint over the source scope. Validator exit is signal, not
# gate: captured without tripping `set -e`, phase 2 always runs next.
echo "--- Phase 1: yamllint (syntax/style) ---"
LINT_RC=0
LINT_SKIPPED=0
if [ "${#FILES[@]}" -eq 0 ]; then
  echo "(no files, skipped)"
  LINT_SKIPPED=1
elif ! command -v yamllint &>/dev/null; then
  echo "WARN: yamllint is not installed, skipping phase 1 (advisory only)" >&2
  LINT_SKIPPED=1
else
  yamllint "${FILES[@]}" >"$LINT_RAW" 2>&1 || LINT_RC=$?
  if [ -s "$LINT_RAW" ]; then
    cat "$LINT_RAW"
  else
    echo "(clean)"
  fi
fi
if [ "$LINT_RC" -ne 0 ]; then
  echo "[yamllint] reported issues (validator exit $LINT_RC) - signal only, not a gate"
fi

# Phase 2: yayamlls validate over the SAME scope, --root pinned to the repo
# root. Resolves via mise shims on PATH, else the pinned `mise x` form.
echo "--- Phase 2: yayamlls validate (schema) ---"
YAYA_RC=0
YAYA_SKIPPED=0
YAYAMLLS=()
if command -v yayamlls &>/dev/null; then
  YAYAMLLS=(yayamlls)
elif command -v mise &>/dev/null; then
  YAYAMLLS=(mise x "github:home-operations/yayamlls@0.3.2" -- yayamlls)
fi
if [ "${#FILES[@]}" -eq 0 ]; then
  echo "(no files, skipped)"
  YAYA_SKIPPED=1
elif [ "${#YAYAMLLS[@]}" -eq 0 ]; then
  echo "WARN: yayamlls is not installed, skipping phase 2 (advisory only)" >&2
  YAYA_SKIPPED=1
else
  "${YAYAMLLS[@]}" validate --root "$REPO_ROOT" -- "${FILES[@]}" >"$YAYA_RAW" 2>&1 || YAYA_RC=$?
  if [ -s "$YAYA_RAW" ]; then
    cat "$YAYA_RAW"
  else
    echo "(clean)"
  fi
fi
if [ "$YAYA_RC" -ne 0 ]; then
  echo "[yayamlls] reported issues (validator exit $YAYA_RC) - signal only, not a gate"
fi

# Machine-readable JSON summary block. Shape mirrors the flux-schema pilot
# Report envelope (kind/apiVersion/summary with valid/invalid/skipped);
# yamllint stays simple pass/fail counts. Semantics: valid = scanned files
# with zero yayamlls findings, invalid = files with >=1 finding, skipped = 0
# (text mode reports no skips; field kept for envelope parity).
echo "--- JSON summary ---"
if command -v python3 &>/dev/null; then
  counters="$(python3 - "$LINT_RAW" "$YAYA_RAW" "${#FILES[@]}" <<'EOF'
import re, sys
lint_raw, yaya_raw, scanned = sys.argv[1], sys.argv[2], int(sys.argv[3])
errors = warnings = 0
lint_files = set()
with open(lint_raw) as f:
    for line in f:
        m = re.match(r'^\s+(\d+):(\d+)\s+(error|warning)\b', line)
        if m:
            if m.group(3) == 'error':
                errors += 1
            else:
                warnings += 1
        elif line.strip() and not line[0].isspace():
            lint_files.add(line.strip())
invalid_files = set()
findings = 0
with open(yaya_raw) as f:
    for line in f:
        line = line.strip()
        if re.match(r'^.+:\d+:\d+:\s?.*$', line):
            invalid_files.add(line.rsplit(':', 3)[0])
            findings += 1
print("%d %d %d %d %d %d" % (
    errors, warnings, len(lint_files),
    scanned - len(invalid_files), len(invalid_files), findings,
))
EOF
)"
  read -r LINT_E LINT_W LINT_F YAYA_V YAYA_I YAYA_N <<< "$counters"
  # Status mirrors each validator's own exit code (observed yamllint 1.38.0:
  # warnings-only exits 0, errors exit nonzero), so warnings alone stay pass.
  if [ "$LINT_SKIPPED" -eq 1 ]; then LINT_STATUS="skip"; elif [ "$LINT_RC" -eq 0 ]; then LINT_STATUS="pass"; else LINT_STATUS="fail"; fi
  if [ "$YAYA_SKIPPED" -eq 1 ]; then YAYA_SUMMARY_STATUS="skip"; elif [ "$YAYA_RC" -eq 0 ]; then YAYA_SUMMARY_STATUS="pass"; else YAYA_SUMMARY_STATUS="fail"; fi
  echo "[yamllint] errors=$LINT_E warnings=$LINT_W files-with-issues=$LINT_F status=$LINT_STATUS (advisory only)"
  echo "[yayamlls] valid=$YAYA_V invalid=$YAYA_I skipped=0 findings=$YAYA_N status=$YAYA_SUMMARY_STATUS (advisory only)"
  python3 - "$LINT_RAW" "$YAYA_RAW" "$REPO_ROOT" "$*" "${#FILES[@]}" "$LINT_STATUS" "$YAYA_SUMMARY_STATUS" <<'EOF'
import json, re, sys
lint_raw, yaya_raw, root, scope, scanned, lint_status, yaya_status = (
    sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4],
    int(sys.argv[5]), sys.argv[6], sys.argv[7],
)
errors = warnings = 0
with open(lint_raw) as f:
    for line in f:
        m = re.match(r'^\s+(\d+):(\d+)\s+(error|warning)\b', line)
        if m:
            if m.group(3) == 'error':
                errors += 1
            else:
                warnings += 1
findings = []
invalid_files = set()
with open(yaya_raw) as f:
    for line in f:
        line = line.rstrip('\n')
        if not line.strip():
            continue
        m = re.match(r'^(.+):(\d+):(\d+):\s?(.*)$', line)
        if m:
            path, line_no, col_no, msg = m.groups()
            invalid_files.add(path)
            findings.append({"file": path, "line": int(line_no),
                             "col": int(col_no), "message": msg})
        else:
            findings.append({"file": "", "line": 0, "col": 0,
                             "message": line.strip()})
doc = {
    "kind": "Report",
    "apiVersion": "schema.plugin.fluxcd.io/v1beta1",
    "harness": "scripts/validate-yaml.sh",
    "mode": "report-only",
    "root": root,
    "scope": scope.split(),
    "filesScanned": scanned,
    "yamllint": {"errors": errors, "warnings": warnings,
                 "status": lint_status},
    "yayamlls": {
        "kind": "Report",
        "apiVersion": "schema.plugin.fluxcd.io/v1beta1",
        "summary": {"valid": scanned - len(invalid_files),
                    "invalid": len(invalid_files), "skipped": 0},
        "status": yaya_status,
        "findings": findings,
    },
}
print(json.dumps(doc, indent=2))
EOF
else
  echo "WARN: python3 is not installed, emitting counts-only JSON (advisory only)" >&2
  printf '{"kind":"Report","apiVersion":"schema.plugin.fluxcd.io/v1beta1",'
  printf '"harness":"scripts/validate-yaml.sh","mode":"report-only",'
  printf '"filesScanned":%d,"note":"python3 missing, findings omitted"}\n' "${#FILES[@]}"
fi

echo "[validate-yaml] done: report-only, exit 0 (signal, not gate)"

# Report-only harness: always exit 0 (usage errors above exit 2 instead).
exit 0
