#!/usr/bin/env bash
# run.sh — offline, falsable suite for scripts/ci-watch.sh selector semantics.
#
# Convention: `bash tests/ci-watch/run.sh` (no credentials, no network).
# Drives scripts/ci-watch.sh through GT_WRAPPER + FJ_EX_BIN fakes plus
# JSON fixtures. Fails non-zero on any red case.
#
# Covers odd/tasks/ci-watch-selector-drift.md T1:
#   1. numeric selector matches run id OR index_in_repo
#   2. unmatched selector exits 2 naming repo+selector, "not in the fetched page"
#   3. --latest and SHA-prefix paths unchanged
#   4. read-only: no trigger/rerun/mutate argv ever reaches the fakes
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WATCH="$ROOT/scripts/ci-watch.sh"
FAKES="$ROOT/tests/ci-watch/fakes"
REPO="forgejo_admin/athanor"

pass=0
fail=0
ok() { echo "  PASS: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1 (got: $2)"; fail=$((fail + 1)); }

# run_watch was removed: the suite below drives the script through its own
# per-case helper; an unused runner is dead weight in a 100-line harness.

check_readonly() {
  local sb="$1" label="$2"
  if grep -qiE 'trigger|rerun|retry|cancel|dispatch|queue|mutat' "$GT_LOG" "$FJ_LOG" 2>/dev/null; then
    bad "$label read-only" "$(cat "$GT_LOG" "$FJ_LOG")"
  else
    ok "$label read-only (no trigger/rerun/mutate argv)"
  fi
}

echo "=== ci-watch selector suite (offline) ==="

# --- 1a: numeric run id resolves (id 560, index_in_repo 482) ---
echo "--- 1a: numeric id 560 resolves to the green run ---"
SB="$(mktemp -d /tmp/ci-watch.XXXXXX)"; export GT_LOG="$SB/gt.log" FJ_LOG="$SB/fj.log"; : >"$GT_LOG"; : >"$FJ_LOG"
out="$(cd "$ROOT" && env -i PATH="/usr/bin:/bin" GT_WRAPPER="$FAKES/gt-fake" FJ_EX_BIN="$FAKES/fj-ex-fake" GT_LOG="$GT_LOG" FJ_LOG="$FJ_LOG" bash "$WATCH" --repo "$REPO" --interval 1 --timeout 3 560 2>&1)"; rc=$?
echo "$out" | tail -2
[ "$rc" = 0 ] && ok "1a exit 0" || bad "1a exit" "$rc"
printf '%s' "$out" | grep -qi 'concluded: success' && ok "1a concluded success" || bad "1a success line" "$out"
check_readonly "$SB" "1a"; rm -rf "$SB"

# --- 1b: numeric index_in_repo still resolves ---
echo "--- 1b: numeric index_in_repo 482 resolves ---"
SB="$(mktemp -d /tmp/ci-watch.XXXXXX)"; export GT_LOG="$SB/gt.log" FJ_LOG="$SB/fj.log"; : >"$GT_LOG"; : >"$FJ_LOG"
out="$(cd "$ROOT" && env -i PATH="/usr/bin:/bin" GT_WRAPPER="$FAKES/gt-fake" FJ_EX_BIN="$FAKES/fj-ex-fake" GT_LOG="$GT_LOG" FJ_LOG="$FJ_LOG" bash "$WATCH" --repo "$REPO" --interval 1 --timeout 3 482 2>&1)"; rc=$?
[ "$rc" = 0 ] && ok "1b exit 0" || bad "1b exit" "$rc"
printf '%s' "$out" | grep -qi 'concluded: success' && ok "1b concluded success" || bad "1b success line" "$out"
check_readonly "$SB" "1b"; rm -rf "$SB"

# --- 2: unmatched selector fails fast, exit 2, names repo+selector ---
echo "--- 2: unmatched selector 999999 exits 2 naming repo+selector ---"
SB="$(mktemp -d /tmp/ci-watch.XXXXXX)"; export GT_LOG="$SB/gt.log" FJ_LOG="$SB/fj.log"; : >"$GT_LOG"; : >"$FJ_LOG"
out="$(cd "$ROOT" && env -i PATH="/usr/bin:/bin" GT_WRAPPER="$FAKES/gt-fake" FJ_EX_BIN="$FAKES/fj-ex-fake" GT_LOG="$GT_LOG" FJ_LOG="$FJ_LOG" bash "$WATCH" --repo "$REPO" --interval 1 --timeout 3 999999 2>&1)"; rc=$?
echo "$out" | tail -3
[ "$rc" = 2 ] && ok "2 exit 2" || bad "2 exit" "$rc"
printf '%s' "$out" | grep -q "$REPO" && ok "2 names repo" || bad "2 repo name" "$out"
printf '%s' "$out" | grep -q "999999" && ok "2 names selector" || bad "2 selector" "$out"
printf '%s' "$out" | grep -qi 'not in the fetched page' && ok "2 fetched-page line" || bad "2 fetched page" "$out"
if printf '%s' "$out" | grep -qi 'inconclusive'; then bad "2 no inconclusive" "$out"; else ok "2 never exits 0 as inconclusive"; fi
[ "$rc" != 0 ] && ok "2 non-zero (not silent success)" || bad "2 non-zero" "$rc"
check_readonly "$SB" "2"; rm -rf "$SB"

# --- 3a: --latest unchanged ---
echo "--- 3a: --latest path unchanged ---"
SB="$(mktemp -d /tmp/ci-watch.XXXXXX)"; export GT_LOG="$SB/gt.log" FJ_LOG="$SB/fj.log"; : >"$GT_LOG"; : >"$FJ_LOG"
out="$(cd "$ROOT" && env -i PATH="/usr/bin:/bin" GT_WRAPPER="$FAKES/gt-fake" FJ_EX_BIN="$FAKES/fj-ex-fake" GT_LOG="$GT_LOG" FJ_LOG="$FJ_LOG" bash "$WATCH" --repo "$REPO" --interval 1 --timeout 3 --latest 2>&1)"; rc=$?
[ "$rc" = 0 ] && ok "3a exit 0" || bad "3a exit" "$rc"
printf '%s' "$out" | grep -qi 'concluded: success' && ok "3a concluded success" || bad "3a success line" "$out"
check_readonly "$SB" "3a"; rm -rf "$SB"

# --- 3b: SHA-prefix unchanged (b9b4d1c -> index 482) ---
echo "--- 3b: SHA-prefix path unchanged ---"
SB="$(mktemp -d /tmp/ci-watch.XXXXXX)"; export GT_LOG="$SB/gt.log" FJ_LOG="$SB/fj.log"; : >"$GT_LOG"; : >"$FJ_LOG"
out="$(cd "$ROOT" && env -i PATH="/usr/bin:/bin" GT_WRAPPER="$FAKES/gt-fake" FJ_EX_BIN="$FAKES/fj-ex-fake" GT_LOG="$GT_LOG" FJ_LOG="$FJ_LOG" bash "$WATCH" --repo "$REPO" --interval 1 --timeout 3 b9b4d1c 2>&1)"; rc=$?
echo "$out" | tail -3
[ "$rc" = 0 ] && ok "3b exit 0" || bad "3b exit" "$rc"
printf '%s' "$out" | grep -q 'SHA b9b4d1c' && ok "3b SHA resolver line" || bad "3b resolver" "$out"
printf '%s' "$out" | grep -qi 'concluded: success' && ok "3b concluded success" || bad "3b success line" "$out"
check_readonly "$SB" "3b"; rm -rf "$SB"

echo
echo "=== Results: Pass=$pass Fail=$fail ==="
if [ "$fail" -eq 0 ]; then echo "ALL GREEN"; exit 0; else echo "SOME RED"; exit 1; fi
