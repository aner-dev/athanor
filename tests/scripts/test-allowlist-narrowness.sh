#!/usr/bin/env bash
# tests/scripts/test-allowlist-narrowness.sh
#
# Regression probe for tests/observability/unknown-allowlist.yaml.
#
# The allowlist is what lets the inner-binding check report an UNPROVABLE
# binding as UNKNOWN instead of as a failure. That makes it the one place where
# the gate could be silenced by accident, so its narrowness is asserted here
# rather than trusted. Four properties, each on a scratch copy of the tree (the
# repo tree itself is never touched):
#
#   1. removing an entry turns that binding back into a hard failure
#   2. an EXPIRED entry fails
#   3. the shipped allowlist covers every binding the check calls UNKNOWN -
#      no "binding UNKNOWN and not allowlisted" line
#   4. there is exactly one top-level `entries:` key
#
# Property 3 is an invariant and NOT an absolute exit code, deliberately: the
# `[4] victoriametrics-probe` failure is a repo-owned selector defect (T3.6 /
# PR-2), and the allowlist CANNOT clear it because check [4] consults no
# allowlist at all. So this script has to stay green both before and after that
# fix. See odd/tasks/victoriametrics-round-fix.md D-10 and D-11.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

TREE="$TMP/tree"
mkdir -p "$TREE"
# Copy the WORKING TREE (tracked files), not HEAD: this script has to be runnable
# against uncommitted work, and in CI the two are identical. `git archive` would
# silently test the committed state and miss exactly the edits under review.
(cd "$ROOT" && git ls-files -z | tar --null -cf - -T -) | tar -xf - -C "$TREE"

ALLOWLIST="$TREE/tests/observability/unknown-allowlist.yaml"
CHECK="$TREE/scripts/check-scrape-labels.sh"
PRISTINE="$TMP/pristine.yaml"
cp "$ALLOWLIST" "$PRISTINE"

RUNS=0
expect() { # expect <label> <want_rc> <must_contain>
  local label="$1" want="$2" needle="$3" out rc=0
  RUNS=$((RUNS + 1))
  out="$(bash "$CHECK" 2>&1)" || rc=$?
  if [ "$rc" != "$want" ]; then
    printf 'FAIL %s: rc=%s, wanted %s\n' "$label" "$rc" "$want"
    printf '%s\n' "$out" | tail -5
    exit 1
  fi
  if ! grep -qF "$needle" <<<"$out"; then
    printf 'FAIL %s: output does not contain %s\n' "$label" "$needle"
    exit 1
  fi
  printf 'ok %s\n' "$label"
}

# 3. coverage invariant on the shipped file
RUNS=$((RUNS + 1))
OUT="$(bash "$CHECK" 2>&1)" || true
if grep -qF 'binding UNKNOWN and not allowlisted' <<<"$OUT"; then
  printf 'FAIL coverage: a binding is UNKNOWN and not allowlisted\n'
  grep -F 'binding UNKNOWN and not allowlisted' <<<"$OUT"
  exit 1
fi
printf 'ok coverage\n'

# 1. removing an allowlisted entry makes that binding a hard failure again
python3 - "$ALLOWLIST" <<'PY'
import sys

path = sys.argv[1]
text = open(path).read()
start = text.index("  - id: ntfy-ntfy-scrape")
end = text.index("  - id: ", start + 1)
open(path, "w").write(text[:start] + text[end:])
PY
expect removed-entry 1 'serviceScrape/ntfy/ntfy-scrape'
cp "$PRISTINE" "$ALLOWLIST"

# 2. an expired entry fails
sed -i '0,/^    expires: 2026/s//    expires: 2020/' "$ALLOWLIST"
expect expired 1 'EXPIRED'
cp "$PRISTINE" "$ALLOWLIST"

# 4. exactly one top-level entries: key
RUNS=$((RUNS + 1))
COUNT="$(grep -c '^entries:' "$ALLOWLIST" || true)"
if [ "$COUNT" != "1" ]; then
  printf 'FAIL duplicate-entries-key: %s occurrences of "entries:"\n' "$COUNT"
  exit 1
fi
printf 'ok duplicate-entries-key\n'

printf 'test-allowlist-narrowness: PASS (%s assertions)\n' "$RUNS"
