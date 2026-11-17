#!/usr/bin/env bash
#
# check-trivy-config.sh — SIGNAL check for `trivy config` misconfigs over IaC.
#
# WHAT: runs `trivy config --severity HIGH,CRITICAL` over --scope-dir (default
#   `apps`) and reports findings not covered by --baseline (default
#   tests/security/trivy-config-accepted.yaml).
#
# WHY SIGNAL-only: findings depend on repo content, not on a node; the two
#   grandfathered entries (executor-image root, runner pods/exec) are accepted
#   by design with reasons in the baseline. A new finding is NEW (fix it or
#   accept it here), a baseline entry matching nothing is STALE (prune it).
#
# TOOLING: bash + jq for the report, grep/sed/awk/sort for the baseline —
#   never rg (CI image rule, see scripts/check-vocabulary.sh). trivy runs via
#   `mise exec` in CI; fixtures tests pass --input and never invoke trivy.
#
# Exit codes: 0 clean (no findings, or every finding accepted), 1 NEW or STALE
#   finding, 2 usage error (or missing trivy/jq).
#
set -euo pipefail

SCOPE="apps"
BASELINE="tests/security/trivy-config-accepted.yaml"
SEVERITY="HIGH,CRITICAL"
INPUT=""
SARIF=""

usage() {
  echo "usage: check-trivy-config.sh [--scope-dir DIR] [--baseline FILE] [--severity LIST] [--input JSON] [--sarif FILE]" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --scope-dir) SCOPE="${2:?}"; shift 2 ;;
    --baseline) BASELINE="${2:?}"; shift 2 ;;
    --severity) SEVERITY="${2:?}"; shift 2 ;;
    --input) INPUT="${2:?}"; shift 2 ;;
    --sarif) SARIF="${2:?}"; shift 2 ;;
    -h|--help) usage ;;
    *) echo "unknown arg: $1" >&2; usage ;;
  esac
done

command -v jq >/dev/null 2>&1 || { echo "jq not found on PATH" >&2; exit 2; }

if [ ! -f "$BASELINE" ]; then
  echo "baseline not found: $BASELINE" >&2
  exit 2
fi

FINDINGS="$(mktemp)"
ACCEPTED="$(mktemp)"
MATCHED="$(mktemp)"
NEWF="$(mktemp)"
TMP=""
SARIF_TMP=""
cleanup() {
  rm -f "$FINDINGS" "$ACCEPTED" "$MATCHED" "$NEWF" "$SARIF_TMP"
  if [ -n "$TMP" ]; then rm -rf "$TMP"; fi
}
trap cleanup EXIT
: > "$MATCHED"
: > "$NEWF"

REPORT="$INPUT"
if [ -z "$REPORT" ]; then
  command -v trivy >/dev/null 2>&1 || { echo "trivy not found on PATH (run via mise exec)" >&2; exit 2; }
  [ -d "$SCOPE" ] || { echo "scope dir not found: $SCOPE" >&2; exit 2; }
  TMP="$(mktemp -d)"
  REPORT="$TMP/report.json"
  # --exit-code 0: the JSON is the verdict, not trivy's exit status.
  trivy config --severity "$SEVERITY" --exit-code 0 --format json \
    --output "$REPORT" "$SCOPE" >/dev/null 2>&1 || {
    echo "trivy scan failed for $SCOPE" >&2; exit 2;
  }
fi

# Findings as TSV: ID, severity, target (severity re-filtered so --input
# fixtures behave like a real scan).
jq -r --arg sev "$SEVERITY" '
  ($sev | split(",")) as $sevs
  | (.Results // [])[]
  | select(.Misconfigurations != null)
  | .Target as $t
  | .Misconfigurations[]
  | select(.Severity as $s | $sevs | index($s))
  | "\(.ID)\t\(.Severity)\t\($t)"
' "$REPORT" > "$FINDINGS" || { echo "failed to parse trivy report: $REPORT" >&2; exit 2; }

# Baseline accepted pairs as TSV: ID, target-suffix.
awk '
  /^[[:space:]]*- id:/ { id=$3 }
  /^[[:space:]]*target:/ { t=$2; gsub(/"/, "", t); print id "\t" t; id="" }
' "$BASELINE" > "$ACCEPTED"

TAB="$(printf '\t')"
NEW=0
STALE=0
while IFS="$TAB" read -r fid fsev ftgt; do
  [ -n "$fid" ] || continue
  hit=0
  while IFS="$TAB" read -r aid atgt; do
    [ -n "$aid" ] || continue
    # Suffix match: trivy Targets are relative to the scanned root.
    if [ "$fid" = "$aid" ] && { [ "$ftgt" = "$atgt" ] || [ "${ftgt##*/"$atgt"}" != "$ftgt" ]; }; then
      hit=1
      printf '%s|%s\n' "$aid" "$atgt" >> "$MATCHED"
      break
    fi
  done < "$ACCEPTED"
  if [ "$hit" -eq 0 ]; then
    printf '%s\t%s\t%s\n' "$fid" "$fsev" "$ftgt" >> "$NEWF"
    NEW=$((NEW + 1))
  fi
done < "$FINDINGS"

sort -u "$MATCHED" -o "$MATCHED"
while IFS="$TAB" read -r aid atgt; do
  [ -n "$aid" ] || continue
  if ! grep -qFx "$aid|$atgt" "$MATCHED"; then
    echo "STALE: baseline entry $aid $atgt matches no finding (prune it)" >&2
    STALE=$((STALE + 1))
  fi
done < "$ACCEPTED"

if [ -n "$SARIF" ]; then
  SARIF_TMP="$(mktemp)"
  # shellcheck disable=SC2016 # literal $schema key in SARIF JSON
  jq -R -s --arg schema 'https://json.schemastore.org/sarif-2.1.0.json' '
    split("\n") | map(select(length > 0) | split("\t"))
    | map({"ruleId": ("trivy-" + .[0]), "level": "error",
           "message": {"text": (.[0] + " " + .[1] + " " + .[2])}})
    | {"version": "2.1.0", "$schema": $schema,
       "runs": [{"tool": {"driver": {"name": "check-trivy-config", "rules": []}},
                 "results": .}]}
  ' "$NEWF" > "$SARIF_TMP" && mv "$SARIF_TMP" "$SARIF"
fi

if [ "$NEW" -gt 0 ]; then
  echo "NEW: $NEW finding(s) not in $BASELINE (fix or accept with reason):" >&2
  while IFS="$TAB" read -r fid fsev ftgt; do
    [ -n "$fid" ] || continue
    echo "  NEW $fid $fsev $ftgt" >&2
  done < "$NEWF"
  exit 1
fi
if [ "$STALE" -gt 0 ]; then
  echo "STALE: $STALE baseline entr(ies) match nothing but findings are clean otherwise ($BASELINE)" >&2
  exit 1
fi
COUNT="$(grep -c . "$FINDINGS" || true)"
echo "CLEAN: $COUNT finding(s), all accepted ($BASELINE)"
