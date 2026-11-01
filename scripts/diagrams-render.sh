#!/usr/bin/env bash
# diagrams-render.sh — S2 single-source render.
# docs/diagrams/*.d2 is the only source of truth; SVGs render beside them;
# the portfolio consumes by mechanical copy into src/portfolio-site/static/img/.
# Never hand-edit any *.svg — edit the .d2 and re-render.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/docs/diagrams"
DEST="$ROOT/src/portfolio-site/static/img"

mkdir -p "$DEST"

count=0
for src in "$SRC"/*.d2; do
  out="${src%.d2}.svg"
  d2 "$src" "$out"
  count=$((count + 1))
done

for svg in "$SRC"/*.svg; do
  cp "$svg" "$DEST/"
done

echo "diagrams-render: $count .d2 -> .svg, copied to $DEST"
