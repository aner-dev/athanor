#!/usr/bin/env bash
# ci-docs-only.sh — classify a branch diff for the verified `[skip ci]` convention.
#
# Prints `docs-only` (exit 0) when every changed path is inert documentation:
#   docs/**  except docs/adr/** and docs/til/**   (ADR lint and TIL index gates)
#   odd/**                                        (ODD trackers and mirrors)
# Anything else, including an empty diff, prints `mixed` (exit 1). Exit 2 is a
# usage or git error. See docs/conventions/ci-workflow-standard.md.
#
# Usage:
#   scripts/ci-docs-only.sh --base forgejo/main
#   scripts/ci-docs-only.sh --base main --quiet

set -euo pipefail

BASE="forgejo/main"
QUIET=0

usage() {
  printf 'usage: %s --base <ref> [--quiet]\n' "${0##*/}" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base)
      [[ $# -ge 2 ]] || usage
      BASE="$2"
      shift 2
      ;;
    --quiet)
      QUIET=1
      shift
      ;;
    -h|--help)
      usage
      ;;
    *)
      usage
      ;;
  esac
done

if ! git rev-parse --verify --quiet "${BASE}^{commit}" >/dev/null; then
  printf 'error: base ref not found: %s\n' "$BASE" >&2
  exit 2
fi

if ! CHANGED="$(git diff --name-only "${BASE}...HEAD")"; then
  printf 'error: git diff failed for %s...HEAD\n' "$BASE" >&2
  exit 2
fi

if [[ -z "$CHANGED" ]]; then
  [[ "$QUIET" -eq 1 ]] || printf 'mixed\n'
  exit 1
fi

while IFS= read -r path; do
  [[ -n "$path" ]] || continue
  case "$path" in
    docs/adr/*|docs/til/*)
      [[ "$QUIET" -eq 1 ]] || printf 'mixed\n'
      exit 1
      ;;
    docs/*|odd/*)
      ;;
    *)
      [[ "$QUIET" -eq 1 ]] || printf 'mixed\n'
      exit 1
      ;;
  esac
done <<< "$CHANGED"

[[ "$QUIET" -eq 1 ]] || printf 'docs-only\n'
exit 0
