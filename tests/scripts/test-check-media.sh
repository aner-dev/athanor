#!/usr/bin/env bash
# test-check-media.sh — fixtures-only test for scripts/check-media.sh.
# Everything happens in mktemp dirs; no repo writes.
set -euo pipefail

CHECK="scripts/check-media.sh"
PASS=0
FAIL=0

ok()   { PASS=$((PASS + 1)); echo "  ok: $1"; }
bad()  { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

# $1 = description, $2 = expected exit code, rest = setup already done in $FIX
expect() {
  local desc="$1" want="$2"
  shift 2
  local got=0
  ( cd "$FIX" && bash "$REPO/$CHECK" >/dev/null 2>&1 ) || got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc (exit $got)"; else bad "$desc (want $want, got $got)"; fi
}

REPO="$(pwd)"
if [ ! -x "$REPO/$CHECK" ]; then bad "checker missing at $CHECK"; echo "RESULT: $FAIL failed, $PASS passed"; exit 1; fi

FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
mkdir -p "$FIX/docs/media"

VALID_SVG='<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><rect width="10" height="10"/></svg>'

# 1. green path: valid svg + resolving reference
printf '%s' "$VALID_SVG" > "$FIX/docs/media/a.svg"
printf '# T\n\n![x](docs/media/a.svg)\n' > "$FIX/page.md"
expect "green path passes" 0

# 2. forbidden extension
printf 'x' > "$FIX/docs/media/b.jpg"
expect "forbidden extension fails" 1
rm "$FIX/docs/media/b.jpg"

# 3. oversized file
truncate -s 600K "$FIX/docs/media/big.svg"
expect "oversized file fails" 1
rm "$FIX/docs/media/big.svg"

# 4. malformed svg
printf '<svg><unclosed>' > "$FIX/docs/media/broken.svg"
expect "malformed svg fails" 1
rm "$FIX/docs/media/broken.svg"

# 5. dangling reference
printf '# T\n\n![x](docs/media/ghost.svg)\n' > "$FIX/page.md"
expect "dangling reference fails" 1

# 6. directory reference resolves
mkdir -p "$FIX/docs/media/logos"
printf '%s' "$VALID_SVG" > "$FIX/docs/media/logos/x.svg"
printf '# T\n\nSee docs/media/logos/ for icons.\n' > "$FIX/page.md"
expect "directory reference passes" 0

echo "RESULT: $FAIL failed, $PASS passed"
[ "$FAIL" -eq 0 ]
