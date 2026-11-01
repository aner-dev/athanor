#!/usr/bin/env bash
# diagrams-check.sh — S3 drift is a failure.
# Re-renders every docs/diagrams/*.d2 to temp and diffs against the committed
# *.svg beside it plus its mechanical copy in src/portfolio-site/static/img/.
# Exit non-zero on any divergence. Read-only: never writes the tree.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/docs/diagrams"
DEST="$ROOT/src/portfolio-site/static/img"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail=0
for src in "$SRC"/*.d2; do
  base="$(basename "$src" .d2)"
  committed="$SRC/$base.svg"
  copy="$DEST/$base.svg"
  rendered="$TMP/$base.svg"

  if [ ! -f "$committed" ]; then
    echo "::error::diagrams-check: missing committed SVG for $base (run diagrams:render)"
    fail=1
    continue
  fi

  d2 "$src" "$rendered" >/dev/null

  if ! diff -q "$rendered" "$committed" >/dev/null; then
    echo "::error::diagrams-check: drift in $base.svg — .d2 changed without re-render"
    fail=1
  fi

  if [ ! -f "$copy" ]; then
    echo "::error::diagrams-check: missing portfolio copy $base.svg (run diagrams:render)"
    fail=1
  elif ! diff -q "$committed" "$copy" >/dev/null; then
    echo "::error::diagrams-check: portfolio copy diverged for $base.svg — re-copy, never hand-edit"
    fail=1
  fi
done

# Stale copies: SVGs in the portfolio dir with no .d2 source are unowned.
for copy in "$DEST"/*.svg; do
  [ -e "$copy" ] || break
  base="$(basename "$copy" .svg)"
  if [ ! -f "$SRC/$base.d2" ]; then
    echo "::error::diagrams-check: stale portfolio copy $base.svg has no .d2 source"
    fail=1
  fi
done

if [ "$fail" -ne 0 ]; then
  echo "diagrams-check: DRIFT — fail"
  exit 1
fi
echo "diagrams-check: clean"
