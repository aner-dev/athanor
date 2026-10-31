#!/usr/bin/env bash
#
# check-vocabulary.sh — SIGNAL-first alias sweep for the homelab vocabulary.
#
# WHAT: fails on NEW occurrences of forbidden vocabulary aliases
#   (container-pipeline, image-build, image_pipeline) in the swept scopes
#   (docs/, .agents/skills/, scripts/). Unqualified "pipeline" is reported
#   as INFO only — the observability/alerts domain uses it legitimately
#   (alerts pipeline, telemetry pipeline) and blind-gating it would redden
#   every PR until someone qualifies prose nobody asked to touch.
#
# WHY SIGNAL-first: a GATE job with no baseline mechanism cannot be wired as
#   a GATE at all (repo doctrine: zero NEW failures vs a recorded baseline,
#   never absolute green on a known-red base). Promotion to GATE happens only
#   with its own change + baseline file. Until then this script reports;
#   CI may run it with continue-on-error and the promotion condition written
#   next to it.
#
# BASELINE: --baseline <file> lists accepted hits (rg -n output lines) that
#   are grandfathered. NEW = hits minus baseline lines (exact match). With
#   no baseline, any hit is NEW. A baseline that records findings also fails
#   on a STALE entry is NOT implemented here — keep the baseline exact and
#   prune it when the offending line moves or disappears (rg re-run diffs it).
#
# Exit codes: 0 clean (or INFO-only), 1 NEW forbidden-alias hits, 2 usage error.
#
set -euo pipefail

SCOPE=(docs/ .agents/skills/ scripts/)
PATTERN='container-pipeline|image-build|image_pipeline'
# Self-exclusion: the script names the pattern it sweeps, and the glossary
# SSOT names the forbidden aliases to forbid them (Avoid + Rejected rows).
# Neither is a usage violation, so both are excluded from the FAIL scan.
EXCLUDE_GLOBS=(--glob '!scripts/check-vocabulary.sh' --glob '!docs/conventions/ubiquitous-language.md')
BASELINE=""

usage() {
  echo "usage: $(basename "$0") [--baseline <file>]" >&2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --baseline)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      BASELINE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done

if [[ -n "$BASELINE" && ! -f "$BASELINE" ]]; then
  echo "baseline not found: $BASELINE" >&2
  exit 2
fi

HITS_FILE="$(mktemp)"
trap 'rm -f "$HITS_FILE"' EXIT

# Forbidden aliases: case-sensitive, exit 0 from rg means hits found.
if rg -n --no-heading -S "$PATTERN" "${EXCLUDE_GLOBS[@]}" "${SCOPE[@]}" >"$HITS_FILE" 2>/dev/null; then
  :
else
  rg_status=$?
  if [[ $rg_status -eq 1 ]]; then
    : >"$HITS_FILE" # no matches
  else
    echo "rg failed (status $rg_status) — tooling error, not a vocabulary verdict" >&2
    exit 2
  fi
fi

NEW_FILE="$(mktemp)"
trap 'rm -f "$HITS_FILE" "$NEW_FILE"' EXIT
if [[ -n "$BASELINE" ]]; then
  grep -Fxv -f "$BASELINE" "$HITS_FILE" >"$NEW_FILE" || : # grep 1 = all filtered
else
  cp "$HITS_FILE" "$NEW_FILE"
fi

# INFO-only: unqualified "pipeline" census (never gates).
INFO_COUNT="$(rg -c --no-heading -S '[^a-z-]pipeline' "${SCOPE[@]}" 2>/dev/null | awk -F: '{s+=$NF} END {print s+0}')"

NEW_COUNT="$(wc -l <"$NEW_FILE" | tr -d ' ')"
TOTAL_COUNT="$(wc -l <"$HITS_FILE" | tr -d ' ')"

echo "vocabulary sweep: $TOTAL_COUNT forbidden-alias hit(s), $NEW_COUNT NEW, $INFO_COUNT unqualified-pipeline (info-only)"
if [[ "$NEW_COUNT" -gt 0 ]]; then
  echo "--- NEW hits ---"
  cat "$NEW_FILE"
  echo "--- end (SIGNAL: forbidden aliases above; qualify or add to baseline with its own change) ---"
  exit 1
fi
echo "clean: no NEW forbidden-alias hits"
