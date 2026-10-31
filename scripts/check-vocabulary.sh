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
# TOOLING: grep, NOT rg. ripgrep is a dev-only tool in mise.toml and is absent
#   from the CI image bake spec (docs/conventions/ci-workflow-standard.md), so a
#   gate-family script (every scripts/check-*.sh, wired or not) that shells out
#   to it dies in CI — tests/scripts/test-gates-image-tools.sh guards this.
#   The -i flag preserves the old rg -S (smart-case) behavior: the alias pattern
#   is all lowercase, so the original matched case-insensitively
#   (Container-Pipeline, IMAGE-BUILD count as hits). INFO census uses -i too.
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
# Neither is a usage violation, so both are excluded from the FAIL scan
# (--exclude matches basenames; both are unique in the swept scopes).
# charts/ mirrors the root .ignore (`**/charts/`): the old rg-based scan never
# saw vendored manifests via rg's implicit ignore rule, and the grep port must
# not silently widen the scope.
GREP_EXCLUDES=(--exclude=check-vocabulary.sh --exclude=ubiquitous-language.md
  --exclude-dir=charts)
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

# Forbidden aliases: grep -i preserves the old rg -S (smart-case) semantics —
# the pattern is all lowercase, so uppercase variants count as hits. Exit 0
# means hits found, 1 means no matches (same convention rg used).
if grep -rnI -E -i "$PATTERN" "${GREP_EXCLUDES[@]}" "${SCOPE[@]}" >"$HITS_FILE" 2>/dev/null; then
  :
else
  grep_status=$?
  if [[ $grep_status -eq 1 ]]; then
    : >"$HITS_FILE" # no matches
  else
    echo "grep failed (status $grep_status) — tooling error, not a vocabulary verdict" >&2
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

# INFO-only: unqualified "pipeline" census (never gates; -i mirrors old rg -S).
# --exclude-dir=charts mirrors .ignore like the old scan did; the two
# self-excluded files ARE counted here, exactly as before (census never
# excluded them). --exclude='*tfplan*' mirrors .gitignore (`*tfplan*`, verified
# via rg --debug): docs/til/2026-01-31-tofu-apply-prod-tfplan.md is TRACKED but
# matches gitignore, so rg hid it and grep counts its 2 mentions. INFO-only;
# the FAIL scan intentionally has no such exclusion (a tracked file carrying a
# real forbidden alias SHOULD be flagged — old hiding was tool accident).
INFO_COUNT="$(grep -rc -E -i '[^a-z-]pipeline' --exclude-dir=charts --exclude='*tfplan*' "${SCOPE[@]}" 2>/dev/null | awk -F: '{s+=$NF} END {print s+0}')"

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
