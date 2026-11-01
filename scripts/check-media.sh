#!/usr/bin/env bash
# check-media.sh — docs/media/ contract (SIGNAL).
#
# Rules:
#   1. Only *.svg and *.png live in docs/media/ (SVG preferred: diffable, tiny).
#      Anything else (binaries, exports, strays) fails.
#   2. No file exceeds 512 KiB. Larger assets do not belong in git; re-export
#      smaller or link them from outside the repo.
#   3. Every *.svg must be well-formed XML (python3 stdlib parser; the CI image
#      ships python3 via apt, same as the other static checks).
#   4. Every docs/media/<file> reference from a markdown file must resolve to
#      a committed file or directory (grep, not rg: gate-toolchain policy).
#
# Read-only. No cluster, no secrets, no network.
set -euo pipefail

MEDIA_DIR="docs/media"
MAX_BYTES=524288 # 512 KiB
FAIL=0

if [ ! -d "$MEDIA_DIR" ]; then
  echo "::error::check-media: $MEDIA_DIR/ missing — the README banner lives there."
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "::error::check-media: python3 not on PATH (needed for the SVG well-formedness check)."
  exit 1
fi

while IFS= read -r f; do
  [ -n "$f" ] || continue
  case "$f" in
    *.svg|*.png) ;;
    *)
      echo "::error::check-media: $f has a forbidden extension (only .svg and .png allowed in $MEDIA_DIR/)."
      FAIL=1
      continue
      ;;
  esac
  bytes=$(wc -c < "$f")
  if [ "$bytes" -gt "$MAX_BYTES" ]; then
    echo "::error::check-media: $f is ${bytes} bytes (cap ${MAX_BYTES}) — re-export smaller."
    FAIL=1
  fi
  case "$f" in
    *.svg)
      if ! python3 -c 'import sys, xml.dom.minidom; xml.dom.minidom.parse(sys.argv[1])' "$f" 2>/dev/null; then
        echo "::error::check-media: $f is not well-formed XML."
        FAIL=1
      fi
      ;;
  esac
done < <(find "$MEDIA_DIR" -type f | sort)

# Dangling references: every docs/media/<file> path named in markdown must exist
# (a trailing directory name is fine — e.g. docs/media/logos/).
while IFS= read -r ref; do
  [ -n "$ref" ] || continue
  if [ ! -f "$ref" ] && [ ! -d "$ref" ]; then
    echo "::error::check-media: dangling reference to $ref (no such file)."
    FAIL=1
  fi
done < <(grep -rhoE 'docs/media/[A-Za-z0-9._-]+' --include='*.md' . 2>/dev/null | sort -u || true)

if [ "$FAIL" -ne 0 ]; then
  echo "check-media: FAILED"
  exit 1
fi
echo "check-media: OK"
