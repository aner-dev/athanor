#!/usr/bin/env bash
# tests/scripts/test-scrape-labels-no-rg.sh
#
# Regression guard for the CI-only failure of 2026-10-22.
#
# `check-scrape-labels.sh` shelled out to `rg` in five places. ripgrep is a
# dev-only tool in `mise.toml` and is NOT in the CI image's bake spec
# (docs/conventions/ci-workflow-standard.md §Bake spec), so inside the job every
# call failed with "command not found" — and the `2>/dev/null` wrapped around
# them turned that into an empty file list, which the check reported as
# `FAIL: no VM discovery objects found`. That message reads like a content
# problem, so it cost a full diagnosis to find the missing tool behind it.
#
# The guard is a stub `rg` on PATH that exits 127 exactly as a missing binary
# does: the checker must pass anyway. It runs against a scratch copy of the tree,
# so the repo is never touched.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

TREE="$TMP/tree"
mkdir -p "$TREE"
# The working tree's tracked files, not HEAD: the guard has to be runnable
# against uncommitted work, and in CI the two are identical.
(cd "$ROOT" && git ls-files -z | tar --null -cf - -T -) | tar -xf - -C "$TREE"

CHECK="$TREE/scripts/check-scrape-labels.sh"
STUB="$TMP/bin"
mkdir -p "$STUB"
printf '#!/bin/sh\necho "rg: command not found" >&2\nexit 127\n' > "$STUB/rg"
chmod +x "$STUB/rg"

# 1. The source must not invoke rg at all. A flag-looking `rg -...` is the
#    invocation shape; a bare mention in prose is not.
if grep -nE '(^|[^[:alnum:]_-])rg[[:space:]]+-' "$CHECK" >/dev/null; then
  echo "FAIL: check-scrape-labels.sh still invokes rg"
  grep -nE '(^|[^[:alnum:]_-])rg[[:space:]]+-' "$CHECK"
  exit 1
fi
echo "ok no-rg-invocation"

# 2. And it must pass with rg absent from PATH — the CI image's real condition.
rc=0
out="$(cd "$TREE" && PATH="$STUB:$PATH" bash scripts/check-scrape-labels.sh 2>&1)" || rc=$?
if [ "$rc" != 0 ]; then
  echo "FAIL: checker exited $rc with rg absent from PATH"
  printf '%s\n' "$out" | tail -5
  exit 1
fi
if ! grep -q '^PASS:' <<<"$out"; then
  echo "FAIL: checker exited 0 without a PASS line"
  printf '%s\n' "$out" | tail -3
  exit 1
fi
echo "ok passes-without-rg"

# 3. Negative control: the stub really does shadow a working rg, so assertion 2
#    was not passing merely because rg was never reachable in the first place.
if command -v rg >/dev/null 2>&1; then
  if PATH="$STUB:$PATH" rg --version >/dev/null 2>&1; then
    echo "FAIL: the rg stub did not shadow the real rg"
    exit 1
  fi
  echo "ok stub-shadows-real-rg"
else
  echo "ok stub-shadows-real-rg (no real rg on this machine)"
fi

echo "test-scrape-labels-no-rg: PASS (3 assertions)"
