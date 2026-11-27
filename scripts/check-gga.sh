#!/usr/bin/env bash
#
# check-gga.sh — heartbeat for the Gentleman Guardian Angel pre-commit lane.
#
# WHAT: reports whether GGA is wired in the current worktree: `gga` binary
#   on PATH, `.gga` config at the repo root, and a pre-commit hook that
#   invokes `gga run` in the worktree's git dir.
#
# WHY local-only: hooks live in the worktree git dir (untracked, per
#   worktree), so CI cannot prove them. This script is the heartbeat that
#   stops the lane rotting silently again (precedent: `.gga` present with
#   no hook, no pin, no doctrine). Report-only, never a gate.
#
# TOOLING: bash + git + grep — never rg (CI image rule).
#
# Exit codes: 0 wired, 1 NOT-WIRED (actionable, human installs), 2 usage
#   error (not a git worktree or unreadable root).
#
set -euo pipefail

usage() {
  echo "usage: check-gga.sh" >&2
  exit 2
}

[ $# -eq 0 ] || usage

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || {
  echo "NOT-WIRED: not inside a git worktree" >&2
  exit 2
}
GITDIR="$(git rev-parse --git-path hooks 2>/dev/null)" || {
  echo "NOT-WIRED: cannot resolve git hooks dir" >&2
  exit 2
}

FAIL=0

if [ -f "$ROOT/.gga" ]; then
  echo "ok: .gga config present"
else
  echo "MISSING: .gga config at repo root" >&2
  FAIL=1
fi

if command -v gga >/dev/null 2>&1; then
  echo "ok: gga on PATH ($(gga version 2>/dev/null | head -1))"
else
  echo "MISSING: gga binary (brew gentleman-programming/tap/gga, then gga install)" >&2
  FAIL=1
fi

HOOK="$GITDIR/pre-commit"
if [ -f "$HOOK" ] && grep -q "gga run" "$HOOK"; then
  echo "ok: pre-commit hook invokes gga run"
else
  echo "MISSING: pre-commit hook ($HOOK absent or without 'gga run'; run gga install)" >&2
  FAIL=1
fi

if [ "$FAIL" -eq 0 ]; then
  echo "WIRED: gga guardian active in this worktree"
  exit 0
fi
echo "NOT-WIRED: see MISSING lines above (names only, no values)" >&2
exit 1
